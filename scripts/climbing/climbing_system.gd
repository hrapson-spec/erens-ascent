class_name ClimbingSystem
extends Node3D
## Handles wall detection, grip mechanics, stamina integration, and
## climb movement. Attached as a child of the player CharacterBody3D.
##
## Relies on StaminaManager autoload for stamina bookkeeping and exposes
## signals so the player controller can react to grip/stamina events.

# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

## Forwarded from StaminaManager so UI / controller can listen here.
signal stamina_changed(current: float, max_stamina: float)

## Both hands released or stamina hit zero — player should enter FALLING.
signal grip_lost

## Player has climbed onto a ledge — should transition to GROUNDED.
signal ledge_reached

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

## Climb movement speed in m/s.
const CLIMB_SPEED: float = 2.0

## Physics layer bit index for grip surfaces (layer 5, 0-indexed = bit 4).
const GRIP_LAYER_BIT: int = 4

## How far raycasts extend to detect walls.
const RAY_LENGTH: float = 1.0

# ---------------------------------------------------------------------------
# Node references (set via _ready)
# ---------------------------------------------------------------------------

## The four directional raycasts (children of this node, set up in scene).
var ray_forward: RayCast3D
var ray_left: RayCast3D
var ray_right: RayCast3D
var ray_up: RayCast3D

## Cached reference to the player body.
var _player: CharacterBody3D

## Cached reference to the StaminaManager autoload.
var _stamina: StaminaManager

# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

## True when left grip input is held (Q / L2).
var left_hand_gripping: bool = false

## True when right grip input is held (E / R2).
var right_hand_gripping: bool = false

## True when the player is actively climbing (at least one hand gripping a wall).
var is_climbing: bool = false

## The wall normal of the surface we are currently gripping.
var wall_normal: Vector3 = Vector3.ZERO

## The surface type detected at the current grip point.
var current_surface_type: StaminaManager.SurfaceType = StaminaManager.SurfaceType.ROCK

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	assert(_player != null, "ClimbingSystem must be a child of a CharacterBody3D")

	# Grab raycast children by name (created in the .tscn scene).
	ray_forward = get_node("RayCastForward") as RayCast3D
	ray_left    = get_node("RayCastLeft") as RayCast3D
	ray_right   = get_node("RayCastRight") as RayCast3D
	ray_up      = get_node("RayCastUp") as RayCast3D

	# Ensure raycasts target only the grip_points layer.
	for ray: RayCast3D in [ray_forward, ray_left, ray_right, ray_up]:
		ray.collision_mask = 1 << GRIP_LAYER_BIT
		ray.target_position = ray.target_position.normalized() * RAY_LENGTH
		ray.enabled = true

	# Connect to StaminaManager autoload.
	_stamina = Engine.get_singleton("StaminaManager") as StaminaManager
	if _stamina == null:
		_stamina = get_node_or_null("/root/StaminaManager") as StaminaManager
	if _stamina:
		_stamina.stamina_changed.connect(_on_stamina_changed)
		_stamina.stamina_depleted.connect(_on_stamina_depleted)


func _physics_process(delta: float) -> void:
	if not is_climbing:
		return

	# --- Grip input polling ---
	left_hand_gripping  = Input.is_action_pressed("grip_left")
	right_hand_gripping = Input.is_action_pressed("grip_right")

	# Both hands released -> fall
	if not left_hand_gripping and not right_hand_gripping:
		_release_grip()
		return

	# --- Wall detection ---
	var on_wall: bool = _detect_wall()
	if not on_wall:
		_release_grip()
		return

	# --- Ledge detection ---
	if _detect_ledge():
		is_climbing = false
		wall_normal = Vector3.ZERO
		ledge_reached.emit()
		return

	# --- Surface type ---
	_update_surface_type()
	if _stamina:
		_stamina.set_surface(current_surface_type)

	# --- Stamina drain ---
	if _stamina:
		_stamina.drain(delta)

	# --- Movement ---
	_apply_climb_movement(delta)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Called by the player controller to begin climbing.
## Returns true if a grip-able wall was found.
func start_climbing() -> bool:
	if _detect_wall():
		is_climbing = true
		left_hand_gripping  = Input.is_action_pressed("grip_left")
		right_hand_gripping = Input.is_action_pressed("grip_right")
		return true
	return false


## Called by the player controller when leaving the climbing state externally.
func stop_climbing() -> void:
	is_climbing = false
	wall_normal = Vector3.ZERO
	left_hand_gripping = false
	right_hand_gripping = false


## Returns true if any grip raycast is currently hitting a valid surface.
func can_grip() -> bool:
	return _detect_wall()


## Set one-handed aiming mode (doubles stamina drain).
func set_aiming(aiming: bool) -> void:
	if _stamina:
		_stamina.is_aiming_while_climbing = aiming


# ---------------------------------------------------------------------------
# Private helpers
# ---------------------------------------------------------------------------

## Returns true if at least one raycast hit a grip surface. Updates wall_normal.
func _detect_wall() -> bool:
	for ray: RayCast3D in [ray_forward, ray_left, ray_right]:
		if ray.is_colliding():
			wall_normal = ray.get_collision_normal()
			return true
	return false


## Returns true if the up-ray is NOT colliding (open air above = ledge top).
## Combined with forward ray colliding (still on wall below).
func _detect_ledge() -> bool:
	if ray_up.is_colliding():
		return false
	# If forward ray is also not colliding, we've fully passed the wall
	# and should transition to grounded (ledge mantle).
	if not ray_forward.is_colliding():
		return true
	return false


## Reads metadata from the collider to determine surface type.
func _update_surface_type() -> void:
	for ray: RayCast3D in [ray_forward, ray_left, ray_right]:
		if ray.is_colliding():
			var collider: Object = ray.get_collider()
			if collider and collider.has_meta("surface_type"):
				var st: String = collider.get_meta("surface_type")
				match st:
					"wet":
						current_surface_type = StaminaManager.SurfaceType.WET
					"ice":
						current_surface_type = StaminaManager.SurfaceType.ICE
					_:
						current_surface_type = StaminaManager.SurfaceType.ROCK
				return
	current_surface_type = StaminaManager.SurfaceType.ROCK


## Translates WASD input into wall-local coordinates and moves the player.
func _apply_climb_movement(delta: float) -> void:
	# Build a wall-local basis.
	# "wall_right" = cross(up, wall_normal)  → horizontal along the wall
	# "wall_up"    = global up projected onto the wall plane
	var wall_right: Vector3 = Vector3.UP.cross(wall_normal).normalized()
	var wall_up: Vector3 = wall_normal.cross(wall_right).normalized()

	# Read WASD input.
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_axis("move_left", "move_right")
	input_dir.y = Input.get_axis("move_back", "move_forward")  # forward = up on wall

	if input_dir.length_squared() < 0.01:
		_player.velocity = Vector3.ZERO
		return

	input_dir = input_dir.normalized()

	var move_velocity: Vector3 = (wall_right * input_dir.x + wall_up * input_dir.y) * CLIMB_SPEED
	_player.velocity = move_velocity
	_player.move_and_slide()


## Release the wall — emit grip_lost so the controller can transition to FALLING.
func _release_grip() -> void:
	is_climbing = false
	wall_normal = Vector3.ZERO
	grip_lost.emit()


# ---------------------------------------------------------------------------
# Signal callbacks
# ---------------------------------------------------------------------------

func _on_stamina_changed(current: float, max_stamina: float) -> void:
	stamina_changed.emit(current, max_stamina)


func _on_stamina_depleted() -> void:
	_release_grip()
