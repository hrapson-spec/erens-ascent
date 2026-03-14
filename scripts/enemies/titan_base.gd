class_name TitanBase
extends CharacterBody3D
## Base class for all Titan enemy types.
##
## Titans patrol the mountain surface seeking the player. They can only be
## killed by striking the nape hitbox (Area3D on physics layer 8). Non-nape
## hits stagger them briefly. Detection radius scales with titan_size.

## Behavior states for the Titan FSM.
enum State {
	IDLE,
	PATROL,
	CHASE,
	GRAB_ATTACK,
	STAGGERED,
	DYING,
}

## Emitted when this Titan dies (nape struck).
signal titan_died(titan: TitanBase)
## Emitted when the Titan grabs the player.
signal player_grabbed(titan: TitanBase)
## Emitted when the Titan is staggered by a non-nape hit.
signal titan_staggered(titan: TitanBase)

## Height of this Titan in metres. Affects collision, mesh, detection radius.
@export var titan_size: float = 4.0
## Hit points. Pure Titans have 1; Abnormals have 2 (with regen).
@export var health: int = 1
## Movement speed in m/s.
@export var speed: float = 3.0

## Whether this Titan is still alive.
var is_alive: bool = true
## Current FSM state.
var current_state: State = State.IDLE
## Reference to the player node (set when detected or by spawner).
var player_target: Node3D = null

## Gravity magnitude (m/s²).
const GRAVITY: float = 9.8
## Duration of stagger in seconds.
const STAGGER_DURATION: float = 2.0
## Duration of death animation before queue_free.
const DEATH_DURATION: float = 3.0
## Grab attack range — overridden by subclasses.
var grab_range: float = 2.0

## Internal timers.
var _stagger_timer: float = 0.0
var _death_timer: float = 0.0
var _idle_timer: float = 0.0
var _idle_duration: float = 3.0
var _look_direction: Vector3 = Vector3.FORWARD
var _patrol_direction: Vector3 = Vector3.FORWARD

## Child node references (assigned in _ready).
@onready var nape_hitbox: Area3D = $NapeHitbox
@onready var detection_zone: Area3D = $DetectionZone
@onready var grab_zone: Area3D = $GrabZone


func _ready() -> void:
	_configure_detection_radius()
	_connect_signals()
	_randomize_idle()


## Set the detection sphere radius based on titan_size.
func _configure_detection_radius() -> void:
	if detection_zone and detection_zone.get_child_count() > 0:
		var shape: CollisionShape3D = detection_zone.get_child(0) as CollisionShape3D
		if shape and shape.shape is SphereShape3D:
			(shape.shape as SphereShape3D).radius = titan_size * 5.0


## Wire up Area3D signals.
func _connect_signals() -> void:
	if detection_zone:
		detection_zone.body_entered.connect(_on_detection_zone_body_entered)
		detection_zone.body_exited.connect(_on_detection_zone_body_exited)
	if grab_zone:
		grab_zone.body_entered.connect(_on_grab_zone_body_entered)
	if nape_hitbox:
		nape_hitbox.area_entered.connect(_on_nape_hitbox_area_entered)


func _randomize_idle() -> void:
	_idle_duration = randf_range(2.0, 5.0)
	_idle_timer = 0.0
	_patrol_direction = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()


func _physics_process(delta: float) -> void:
	if not is_alive:
		return

	# Apply gravity.
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	match current_state:
		State.IDLE:
			_process_idle(delta)
		State.PATROL:
			_process_patrol(delta)
		State.CHASE:
			_process_chase(delta)
		State.GRAB_ATTACK:
			_process_grab_attack(delta)
		State.STAGGERED:
			_process_staggered(delta)
		State.DYING:
			_process_dying(delta)

	move_and_slide()


# ---------------------------------------------------------------------------
# State processing
# ---------------------------------------------------------------------------

func _process_idle(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_idle_timer += delta

	# Slowly look around.
	_look_direction = _look_direction.rotated(Vector3.UP, delta * 0.5)

	if _idle_timer >= _idle_duration:
		_transition_to(State.PATROL)


func _process_patrol(delta: float) -> void:
	# Move along a random direction on the mountain surface, drifting toward
	# the player's general altitude if we have a reference.
	var move_dir: Vector3 = _patrol_direction
	if player_target and is_instance_valid(player_target):
		# Bias patrol direction slightly toward player altitude.
		var altitude_diff: float = player_target.global_position.y - global_position.y
		move_dir.y = sign(altitude_diff) * 0.3
		move_dir = move_dir.normalized()

	velocity.x = move_dir.x * speed * 0.5
	velocity.z = move_dir.z * speed * 0.5

	_idle_timer += delta
	if _idle_timer >= _idle_duration * 2.0:
		_randomize_idle()
		_transition_to(State.IDLE)


func _process_chase(_delta: float) -> void:
	if not player_target or not is_instance_valid(player_target):
		_transition_to(State.PATROL)
		return

	var direction: Vector3 = (player_target.global_position - global_position)
	direction.y = 0.0
	if direction.length_squared() > 0.01:
		direction = direction.normalized()
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

	# Check grab range.
	var dist: float = global_position.distance_to(player_target.global_position)
	if dist <= grab_range:
		_transition_to(State.GRAB_ATTACK)


func _process_grab_attack(delta: float) -> void:
	# Lunge toward player, then return to chase.
	velocity.x = 0.0
	velocity.z = 0.0
	# The actual grab happens via GrabZone overlap signal.
	# After a brief windup we go back to chasing.
	_stagger_timer += delta
	if _stagger_timer >= 1.0:
		_stagger_timer = 0.0
		_transition_to(State.CHASE)


func _process_staggered(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_stagger_timer += delta
	if _stagger_timer >= STAGGER_DURATION:
		_stagger_timer = 0.0
		_transition_to(State.CHASE)


func _process_dying(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_death_timer += delta
	if _death_timer >= DEATH_DURATION:
		queue_free()


# ---------------------------------------------------------------------------
# State transitions
# ---------------------------------------------------------------------------

func _transition_to(new_state: State) -> void:
	current_state = new_state
	match new_state:
		State.IDLE:
			_randomize_idle()
		State.PATROL:
			_idle_timer = 0.0
		State.STAGGERED:
			_stagger_timer = 0.0
		State.DYING:
			_death_timer = 0.0
		State.GRAB_ATTACK:
			_stagger_timer = 0.0


# ---------------------------------------------------------------------------
# Damage interface
# ---------------------------------------------------------------------------

## Called when the nape hitbox is struck. Reduces health; kills if 0.
func take_nape_damage(amount: int = 1) -> void:
	if not is_alive:
		return
	health -= amount
	if health <= 0:
		_die()
	else:
		stagger()


## Called when hit anywhere other than nape (rifle shot, blade body hit).
func stagger() -> void:
	if not is_alive:
		return
	if current_state == State.DYING:
		return
	_transition_to(State.STAGGERED)
	titan_staggered.emit(self)


func _die() -> void:
	is_alive = false
	_transition_to(State.DYING)
	titan_died.emit(self)


# ---------------------------------------------------------------------------
# Signal callbacks
# ---------------------------------------------------------------------------

func _on_detection_zone_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		player_target = body
		if current_state in [State.IDLE, State.PATROL]:
			_transition_to(State.CHASE)


func _on_detection_zone_body_exited(body: Node3D) -> void:
	if body == player_target:
		player_target = null
		if current_state == State.CHASE:
			_transition_to(State.PATROL)


func _on_grab_zone_body_entered(body: Node3D) -> void:
	if body.is_in_group("player") and current_state == State.GRAB_ATTACK:
		player_grabbed.emit(self)


func _on_nape_hitbox_area_entered(area: Area3D) -> void:
	# Blade or other weapon hitbox enters the nape.
	if area.is_in_group("weapon_hitbox"):
		take_nape_damage(1)
