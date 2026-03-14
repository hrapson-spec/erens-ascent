class_name PureTitan
extends TitanBase
## 3–4 m Pure Titan. Slow, predictable, one-hit nape kill.
##
## Patrols the mountain, chases the player on detection, and attempts a grab
## attack that deals 1 HP damage and throws the player backward.

## Throw force applied to the player on a successful grab.
const THROW_FORCE: float = 8.0


func _ready() -> void:
	# Randomize size between 3 and 4 metres.
	titan_size = randf_range(3.0, 4.0)
	health = 1
	speed = 3.0
	grab_range = 2.0

	# Scale collision and mesh to match titan_size.
	_apply_size_scale()

	super._ready()


## Scale the visual mesh and body collision to match titan_size.
func _apply_size_scale() -> void:
	var scale_factor: float = titan_size / 4.0  # 4 m is the reference size.
	var body_col: CollisionShape3D = $CollisionShape3D as CollisionShape3D
	if body_col and body_col.shape is CapsuleShape3D:
		var capsule: CapsuleShape3D = body_col.shape as CapsuleShape3D
		capsule.radius = 0.5 * scale_factor
		capsule.height = titan_size
		body_col.position.y = titan_size * 0.5

	var mesh: MeshInstance3D = $MeshInstance3D as MeshInstance3D
	if mesh:
		mesh.scale = Vector3(scale_factor, titan_size / 4.0, scale_factor * 0.6)
		mesh.position.y = titan_size * 0.5

	# Position nape hitbox at back of neck.
	if nape_hitbox:
		nape_hitbox.position = Vector3(0.0, titan_size * 0.85, -0.4 * scale_factor)

	# Scale grab zone.
	if grab_zone:
		var grab_col: CollisionShape3D = grab_zone.get_child(0) as CollisionShape3D
		if grab_col and grab_col.shape is SphereShape3D:
			(grab_col.shape as SphereShape3D).radius = grab_range


## Override chase to keep it simple and predictable (no deviation).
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


## Override grab to apply damage + throw.
func _process_grab_attack(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0

	# Lunge briefly toward player.
	if player_target and is_instance_valid(player_target):
		var to_player: Vector3 = (player_target.global_position - global_position).normalized()
		velocity.x = to_player.x * speed * 1.5
		velocity.z = to_player.z * speed * 1.5

	_stagger_timer += delta
	if _stagger_timer >= 0.8:
		# Grab window passed — return to chase.
		_stagger_timer = 0.0
		_transition_to(State.CHASE)


## Called externally (e.g. by GrabZone signal handler) to apply grab effects.
func apply_grab_to_player(player: Node3D) -> void:
	player_grabbed.emit(self)
	# Apply throw direction away from titan.
	var throw_dir: Vector3 = (player.global_position - global_position).normalized()
	throw_dir.y = 0.4  # Upward arc.
	throw_dir = throw_dir.normalized()
	if player.has_method("apply_impulse"):
		player.apply_impulse(throw_dir * THROW_FORCE)
