class_name PlayerController
extends CharacterBody3D
## Root controller for Eren. Owns the finite state machine, processes input,
## applies movement/gravity, and delegates to sub-systems (climbing, ODM, combat).

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

const GROUND_SPEED: float      = 5.0   ## m/s on flat ground
const CLIMB_SPEED: float       = 3.0   ## m/s while climbing (controller-level cap)
const GRAVITY: float           = 9.8   ## m/s^2
const MOUSE_SENSITIVITY: float = 0.002
const FALL_DAMAGE_MIN: float   = 5.0   ## metres — below this, no damage
const FALL_DAMAGE_HARD: float  = 15.0  ## metres — above this, instant death
const LANDING_RECOVERY: float  = 1.0   ## seconds in LANDING state

# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal state_changed(old_state: PlayerStates.State, new_state: PlayerStates.State)
signal player_died
signal health_changed(current: int, max_hp: int)

# ---------------------------------------------------------------------------
# Exported tunables
# ---------------------------------------------------------------------------

@export var max_health: int = 10

# ---------------------------------------------------------------------------
# Node references — resolved in _ready via @onready
# ---------------------------------------------------------------------------

@onready var spring_arm: SpringArm3D    = $SpringArm3D
@onready var camera: Camera3D           = $SpringArm3D/Camera3D
@onready var climbing_system: ClimbingSystem = $ClimbingSystem
@onready var odm_system: ODMSystem       = $ODMSystem
@onready var mesh: MeshInstance3D        = $MeshInstance3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

var current_state: PlayerStates.State = PlayerStates.State.GROUNDED
var health: int = 10

## Height (global Y) when the player left the ground. Used for fall-damage.
var fall_start_height: float = 0.0

## Timer used for the LANDING recovery pause.
var _landing_timer: float = 0.0

## Rage meter for titan transformation (0-100).
var rage: float = 0.0

## Whether a valid grapple target exists (set by ODM system, stubbed here).
var has_grapple_target: bool = false

## Accumulated mouse rotation.
var _camera_rotation_x: float = 0.0

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	health = max_health
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	# Connect climbing signals.
	climbing_system.grip_lost.connect(_on_grip_lost)
	climbing_system.ledge_reached.connect(_on_ledge_reached)
	climbing_system.stamina_changed.connect(_on_stamina_changed)

	# Connect ODM signals.
	odm_system.grapple_detached.connect(_on_grapple_detached)
	odm_system.gas_depleted.connect(_on_gas_depleted)


func _unhandled_input(event: InputEvent) -> void:
	# --- Mouse look (always active except when dead) ---
	if current_state == PlayerStates.State.DEAD:
		return

	if event is InputEventMouseMotion:
		var mouse_event := event as InputEventMouseMotion
		# Horizontal rotation: rotate the whole body.
		rotate_y(-mouse_event.relative.x * MOUSE_SENSITIVITY)
		# Vertical rotation: tilt the spring arm.
		_camera_rotation_x = clampf(
			_camera_rotation_x - mouse_event.relative.y * MOUSE_SENSITIVITY,
			-PI / 2.0,
			PI / 2.0
		)
		spring_arm.rotation.x = _camera_rotation_x


func _physics_process(delta: float) -> void:
	match current_state:
		PlayerStates.State.GROUNDED:
			_process_grounded(delta)
		PlayerStates.State.CLIMBING:
			_process_climbing(delta)
		PlayerStates.State.AIMING:
			_process_aiming(delta)
		PlayerStates.State.ODM_FLIGHT:
			_process_odm_flight(delta)
		PlayerStates.State.FALLING:
			_process_falling(delta)
		PlayerStates.State.LANDING:
			_process_landing(delta)
		PlayerStates.State.TITAN_FORM:
			_process_titan_form(delta)
		PlayerStates.State.DEAD:
			pass  # no processing


# ---------------------------------------------------------------------------
# State transition
# ---------------------------------------------------------------------------

func _change_state(new_state: PlayerStates.State) -> void:
	if new_state == current_state:
		return
	if not PlayerStates.can_transition(current_state, new_state):
		push_warning(
			"Invalid state transition: %s -> %s" % [
				PlayerStates.state_name(current_state),
				PlayerStates.state_name(new_state),
			]
		)
		return

	var old_state := current_state
	# --- Exit logic ---
	_exit_state(old_state)
	# --- Enter logic ---
	current_state = new_state
	_enter_state(new_state, old_state)
	state_changed.emit(old_state, new_state)


func _exit_state(state: PlayerStates.State) -> void:
	match state:
		PlayerStates.State.CLIMBING:
			climbing_system.stop_climbing()
		PlayerStates.State.AIMING:
			climbing_system.set_aiming(false)
		PlayerStates.State.ODM_FLIGHT:
			odm_system.detach()
		_:
			pass


func _enter_state(state: PlayerStates.State, _from: PlayerStates.State) -> void:
	match state:
		PlayerStates.State.FALLING:
			fall_start_height = global_position.y
		PlayerStates.State.CLIMBING:
			climbing_system.start_climbing()
		PlayerStates.State.AIMING:
			if _from == PlayerStates.State.CLIMBING:
				climbing_system.set_aiming(true)
		PlayerStates.State.ODM_FLIGHT:
			odm_system.try_attach()
		PlayerStates.State.LANDING:
			_landing_timer = 0.0
			_apply_fall_damage(1)  # 1 HP for medium fall
		PlayerStates.State.DEAD:
			velocity = Vector3.ZERO
			player_died.emit()
		_:
			pass


# ---------------------------------------------------------------------------
# Per-state processing
# ---------------------------------------------------------------------------

func _process_grounded(delta: float) -> void:
	_apply_gravity(delta)
	_apply_ground_movement(delta)
	move_and_slide()

	# --- Transition checks ---
	# Fell off edge?
	if not is_on_floor():
		_change_state(PlayerStates.State.FALLING)
		return

	# Grip input near wall -> climb
	if _grip_pressed() and climbing_system.can_grip():
		_change_state(PlayerStates.State.CLIMBING)
		return

	# Aim button
	if Input.is_action_just_pressed("aim_rifle"):
		_change_state(PlayerStates.State.AIMING)
		return

	# ODM grapple
	if Input.is_action_just_pressed("odm_grapple") and has_grapple_target:
		_change_state(PlayerStates.State.ODM_FLIGHT)
		return

	# Titan transform
	if Input.is_action_just_pressed("titan_transform") and rage >= 100.0:
		_change_state(PlayerStates.State.TITAN_FORM)
		return


func _process_climbing(_delta: float) -> void:
	# Climbing movement is handled by ClimbingSystem._physics_process.
	# We only check for transitions here.

	# Aim while climbing (one-handed)
	if Input.is_action_just_pressed("aim_rifle"):
		_change_state(PlayerStates.State.AIMING)
		return

	# ODM grapple
	if Input.is_action_just_pressed("odm_grapple") and has_grapple_target:
		_change_state(PlayerStates.State.ODM_FLIGHT)
		return

	# grip_lost and ledge_reached are handled via signal callbacks.


func _process_aiming(delta: float) -> void:
	# If climbing, the ClimbingSystem handles stamina drain.
	# If grounded, normal ground movement at reduced speed could apply.
	if is_on_floor():
		_apply_gravity(delta)
		_apply_ground_movement(delta)
		move_and_slide()

	# Release aim
	if Input.is_action_just_released("aim_rifle"):
		if climbing_system.is_climbing:
			_change_state(PlayerStates.State.CLIMBING)
		else:
			_change_state(PlayerStates.State.GROUNDED)
		return

	# ODM grapple while aiming
	if Input.is_action_just_pressed("odm_grapple") and has_grapple_target:
		_change_state(PlayerStates.State.ODM_FLIGHT)
		return


func _process_odm_flight(delta: float) -> void:
	# Delegate movement to the ODM system.
	velocity = odm_system.compute_odm_velocity(delta)
	move_and_slide()

	# --- Transition checks ---

	# ODM system detached on its own (reached anchor or gas depleted).
	if not odm_system.is_grappled:
		_change_state(PlayerStates.State.FALLING)
		return

	# Release grapple -> fall
	if Input.is_action_just_pressed("odm_grapple"):
		_change_state(PlayerStates.State.FALLING)
		return

	# Hit wall with grip -> climb
	if _grip_pressed() and climbing_system.can_grip():
		_change_state(PlayerStates.State.CLIMBING)
		return

	# Land on ground
	if is_on_floor():
		_change_state(PlayerStates.State.GROUNDED)
		return

	# Aim while flying
	if Input.is_action_just_pressed("aim_rifle"):
		_change_state(PlayerStates.State.AIMING)
		return


func _process_falling(delta: float) -> void:
	_apply_gravity(delta)
	move_and_slide()

	# --- Check for landing ---
	if is_on_floor():
		var fall_distance: float = fall_start_height - global_position.y
		if fall_distance >= FALL_DAMAGE_HARD:
			_change_state(PlayerStates.State.DEAD)
		elif fall_distance >= FALL_DAMAGE_MIN:
			_change_state(PlayerStates.State.LANDING)
		else:
			_change_state(PlayerStates.State.GROUNDED)
		return

	# Grip input near wall -> climb
	if _grip_pressed() and climbing_system.can_grip():
		_change_state(PlayerStates.State.CLIMBING)
		return

	# ODM grapple
	if Input.is_action_just_pressed("odm_grapple") and has_grapple_target:
		_change_state(PlayerStates.State.ODM_FLIGHT)
		return


func _process_landing(delta: float) -> void:
	# Frozen in place for LANDING_RECOVERY seconds, then back to grounded.
	velocity = Vector3.ZERO
	_landing_timer += delta
	if _landing_timer >= LANDING_RECOVERY:
		_change_state(PlayerStates.State.GROUNDED)


func _process_titan_form(_delta: float) -> void:
	# Titan form logic will be implemented by the combat/titan system.
	# For now, stub transitions:
	# Expires -> Grounded (on surface) or Falling (mid-air)
	pass


# ---------------------------------------------------------------------------
# Movement helpers
# ---------------------------------------------------------------------------

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta


func _apply_ground_movement(_delta: float) -> void:
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_axis("move_left", "move_right")
	input_dir.y = Input.get_axis("move_forward", "move_back")

	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if direction.length_squared() > 0.01:
		velocity.x = direction.x * GROUND_SPEED
		velocity.z = direction.z * GROUND_SPEED
	else:
		velocity.x = move_toward(velocity.x, 0.0, GROUND_SPEED)
		velocity.z = move_toward(velocity.z, 0.0, GROUND_SPEED)


# ---------------------------------------------------------------------------
# Damage / health
# ---------------------------------------------------------------------------

func _apply_fall_damage(amount: int) -> void:
	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	if health <= 0:
		_change_state(PlayerStates.State.DEAD)


## Public method for external damage sources (artillery, kill zones, titans).
func take_damage(amount: int) -> void:
	if current_state == PlayerStates.State.DEAD:
		return
	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	if health <= 0:
		_change_state(PlayerStates.State.DEAD)


## Called when entering a kill zone (Area3D signal).
func on_kill_zone_entered() -> void:
	_change_state(PlayerStates.State.DEAD)


# ---------------------------------------------------------------------------
# Signal callbacks from ClimbingSystem
# ---------------------------------------------------------------------------

func _on_grip_lost() -> void:
	if current_state == PlayerStates.State.CLIMBING or current_state == PlayerStates.State.AIMING:
		_change_state(PlayerStates.State.FALLING)


func _on_ledge_reached() -> void:
	if current_state == PlayerStates.State.CLIMBING:
		var stamina_mgr := _get_stamina_manager()
		if stamina_mgr:
			stamina_mgr.reset()
		_change_state(PlayerStates.State.GROUNDED)


func _on_stamina_changed(_current: float, _max_stamina: float) -> void:
	# Could drive UI updates; currently a pass-through.
	pass


# ---------------------------------------------------------------------------
# Signal callbacks from ODMSystem
# ---------------------------------------------------------------------------

func _on_grapple_detached() -> void:
	if current_state == PlayerStates.State.ODM_FLIGHT:
		_change_state(PlayerStates.State.FALLING)


func _on_gas_depleted() -> void:
	if current_state == PlayerStates.State.ODM_FLIGHT:
		_change_state(PlayerStates.State.FALLING)


# ---------------------------------------------------------------------------
# Utility
# ---------------------------------------------------------------------------

## Returns true if either grip button is currently pressed.
func _grip_pressed() -> bool:
	return Input.is_action_pressed("grip_left") or Input.is_action_pressed("grip_right")


## Resolve the StaminaManager autoload.
func _get_stamina_manager() -> StaminaManager:
	var sm := Engine.get_singleton("StaminaManager") as StaminaManager
	if sm == null:
		sm = get_node_or_null("/root/StaminaManager") as StaminaManager
	return sm
