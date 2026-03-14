class_name AbnormalTitan
extends TitanBase
## 5–7 m Abnormal Titan. Fast, erratic, regenerates health.
##
## Abnormals are unpredictable: they change direction mid-chase, sprint in
## bursts, and jump. They regenerate 1 HP after 5 seconds if not killed,
## making them much harder to take down than Pure Titans.

## Time in seconds before health regenerates (if not dead).
const REGEN_DELAY: float = 5.0
## Throw force on grab.
const THROW_FORCE: float = 12.0
## Interval between erratic direction changes during chase.
const ERRATIC_INTERVAL: float = 1.2
## Jump impulse for vertical bursts.
const JUMP_IMPULSE: float = 8.0

## Timer tracking seconds since last damage for regen.
var _regen_timer: float = 0.0
## Whether regen is currently counting down.
var _regen_active: bool = false
## Timer for erratic direction changes.
var _erratic_timer: float = 0.0
## Randomized lateral offset applied during chase.
var _erratic_offset: Vector3 = Vector3.ZERO
## Sprint multiplier (randomly toggled).
var _sprint_multiplier: float = 1.0


func _ready() -> void:
	# Randomize size between 5 and 7 metres.
	titan_size = randf_range(5.0, 7.0)
	health = 2
	speed = 6.0
	grab_range = 3.0

	_apply_size_scale()
	super._ready()


## Scale the visual mesh and body collision to match titan_size.
func _apply_size_scale() -> void:
	var scale_factor: float = titan_size / 6.0  # 6 m is reference.
	var body_col: CollisionShape3D = $CollisionShape3D as CollisionShape3D
	if body_col and body_col.shape is CapsuleShape3D:
		var capsule: CapsuleShape3D = body_col.shape as CapsuleShape3D
		capsule.radius = 0.6 * scale_factor
		capsule.height = titan_size
		body_col.position.y = titan_size * 0.5

	var mesh: MeshInstance3D = $MeshInstance3D as MeshInstance3D
	if mesh:
		mesh.scale = Vector3(scale_factor, titan_size / 6.0, scale_factor * 0.6)
		mesh.position.y = titan_size * 0.5

	# Nape at back of neck.
	if nape_hitbox:
		nape_hitbox.position = Vector3(0.0, titan_size * 0.85, -0.5 * scale_factor)

	# Scale grab zone.
	if grab_zone:
		var grab_col: CollisionShape3D = grab_zone.get_child(0) as CollisionShape3D
		if grab_col and grab_col.shape is SphereShape3D:
			(grab_col.shape as SphereShape3D).radius = grab_range


func _physics_process(delta: float) -> void:
	_process_regen(delta)
	super._physics_process(delta)


## Health regeneration: after REGEN_DELAY seconds without taking lethal damage,
## restore 1 HP (up to starting health of 2).
func _process_regen(delta: float) -> void:
	if not is_alive or health >= 2:
		_regen_active = false
		_regen_timer = 0.0
		return

	if _regen_active:
		_regen_timer += delta
		if _regen_timer >= REGEN_DELAY:
			health = mini(health + 1, 2)
			_regen_active = false
			_regen_timer = 0.0


## Override nape damage to start regen timer if not killed.
func take_nape_damage(amount: int = 1) -> void:
	if not is_alive:
		return
	health -= amount
	_regen_active = true
	_regen_timer = 0.0
	if health <= 0:
		_die()
	else:
		stagger()


## Erratic chase: changes direction randomly, sprints in bursts, jumps.
func _process_chase(delta: float) -> void:
	if not player_target or not is_instance_valid(player_target):
		_transition_to(State.PATROL)
		return

	_erratic_timer += delta

	# Randomly change lateral offset and sprint multiplier.
	if _erratic_timer >= ERRATIC_INTERVAL:
		_erratic_timer = 0.0
		_erratic_offset = Vector3(
			randf_range(-1.0, 1.0),
			0.0,
			randf_range(-1.0, 1.0)
		).normalized() * randf_range(0.3, 0.8)
		_sprint_multiplier = randf_range(0.8, 1.6)

		# Random jump.
		if is_on_floor() and randf() < 0.3:
			velocity.y = JUMP_IMPULSE

	var direction: Vector3 = (player_target.global_position - global_position)
	direction.y = 0.0
	if direction.length_squared() > 0.01:
		direction = direction.normalized()

	# Apply erratic offset to chase direction.
	var move_dir: Vector3 = (direction + _erratic_offset).normalized()
	velocity.x = move_dir.x * speed * _sprint_multiplier
	velocity.z = move_dir.z * speed * _sprint_multiplier

	# Check grab range.
	var dist: float = global_position.distance_to(player_target.global_position)
	if dist <= grab_range:
		_transition_to(State.GRAB_ATTACK)


## Faster grab attack with shorter windup.
func _process_grab_attack(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0

	# Fast lunge.
	if player_target and is_instance_valid(player_target):
		var to_player: Vector3 = (player_target.global_position - global_position).normalized()
		velocity.x = to_player.x * speed * 2.0
		velocity.z = to_player.z * speed * 2.0

	_stagger_timer += delta
	if _stagger_timer >= 0.5:  # Faster windup than Pure Titan.
		_stagger_timer = 0.0
		_transition_to(State.CHASE)


## Apply grab effects with stronger throw.
func apply_grab_to_player(player: Node3D) -> void:
	player_grabbed.emit(self)
	var throw_dir: Vector3 = (player.global_position - global_position).normalized()
	throw_dir.y = 0.5
	throw_dir = throw_dir.normalized()
	if player.has_method("apply_impulse"):
		player.apply_impulse(throw_dir * THROW_FORCE)
