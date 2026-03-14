class_name MarleyanSquad
extends Node3D
## Zone 4 squad coordinator — spawns and commands 3–4 Marleyan units.
##
## Implements suppressive fire tactics: 2 units shoot while 1 repositions.
## Can call artillery strikes that telegraph with a red flare, then deal
## instant-death damage after a 3-second delay.

## Emitted when the squad calls an artillery strike at a position.
signal artillery_called(position: Vector3)
## Emitted when all squad members are eliminated.
signal squad_eliminated

## Scene to instantiate for each squad member.
@export var marleyan_scene: PackedScene
## Number of units to spawn (3 or 4).
@export var squad_size: int = 4

## Time between artillery strikes in seconds.
const ARTILLERY_COOLDOWN: float = 20.0
## Delay from flare to impact in seconds.
const ARTILLERY_DELAY: float = 3.0
## Radius of the artillery kill zone in metres.
const ARTILLERY_RADIUS: float = 5.0
## Time between tactical reassignments in seconds.
const TACTIC_INTERVAL: float = 4.0

## List of active squad members.
var members: Array[MarleyanBase] = []
## Player reference.
var player_target: Node3D = null
## Whether the squad has detected the player.
var _engaged: bool = false
## Timer for artillery cooldown.
var _artillery_timer: float = 0.0
## Whether artillery is ready to fire.
var _artillery_ready: bool = true
## Timer for tactical role rotation.
var _tactic_timer: float = 0.0
## Indices of members currently suppressing (shooting).
var _suppressors: Array[int] = []
## Index of the member currently repositioning.
var _mover_index: int = -1


func _ready() -> void:
	_spawn_squad()


func _process(delta: float) -> void:
	_clean_dead_members()

	if members.is_empty():
		squad_eliminated.emit()
		set_process(false)
		return

	_check_engagement()

	if _engaged:
		_tactic_timer += delta
		if _tactic_timer >= TACTIC_INTERVAL:
			_tactic_timer = 0.0
			_assign_tactics()

		# Artillery cooldown.
		if not _artillery_ready:
			_artillery_timer += delta
			if _artillery_timer >= ARTILLERY_COOLDOWN:
				_artillery_ready = true
				_artillery_timer = 0.0

		# Call artillery if ready and player is known.
		if _artillery_ready and player_target and is_instance_valid(player_target):
			_call_artillery(player_target.global_position)
			_artillery_ready = false
			_artillery_timer = 0.0


# ---------------------------------------------------------------------------
# Squad spawning
# ---------------------------------------------------------------------------

func _spawn_squad() -> void:
	squad_size = clampi(squad_size, 3, 4)
	for i: int in range(squad_size):
		var unit: MarleyanBase = _create_member(i)
		if unit:
			members.append(unit)


func _create_member(index: int) -> MarleyanBase:
	var unit: MarleyanBase
	if marleyan_scene:
		unit = marleyan_scene.instantiate() as MarleyanBase
	else:
		unit = MarleyanBase.new()
		# Attach minimal collision and mesh so it works standalone.
		var col: CollisionShape3D = CollisionShape3D.new()
		var capsule: CapsuleShape3D = CapsuleShape3D.new()
		capsule.radius = 0.3
		capsule.height = 1.8
		col.shape = capsule
		col.position.y = 0.9
		unit.add_child(col)

		var rc: RayCast3D = RayCast3D.new()
		rc.name = "RayCast3D"
		rc.target_position = Vector3(0.0, 0.0, -30.0)
		rc.enabled = true
		unit.add_child(rc)

	# Offset spawn positions in a line formation.
	var offset: Vector3 = Vector3(float(index) * 2.0 - float(squad_size) * 1.0, 0.0, 0.0)
	add_child(unit)
	unit.position = offset

	unit.marleyan_died.connect(_on_member_died)
	return unit


# ---------------------------------------------------------------------------
# Engagement detection
# ---------------------------------------------------------------------------

func _check_engagement() -> void:
	if _engaged:
		return

	# Use first member's detection to find the player.
	for member: MarleyanBase in members:
		if member.player_target and is_instance_valid(member.player_target):
			player_target = member.player_target
			_engaged = true
			_assign_tactics()
			break

	# Fallback: scan for player manually.
	if not _engaged:
		var players: Array[Node] = get_tree().get_nodes_in_group("player")
		for p: Node in players:
			if p is Node3D:
				for member: MarleyanBase in members:
					var dist: float = member.global_position.distance_to((p as Node3D).global_position)
					if dist <= member.detection_range:
						player_target = p as Node3D
						_engaged = true
						_assign_tactics()
						return


# ---------------------------------------------------------------------------
# Suppressive fire tactics
# ---------------------------------------------------------------------------

func _assign_tactics() -> void:
	if members.size() < 2:
		return

	_suppressors.clear()

	# Choose one member to reposition; the rest suppress.
	_mover_index = randi_range(0, members.size() - 1)

	for i: int in range(members.size()):
		var member: MarleyanBase = members[i]
		if not member.is_alive:
			continue

		if i == _mover_index:
			# This unit repositions (finds new cover).
			member.player_target = player_target
			member._transition_to(MarleyanBase.State.COVER)
		else:
			# These units suppress (shoot).
			_suppressors.append(i)
			member.player_target = player_target
			if member.ammo > 0:
				member._transition_to(MarleyanBase.State.SHOOTING)
			else:
				member._transition_to(MarleyanBase.State.RELOADING)


# ---------------------------------------------------------------------------
# Artillery strikes
# ---------------------------------------------------------------------------

func _call_artillery(target_pos: Vector3) -> void:
	artillery_called.emit(target_pos)

	# Create danger zone Area3D.
	var danger_zone: Area3D = Area3D.new()
	danger_zone.global_position = target_pos

	# Collision shape for the kill zone.
	var col: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = ARTILLERY_RADIUS
	col.shape = sphere
	danger_zone.add_child(col)

	# Set to kill zone layer (layer 7).
	danger_zone.collision_layer = 64  # Layer 7 = bit 6 = 2^6 = 64.
	danger_zone.collision_mask = 1    # Detect player (layer 1).

	# Red flare telegraph — GPUParticles3D.
	var flare: GPUParticles3D = _create_flare_particles()
	danger_zone.add_child(flare)

	get_tree().root.add_child(danger_zone)
	danger_zone.global_position = target_pos

	# Delay, then apply damage and clean up.
	var timer: SceneTreeTimer = get_tree().create_timer(ARTILLERY_DELAY)
	timer.timeout.connect(_artillery_impact.bind(danger_zone))


func _artillery_impact(danger_zone: Area3D) -> void:
	if not is_instance_valid(danger_zone):
		return

	# Check for player overlap.
	var bodies: Array[Node3D] = danger_zone.get_overlapping_bodies()
	for body: Node3D in bodies:
		if body.is_in_group("player"):
			# Instant kill via artillery.
			# HealthSystem.DamageSource.ARTILLERY == 3.
			if body.has_method("take_damage_from"):
				body.take_damage_from(3)
			elif body.has_node("HealthSystem"):
				var hs: Node = body.get_node("HealthSystem")
				if hs.has_method("take_damage_from"):
					hs.take_damage_from(3)

	# Clean up.
	danger_zone.queue_free()


func _create_flare_particles() -> GPUParticles3D:
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.emitting = true
	particles.amount = 20
	particles.lifetime = ARTILLERY_DELAY
	particles.one_shot = true
	particles.explosiveness = 0.1

	var mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	mat.direction = Vector3(0.0, 1.0, 0.0)
	mat.spread = 15.0
	mat.initial_velocity_min = 2.0
	mat.initial_velocity_max = 4.0
	mat.gravity = Vector3(0.0, -1.0, 0.0)
	mat.color = Color(1.0, 0.2, 0.1, 1.0)  # Red flare.
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 1.0
	particles.process_material = mat

	# Simple mesh for each particle.
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.2
	particles.draw_pass_1 = mesh

	return particles


# ---------------------------------------------------------------------------
# Member management
# ---------------------------------------------------------------------------

func _clean_dead_members() -> void:
	members = members.filter(func(m: MarleyanBase) -> bool:
		return is_instance_valid(m) and m.is_alive
	)


func _on_member_died(marleyan: MarleyanBase) -> void:
	_clean_dead_members()
	if members.is_empty():
		squad_eliminated.emit()
