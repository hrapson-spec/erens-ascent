class_name MarleyanBase
extends CharacterBody3D
## Base class for Marleyan (human) enemies with ranged combat.
##
## Marleyans use cover-based shooting tactics. They patrol the mountain,
## take cover when they detect the player, and fire hitscan shots. They
## drop a rifle pickup on death.

## Behavior states for the Marleyan FSM.
enum State {
	IDLE,
	PATROL,
	COVER,
	SHOOTING,
	RELOADING,
	FLEEING,
	DEAD,
}

## Emitted when this Marleyan dies.
signal marleyan_died(marleyan: MarleyanBase)
## Emitted when this Marleyan fires a shot.
signal shot_fired(marleyan: MarleyanBase, target_pos: Vector3)

## Health: 2 hits with blade, 1 with rifle.
@export var health: int = 2
## Whether this unit carries a rifle (always true for base Marleyans).
@export var has_rifle: bool = true
## Current ammo count.
@export var ammo: int = 5

## Detection range in metres.
var detection_range: float = 30.0
## Hitscan weapon range in metres.
var weapon_range: float = 30.0
## Base accuracy (0.0–1.0).
var base_accuracy: float = 0.30
## Magazine size.
const MAG_SIZE: int = 5
## Reload time in seconds.
const RELOAD_TIME: float = 3.0
## Gravity.
const GRAVITY: float = 9.8

## Current FSM state.
var current_state: State = State.IDLE
## Reference to detected player.
var player_target: Node3D = null
## Whether this Marleyan is alive.
var is_alive: bool = true

## Internal timers.
var _reload_timer: float = 0.0
var _shoot_cooldown: float = 0.0
var _patrol_timer: float = 0.0
var _patrol_direction: Vector3 = Vector3.FORWARD
var _cover_position: Vector3 = Vector3.ZERO
var _has_cover: bool = false

## Time between shots in seconds.
const SHOOT_INTERVAL: float = 1.0

## Rifle pickup scene path — instantiated on death.
const RIFLE_PICKUP_SCRIPT: String = "res://scripts/combat/rifle_pickup.gd"

## Child node references.
@onready var body_collision: CollisionShape3D = $CollisionShape3D
@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var raycast: RayCast3D = $RayCast3D


func _ready() -> void:
	ammo = MAG_SIZE
	_randomize_patrol()
	# Set up raycast for shooting.
	if raycast:
		raycast.target_position = Vector3(0.0, 0.0, -weapon_range)
		raycast.enabled = true


func _randomize_patrol() -> void:
	_patrol_direction = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	_patrol_timer = 0.0


func _physics_process(delta: float) -> void:
	if not is_alive:
		return

	# Gravity.
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	# Check for player detection each frame.
	_check_player_detection()

	match current_state:
		State.IDLE:
			_process_idle(delta)
		State.PATROL:
			_process_patrol(delta)
		State.COVER:
			_process_cover(delta)
		State.SHOOTING:
			_process_shooting(delta)
		State.RELOADING:
			_process_reloading(delta)
		State.FLEEING:
			_process_fleeing(delta)
		State.DEAD:
			velocity = Vector3.ZERO

	move_and_slide()


# ---------------------------------------------------------------------------
# Player detection
# ---------------------------------------------------------------------------

func _check_player_detection() -> void:
	if player_target and is_instance_valid(player_target):
		var dist: float = global_position.distance_to(player_target.global_position)
		if dist > detection_range * 1.5:
			# Lost player.
			player_target = null
			if current_state in [State.COVER, State.SHOOTING]:
				_transition_to(State.PATROL)
		return

	# Scan for player in range.
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	for p: Node in players:
		if p is Node3D:
			var dist: float = global_position.distance_to((p as Node3D).global_position)
			if dist <= detection_range:
				player_target = p as Node3D
				if current_state in [State.IDLE, State.PATROL]:
					_transition_to(State.COVER)
				break


# ---------------------------------------------------------------------------
# State processing
# ---------------------------------------------------------------------------

func _process_idle(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_patrol_timer += delta
	if _patrol_timer >= 2.0:
		_transition_to(State.PATROL)


func _process_patrol(delta: float) -> void:
	velocity.x = _patrol_direction.x * 2.0
	velocity.z = _patrol_direction.z * 2.0

	_patrol_timer += delta
	if _patrol_timer >= 5.0:
		_randomize_patrol()
		_transition_to(State.IDLE)


func _process_cover(delta: float) -> void:
	if not _has_cover:
		# Find cover: move perpendicular to player direction.
		_find_cover_position()
		_has_cover = true

	# Move toward cover position.
	var to_cover: Vector3 = (_cover_position - global_position)
	to_cover.y = 0.0
	if to_cover.length() > 1.0:
		var dir: Vector3 = to_cover.normalized()
		velocity.x = dir.x * 3.0
		velocity.z = dir.z * 3.0
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		# In cover — start shooting.
		_transition_to(State.SHOOTING)


func _process_shooting(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0

	if not player_target or not is_instance_valid(player_target):
		_transition_to(State.PATROL)
		return

	# Face the player.
	_face_target(player_target.global_position)

	_shoot_cooldown -= delta
	if _shoot_cooldown <= 0.0:
		_fire_at_player()
		_shoot_cooldown = SHOOT_INTERVAL

		if ammo <= 0:
			_transition_to(State.RELOADING)


func _process_reloading(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_reload_timer += delta
	if _reload_timer >= RELOAD_TIME:
		ammo = MAG_SIZE
		_reload_timer = 0.0
		_transition_to(State.SHOOTING)


func _process_fleeing(_delta: float) -> void:
	if not player_target or not is_instance_valid(player_target):
		_transition_to(State.PATROL)
		return

	# Run away from player.
	var away: Vector3 = (global_position - player_target.global_position)
	away.y = 0.0
	if away.length_squared() > 0.01:
		away = away.normalized()
	velocity.x = away.x * 4.0
	velocity.z = away.z * 4.0

	# Try to find new cover.
	var dist: float = global_position.distance_to(player_target.global_position)
	if dist > 15.0:
		_has_cover = false
		_transition_to(State.COVER)


# ---------------------------------------------------------------------------
# Combat
# ---------------------------------------------------------------------------

func _fire_at_player() -> void:
	if not player_target or not is_instance_valid(player_target):
		return

	ammo -= 1
	var target_pos: Vector3 = player_target.global_position + Vector3(0.0, 1.0, 0.0)
	shot_fired.emit(self, target_pos)

	# Calculate accuracy.
	var accuracy: float = _calculate_accuracy()

	# Roll for hit.
	if randf() <= accuracy:
		# Hitscan hit — deal damage via HealthSystem.
		# HealthSystem.DamageSource.MARLEYAN_BULLET == 1.
		if player_target.has_method("take_damage_from"):
			player_target.take_damage_from(1)
		elif player_target.has_node("HealthSystem"):
			var hs: Node = player_target.get_node("HealthSystem")
			if hs.has_method("take_damage_from"):
				hs.take_damage_from(1)


func _calculate_accuracy() -> float:
	var accuracy: float = base_accuracy

	if player_target and is_instance_valid(player_target):
		# Reduce accuracy if player is moving fast (ODM flight).
		if player_target is CharacterBody3D:
			var player_speed: float = (player_target as CharacterBody3D).velocity.length()
			if player_speed > 10.0:
				accuracy -= 0.10
		# Increase accuracy if player is stationary (climbing).
		if player_target.is_in_group("climbing"):
			accuracy += 0.10

	return clampf(accuracy, 0.05, 0.90)


# ---------------------------------------------------------------------------
# Cover finding
# ---------------------------------------------------------------------------

func _find_cover_position() -> void:
	if not player_target or not is_instance_valid(player_target):
		_cover_position = global_position
		return

	# Move to a position offset from the player line-of-sight.
	var to_player: Vector3 = (player_target.global_position - global_position).normalized()
	var perpendicular: Vector3 = Vector3(-to_player.z, 0.0, to_player.x)
	var offset_dir: float = 1.0 if randf() > 0.5 else -1.0
	_cover_position = global_position + perpendicular * offset_dir * 5.0


# ---------------------------------------------------------------------------
# Utility
# ---------------------------------------------------------------------------

func _face_target(target_pos: Vector3) -> void:
	var look_at_pos: Vector3 = Vector3(target_pos.x, global_position.y, target_pos.z)
	if global_position.distance_to(look_at_pos) > 0.01:
		look_at(look_at_pos, Vector3.UP)
	# Point raycast at target.
	if raycast:
		raycast.target_position = (target_pos - raycast.global_position).normalized() * weapon_range


func _transition_to(new_state: State) -> void:
	current_state = new_state
	match new_state:
		State.IDLE:
			_patrol_timer = 0.0
		State.PATROL:
			_randomize_patrol()
		State.COVER:
			_has_cover = false
		State.SHOOTING:
			_shoot_cooldown = 0.3  # Brief delay before first shot.
		State.RELOADING:
			_reload_timer = 0.0
		State.DEAD:
			is_alive = false


# ---------------------------------------------------------------------------
# Damage interface
# ---------------------------------------------------------------------------

## Take damage. Blade hits deal 1; rifle hits deal 2 (instant kill).
func take_damage(amount: int) -> void:
	if not is_alive:
		return
	health -= amount
	if health <= 1 and current_state != State.FLEEING and current_state != State.DEAD:
		_transition_to(State.FLEEING)
	if health <= 0:
		_die()


func _die() -> void:
	is_alive = false
	_transition_to(State.DEAD)
	marleyan_died.emit(self)
	_drop_rifle()

	# Remove after a short delay.
	var timer: SceneTreeTimer = get_tree().create_timer(3.0)
	timer.timeout.connect(queue_free)


func _drop_rifle() -> void:
	if not has_rifle:
		return
	var pickup: Area3D = Area3D.new()
	pickup.set_script(load(RIFLE_PICKUP_SCRIPT))
	get_parent().add_child(pickup)
	pickup.global_position = global_position + Vector3(0.0, 0.5, 0.0)
