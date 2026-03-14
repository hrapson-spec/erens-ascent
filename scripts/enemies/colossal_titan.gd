extends Node3D
## Colossal Titan — Zone 5 boss fight.
##
## A fully custom boss with three scripted phases. Unlike standard titans,
## this is NOT a CharacterBody3D — it uses a Node3D root with procedural
## movement. The boss is anchored in the crater center, rotating to face
## the player, and only its upper body is visible above the rim.
##
## Phase 1: Steam Wall — rotating steam columns, player strikes hand tendons.
## Phase 2: Swipe Attacks — arm sweeps, grab attacks, artillery barrages.
## Phase 3: Titan vs Titan — player auto-transforms, punches the nape.
##
## Boss health: 12 total (4 per phase). Tendons take 2 strikes each (4 total
## per phase). Phase 3 nape takes 3 punches.

# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal phase_changed(phase_number: int)
signal boss_defeated
signal boss_staggered

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

## Physics layer bits.
const LAYER_NAPE: int = 128       # Layer 8 (bit 7) — weak point detection.
const LAYER_KILL_ZONE: int = 64   # Layer 7

## Boss dimensions.
const BOSS_HEIGHT: float = 60.0   # Total height of the boss model.
const BODY_WIDTH: float = 12.0
const BODY_DEPTH: float = 8.0
const ARM_LENGTH: float = 25.0
const ARM_WIDTH: float = 4.0
const ARM_DEPTH: float = 3.5

## Arena geometry (mirrored from zone_5.gd).
const ARENA_CENTER_Y: float = 3400.0
const ARENA_OUTER_RADIUS: float = 25.0

## Health.
const MAX_HEALTH: int = 12
const PHASE_1_THRESHOLD: int = 8   # Phase 1 ends at this HP.
const PHASE_2_THRESHOLD: int = 4   # Phase 2 ends at this HP.
const TENDONS_PER_PHASE: int = 4   # Total tendon strikes to end a phase.
const NAPE_STRIKES_TO_WIN: int = 3 # Phase 3 nape punches to win.

## Phase 1 — Steam wall.
const STEAM_ROTATION_SPEED: float = 15.0  # Degrees per second.
const STEAM_COLUMN_WIDTH: float = 10.0
const STEAM_COLUMN_HEIGHT: float = 30.0
const PHASE1_SWIPE_INTERVAL: float = 8.0
const PHASE1_SWIPE_TELEGRAPH: float = 2.0

## Phase 2 — Swipe attacks.
const SWIPE_TELEGRAPH: float = 1.5
const SWIPE_ARC: float = 120.0     # Degrees swept.
const SWIPE_DAMAGE: int = 2
const SWIPE_INTERVAL: float = 4.0
const GRAB_TELEGRAPH: float = 2.0
const GRAB_DAMAGE: int = 1
const GRAB_HOLD_DURATION: float = 2.0
const ARTILLERY_INTERVAL: float = 15.0
const ARTILLERY_DELAY: float = 3.0
const ARTILLERY_RADIUS: float = 5.0

## Phase 3 — Titan vs Titan.
const SLAM_TELEGRAPH: float = 2.0
const STEAM_BLAST_TELEGRAPH: float = 1.5
const PHASE3_GRAB_TELEGRAPH: float = 1.0
const NAPE_DAMAGE_PER_PUNCH: int = 1
const BOSS_FACE_SPEED: float = 45.0  # Degrees per second rotation to face player.
const PHASE3_ATTACK_INTERVAL: float = 3.0

## Phase 3 auto-transform.
const AUTO_TRANSFORM_DELAY: float = 5.0

## Colors.
const FLESH_COLOR := Color(0.75, 0.55, 0.45, 1.0)
const FLESH_DARK_COLOR := Color(0.60, 0.40, 0.32, 1.0)
const TENDON_COLOR := Color(0.85, 0.35, 0.25, 1.0)
const STEAM_COLOR := Color(0.85, 0.85, 0.85, 0.5)

# ---------------------------------------------------------------------------
# Boss state
# ---------------------------------------------------------------------------

enum Phase {
	PHASE_1,  ## Steam wall + tendon strikes.
	PHASE_2,  ## Swipe attacks + artillery.
	PHASE_3,  ## Titan vs Titan (nape exposed).
	DEFEATED, ## Boss is dead.
}

enum AttackState {
	IDLE,
	TELEGRAPHING,
	ATTACKING,
	STAGGERED,
	TRANSITIONING,
}

var current_phase: Phase = Phase.PHASE_1
var attack_state: AttackState = AttackState.IDLE
var boss_health: int = MAX_HEALTH
var is_alive: bool = true

## Tendon tracking — strikes landed this phase.
var _tendon_strikes: int = 0
## Nape strikes landed (Phase 3 only).
var _nape_strikes: int = 0

## Player reference.
var player_target: Node3D = null

## Timers.
var _attack_timer: float = 0.0
var _telegraph_timer: float = 0.0
var _stagger_timer: float = 0.0
var _artillery_timer: float = 0.0
var _phase3_transform_timer: float = 0.0
var _phase3_attack_timer: float = 0.0
var _grab_hold_timer: float = 0.0

## Phase 1 specific.
var _steam_rotation_angle: float = 0.0

## Phase 2 specific.
var _next_swipe_left: bool = true
var _grab_cooldown: float = 0.0

## Phase 3 specific.
var _phase3_started: bool = false
var _phase3_attack_index: int = 0
var _player_transformed: bool = false

## Active attack zones (for cleanup).
var _active_attack_zones: Array[Area3D] = []

# ---------------------------------------------------------------------------
# Node references (built in _ready)
# ---------------------------------------------------------------------------

var _body_mesh: MeshInstance3D
var _left_arm: Node3D
var _right_arm: Node3D
var _left_arm_mesh: MeshInstance3D
var _right_arm_mesh: MeshInstance3D
var _left_tendon: Area3D
var _right_tendon: Area3D
var _nape_hitbox: Area3D
var _steam_emitters: Node3D
var _steam_columns: Array[Node3D] = []
var _grab_zone: Area3D
var _left_sweep_zone: Area3D
var _right_sweep_zone: Area3D
var _rotation_pivot: Node3D

## Audio placeholders.
var _audio_swipe: AudioStreamPlayer3D
var _audio_slam: AudioStreamPlayer3D
var _audio_steam: AudioStreamPlayer3D
var _audio_roar: AudioStreamPlayer3D


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	_build_boss_scene_tree()
	_connect_signals()
	_find_player()

	# Start in Phase 1.
	_enter_phase_1()


func _process(delta: float) -> void:
	if not is_alive:
		return

	_find_player()
	_rotate_to_face_player(delta)

	match current_phase:
		Phase.PHASE_1:
			_process_phase_1(delta)
			_tick_column_steam_damage(delta)
		Phase.PHASE_2:
			_process_phase_2(delta)
		Phase.PHASE_3:
			_process_phase_3(delta)
		Phase.DEFEATED:
			pass


# ---------------------------------------------------------------------------
# Build the boss scene tree procedurally
# ---------------------------------------------------------------------------

func _build_boss_scene_tree() -> void:
	# Rotation pivot — the boss rotates around this to face the player.
	_rotation_pivot = Node3D.new()
	_rotation_pivot.name = "RotationPivot"
	add_child(_rotation_pivot)

	# Body — large box placeholder, flesh-colored. Upper body visible above rim.
	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "Body"
	var body_box := BoxMesh.new()
	body_box.size = Vector3(BODY_WIDTH, BOSS_HEIGHT, BODY_DEPTH)
	_body_mesh.mesh = body_box
	_body_mesh.position.y = BOSS_HEIGHT * 0.5

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = FLESH_COLOR
	body_mat.roughness = 0.85
	_body_mesh.set_surface_override_material(0, body_mat)
	_rotation_pivot.add_child(_body_mesh)

	# --- Left Arm ---
	_left_arm = Node3D.new()
	_left_arm.name = "LeftArm"
	_left_arm.position = Vector3(-BODY_WIDTH * 0.5 - ARM_WIDTH * 0.5, BOSS_HEIGHT * 0.75, 0.0)
	_rotation_pivot.add_child(_left_arm)

	_left_arm_mesh = MeshInstance3D.new()
	_left_arm_mesh.name = "ArmMesh"
	var left_arm_box := BoxMesh.new()
	left_arm_box.size = Vector3(ARM_WIDTH, ARM_LENGTH, ARM_DEPTH)
	_left_arm_mesh.mesh = left_arm_box
	_left_arm_mesh.position.y = -ARM_LENGTH * 0.5

	var arm_mat := StandardMaterial3D.new()
	arm_mat.albedo_color = FLESH_DARK_COLOR
	arm_mat.roughness = 0.9
	_left_arm_mesh.set_surface_override_material(0, arm_mat)
	_left_arm.add_child(_left_arm_mesh)

	# Left arm sweep zone (activated during swipes).
	_left_sweep_zone = _create_sweep_area("LeftArmSweepZone")
	_left_sweep_zone.position = Vector3(0.0, -ARM_LENGTH, 0.0)
	_left_arm.add_child(_left_sweep_zone)

	# --- Right Arm ---
	_right_arm = Node3D.new()
	_right_arm.name = "RightArm"
	_right_arm.position = Vector3(BODY_WIDTH * 0.5 + ARM_WIDTH * 0.5, BOSS_HEIGHT * 0.75, 0.0)
	_rotation_pivot.add_child(_right_arm)

	_right_arm_mesh = MeshInstance3D.new()
	_right_arm_mesh.name = "ArmMesh"
	var right_arm_box := BoxMesh.new()
	right_arm_box.size = Vector3(ARM_WIDTH, ARM_LENGTH, ARM_DEPTH)
	_right_arm_mesh.mesh = right_arm_box
	_right_arm_mesh.position.y = -ARM_LENGTH * 0.5
	_right_arm_mesh.set_surface_override_material(0, arm_mat.duplicate())
	_right_arm.add_child(_right_arm_mesh)

	# Right arm sweep zone.
	_right_sweep_zone = _create_sweep_area("RightArmSweepZone")
	_right_sweep_zone.position = Vector3(0.0, -ARM_LENGTH, 0.0)
	_right_arm.add_child(_right_sweep_zone)

	# --- Left Tendon (hit zone) ---
	_left_tendon = _create_tendon_area("LeftTendon")
	# Position at the wrist area of the left arm.
	_left_tendon.position = Vector3(
		-BODY_WIDTH * 0.5 - ARM_WIDTH,
		BOSS_HEIGHT * 0.75 - ARM_LENGTH + 2.0,
		BODY_DEPTH * 0.5 + 1.0
	)
	_rotation_pivot.add_child(_left_tendon)

	# --- Right Tendon (hit zone) ---
	_right_tendon = _create_tendon_area("RightTendon")
	_right_tendon.position = Vector3(
		BODY_WIDTH * 0.5 + ARM_WIDTH,
		BOSS_HEIGHT * 0.75 - ARM_LENGTH + 2.0,
		BODY_DEPTH * 0.5 + 1.0
	)
	_rotation_pivot.add_child(_right_tendon)

	# --- Nape Hitbox (Phase 3 only) ---
	_nape_hitbox = Area3D.new()
	_nape_hitbox.name = "NapeHitbox"
	_nape_hitbox.collision_layer = LAYER_NAPE
	_nape_hitbox.collision_mask = 0
	_nape_hitbox.monitoring = false
	_nape_hitbox.monitorable = true
	# Position on the back of the neck.
	_nape_hitbox.position = Vector3(0.0, BOSS_HEIGHT * 0.85, -BODY_DEPTH * 0.5 - 1.5)

	var nape_col := CollisionShape3D.new()
	var nape_shape := BoxShape3D.new()
	nape_shape.size = Vector3(3.0, 3.0, 2.0)
	nape_col.shape = nape_shape
	_nape_hitbox.add_child(nape_col)

	# Visual indicator for the nape.
	var nape_mesh := MeshInstance3D.new()
	var nape_box := BoxMesh.new()
	nape_box.size = Vector3(3.0, 3.0, 2.0)
	nape_mesh.mesh = nape_box
	var nape_mat := StandardMaterial3D.new()
	nape_mat.albedo_color = TENDON_COLOR
	nape_mat.emission_enabled = true
	nape_mat.emission = Color(0.8, 0.2, 0.1, 1.0)
	nape_mat.emission_energy_multiplier = 0.5
	nape_mesh.set_surface_override_material(0, nape_mat)
	_nape_hitbox.add_child(nape_mesh)

	_rotation_pivot.add_child(_nape_hitbox)

	# --- Steam Emitters (Phase 1) ---
	_steam_emitters = Node3D.new()
	_steam_emitters.name = "SteamEmitters"
	_steam_emitters.position.y = BOSS_HEIGHT * 0.5
	_rotation_pivot.add_child(_steam_emitters)

	# 3 steam columns, evenly spaced.
	for i in range(3):
		var angle: float = float(i) * TAU / 3.0
		var column := _create_steam_column(angle, i)
		_steam_columns.append(column)
		_steam_emitters.add_child(column)

	# --- Grab Zone ---
	_grab_zone = Area3D.new()
	_grab_zone.name = "GrabZone"
	_grab_zone.collision_layer = 0
	_grab_zone.collision_mask = 1
	_grab_zone.monitoring = false
	_grab_zone.position = Vector3(0.0, BOSS_HEIGHT * 0.5, BODY_DEPTH * 0.5 + 5.0)

	var grab_col := CollisionShape3D.new()
	var grab_shape := BoxShape3D.new()
	grab_shape.size = Vector3(8.0, 10.0, 8.0)
	grab_col.shape = grab_shape
	_grab_zone.add_child(grab_col)

	_grab_zone.body_entered.connect(_on_grab_zone_body_entered)
	_rotation_pivot.add_child(_grab_zone)

	# --- Audio placeholders ---
	_audio_swipe = AudioStreamPlayer3D.new()
	_audio_swipe.name = "AudioSwipe"
	add_child(_audio_swipe)

	_audio_slam = AudioStreamPlayer3D.new()
	_audio_slam.name = "AudioSlam"
	add_child(_audio_slam)

	_audio_steam = AudioStreamPlayer3D.new()
	_audio_steam.name = "AudioSteam"
	add_child(_audio_steam)

	_audio_roar = AudioStreamPlayer3D.new()
	_audio_roar.name = "AudioRoar"
	add_child(_audio_roar)


func _create_sweep_area(area_name: String) -> Area3D:
	var area := Area3D.new()
	area.name = area_name
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = false

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(ARM_WIDTH + 4.0, 6.0, ARENA_OUTER_RADIUS * 1.5)
	col.shape = shape
	area.add_child(col)

	area.body_entered.connect(_on_sweep_zone_body_entered)
	return area


func _create_tendon_area(tendon_name: String) -> Area3D:
	var area := Area3D.new()
	area.name = tendon_name
	area.collision_layer = LAYER_NAPE  # Layer 8 for weak point detection.
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.5, 2.5, 2.0)
	col.shape = shape
	area.add_child(col)

	# Visual — reddish tendon mesh.
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2.5, 2.5, 2.0)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TENDON_COLOR
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.3, 0.15, 1.0)
	mat.emission_energy_multiplier = 0.8
	mesh.set_surface_override_material(0, mat)
	area.add_child(mesh)

	area.area_entered.connect(_on_tendon_area_entered.bind(tendon_name))
	return area


func _create_steam_column(base_angle: float, index: int) -> Node3D:
	var column_root := Node3D.new()
	column_root.name = "SteamColumn_%d" % index

	# Position at the arena rim radius.
	var radius: float = ARENA_OUTER_RADIUS - 2.0
	column_root.position = Vector3(
		cos(base_angle) * radius,
		0.0,
		sin(base_angle) * radius
	)

	# Damage Area3D.
	var damage_area := Area3D.new()
	damage_area.name = "DamageZone"
	damage_area.collision_layer = 0
	damage_area.collision_mask = 1
	damage_area.monitoring = true

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = STEAM_COLUMN_WIDTH * 0.5
	shape.height = STEAM_COLUMN_HEIGHT
	col.shape = shape
	col.position.y = STEAM_COLUMN_HEIGHT * 0.5
	damage_area.add_child(col)

	damage_area.body_entered.connect(_on_steam_column_body_entered)
	damage_area.body_exited.connect(_on_steam_column_body_exited)
	column_root.add_child(damage_area)

	# Visual: GPUParticles3D — tall white/grey steam column.
	var particles := GPUParticles3D.new()
	particles.name = "SteamParticles"
	particles.emitting = true
	particles.amount = 60
	particles.lifetime = 2.5
	particles.explosiveness = 0.05
	particles.position.y = 0.0

	var p_mat := ParticleProcessMaterial.new()
	p_mat.direction = Vector3(0.0, 1.0, 0.0)
	p_mat.spread = 8.0
	p_mat.initial_velocity_min = 4.0
	p_mat.initial_velocity_max = 8.0
	p_mat.gravity = Vector3(0.0, 0.5, 0.0)
	p_mat.color = STEAM_COLOR
	p_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p_mat.emission_sphere_radius = STEAM_COLUMN_WIDTH * 0.3
	p_mat.scale_min = 2.0
	p_mat.scale_max = 5.0
	particles.process_material = p_mat

	var p_mesh := SphereMesh.new()
	p_mesh.radius = 0.5
	p_mesh.height = 1.0
	particles.draw_pass_1 = p_mesh

	column_root.add_child(particles)

	return column_root


# ---------------------------------------------------------------------------
# Signal connections
# ---------------------------------------------------------------------------

func _connect_signals() -> void:
	# Tendon and nape signals are connected in their creation methods.
	# Nape hitbox also needs a weapon hitbox listener.
	_nape_hitbox.area_entered.connect(_on_nape_hitbox_area_entered)


# ---------------------------------------------------------------------------
# Player finding
# ---------------------------------------------------------------------------

func _find_player() -> void:
	if player_target and is_instance_valid(player_target):
		return

	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	for p: Node in players:
		if p is Node3D:
			player_target = p as Node3D
			return


# ---------------------------------------------------------------------------
# Boss rotation — always face the player
# ---------------------------------------------------------------------------

func _rotate_to_face_player(delta: float) -> void:
	if not player_target or not is_instance_valid(player_target):
		return

	var target_pos := player_target.global_position
	var boss_pos := global_position
	var direction := Vector3(target_pos.x - boss_pos.x, 0.0, target_pos.z - boss_pos.z)

	if direction.length_squared() < 0.01:
		return

	var target_angle: float = atan2(direction.x, direction.z)
	var current_angle: float = _rotation_pivot.rotation.y

	var angle_diff: float = target_angle - current_angle
	# Normalize to [-PI, PI].
	while angle_diff > PI:
		angle_diff -= TAU
	while angle_diff < -PI:
		angle_diff += TAU

	var max_rotation: float = deg_to_rad(BOSS_FACE_SPEED) * delta
	var rotation_step: float = clampf(angle_diff, -max_rotation, max_rotation)
	_rotation_pivot.rotation.y += rotation_step


# ---------------------------------------------------------------------------
# Phase 1 — Steam Wall
# ---------------------------------------------------------------------------

func _enter_phase_1() -> void:
	current_phase = Phase.PHASE_1
	attack_state = AttackState.IDLE
	_tendon_strikes = 0
	_attack_timer = 0.0

	# Enable steam columns.
	_set_steam_columns_active(true)

	# Enable tendons.
	_left_tendon.monitorable = true
	_right_tendon.monitorable = true

	# Disable nape.
	_nape_hitbox.monitorable = false

	phase_changed.emit(1)


func _process_phase_1(delta: float) -> void:
	# Rotate steam columns around the crater.
	_steam_rotation_angle += STEAM_ROTATION_SPEED * delta
	if _steam_rotation_angle >= 360.0:
		_steam_rotation_angle -= 360.0
	_steam_emitters.rotation_degrees.y = _steam_rotation_angle

	# Tick steam damage for overlapping players.
	# (Steam column damage is handled by the column's own body_entered/exited
	# signals using the zone_5 steam system approach.)

	# Occasional swipe telegraph.
	_attack_timer += delta
	match attack_state:
		AttackState.IDLE:
			if _attack_timer >= PHASE1_SWIPE_INTERVAL:
				_attack_timer = 0.0
				_telegraph_timer = 0.0
				attack_state = AttackState.TELEGRAPHING
		AttackState.TELEGRAPHING:
			_telegraph_timer += delta
			# Visual telegraph: arm pulls back.
			var arm: Node3D = _left_arm if _next_swipe_left else _right_arm
			arm.rotation_degrees.z = lerpf(0.0, 30.0 if _next_swipe_left else -30.0, _telegraph_timer / PHASE1_SWIPE_TELEGRAPH)

			if _telegraph_timer >= PHASE1_SWIPE_TELEGRAPH:
				_execute_slow_swipe()
				attack_state = AttackState.ATTACKING
		AttackState.ATTACKING:
			_telegraph_timer += delta
			if _telegraph_timer >= 1.0:
				_end_swipe()
				attack_state = AttackState.IDLE
				_next_swipe_left = not _next_swipe_left
		AttackState.STAGGERED:
			_stagger_timer += delta
			if _stagger_timer >= 2.0:
				attack_state = AttackState.IDLE
				_attack_timer = 0.0


func _set_steam_columns_active(active: bool) -> void:
	for column: Node3D in _steam_columns:
		var damage_zone: Area3D = column.get_node_or_null("DamageZone") as Area3D
		if damage_zone:
			damage_zone.monitoring = active
		var particles: GPUParticles3D = column.get_node_or_null("SteamParticles") as GPUParticles3D
		if particles:
			particles.emitting = active


# ---------------------------------------------------------------------------
# Phase 2 — Swipe Attacks
# ---------------------------------------------------------------------------

func _enter_phase_2() -> void:
	current_phase = Phase.PHASE_2
	attack_state = AttackState.IDLE
	_tendon_strikes = 0
	_attack_timer = 0.0
	_artillery_timer = 0.0
	_grab_cooldown = 0.0

	# Disable steam columns.
	_set_steam_columns_active(false)

	# Re-enable tendons (they regenerated).
	_left_tendon.monitorable = true
	_right_tendon.monitorable = true

	# Reset tendon visuals.
	_reset_tendon_visual(_left_tendon)
	_reset_tendon_visual(_right_tendon)

	boss_health = PHASE_1_THRESHOLD
	phase_changed.emit(2)


func _process_phase_2(delta: float) -> void:
	_attack_timer += delta
	_artillery_timer += delta
	_grab_cooldown -= delta

	match attack_state:
		AttackState.IDLE:
			if _attack_timer >= SWIPE_INTERVAL:
				_attack_timer = 0.0
				_telegraph_timer = 0.0
				attack_state = AttackState.TELEGRAPHING
		AttackState.TELEGRAPHING:
			_telegraph_timer += delta
			# Visual telegraph: arm pulls back.
			var arm: Node3D = _left_arm if _next_swipe_left else _right_arm
			var pull_angle: float = 45.0 if _next_swipe_left else -45.0
			arm.rotation_degrees.z = lerpf(0.0, pull_angle, _telegraph_timer / SWIPE_TELEGRAPH)

			if _telegraph_timer >= SWIPE_TELEGRAPH:
				_execute_swipe()
				attack_state = AttackState.ATTACKING
				_telegraph_timer = 0.0
		AttackState.ATTACKING:
			_telegraph_timer += delta
			if _telegraph_timer >= 0.8:
				_end_swipe()
				attack_state = AttackState.IDLE
				_next_swipe_left = not _next_swipe_left

				# Chance of grab attack between swipes.
				if _grab_cooldown <= 0.0 and player_target and is_instance_valid(player_target):
					var dist: float = global_position.distance_to(player_target.global_position)
					if dist < 30.0 and randf() < 0.35:
						_start_grab_attack()
						_grab_cooldown = 10.0
		AttackState.STAGGERED:
			_stagger_timer += delta
			if _stagger_timer >= 2.0:
				attack_state = AttackState.IDLE
				_attack_timer = 0.0

	# Artillery barrages — 2 strikes every 15 seconds.
	if _artillery_timer >= ARTILLERY_INTERVAL:
		_artillery_timer = 0.0
		if player_target and is_instance_valid(player_target):
			_call_artillery(player_target.global_position)
			# Second strike slightly offset.
			var offset := Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(-5.0, 5.0))
			_call_artillery(player_target.global_position + offset)


# ---------------------------------------------------------------------------
# Phase 3 — Titan vs Titan
# ---------------------------------------------------------------------------

func _enter_phase_3() -> void:
	current_phase = Phase.PHASE_3
	attack_state = AttackState.TRANSITIONING
	_nape_strikes = 0
	_phase3_transform_timer = 0.0
	_phase3_started = false
	_player_transformed = false
	_phase3_attack_timer = 0.0
	_phase3_attack_index = 0

	# Disable steam and tendons.
	_set_steam_columns_active(false)
	_left_tendon.monitorable = false
	_right_tendon.monitorable = false

	# Enable nape hitbox.
	_nape_hitbox.monitorable = true

	# Boss kneels — lower the body position.
	var tween := create_tween()
	tween.tween_property(_body_mesh, "position:y", BOSS_HEIGHT * 0.35, 1.5)
	tween.parallel().tween_property(_left_arm, "position:y", BOSS_HEIGHT * 0.55, 1.5)
	tween.parallel().tween_property(_right_arm, "position:y", BOSS_HEIGHT * 0.55, 1.5)

	boss_health = PHASE_2_THRESHOLD
	phase_changed.emit(3)

	# Fill rage meter to 100 automatically.
	_auto_fill_rage()


func _auto_fill_rage() -> void:
	# Find the rage meter on the player or in the scene tree.
	if player_target and is_instance_valid(player_target):
		var rage: RageMeter = player_target.get_node_or_null("RageMeter") as RageMeter
		if rage:
			# Force rage to max.
			while rage.rage < RageMeter.MAX_RAGE:
				rage.on_kill()  # Each call adds 20 rage.


func _process_phase_3(delta: float) -> void:
	if not _phase3_started:
		_phase3_transform_timer += delta

		# Check if player has transformed.
		if player_target and is_instance_valid(player_target):
			var rage: RageMeter = player_target.get_node_or_null("RageMeter") as RageMeter
			if rage and rage.in_titan_form:
				_player_transformed = true
				_phase3_started = true
				attack_state = AttackState.IDLE
				_phase3_attack_timer = 0.0
				return

		# Auto-transform after delay.
		if _phase3_transform_timer >= AUTO_TRANSFORM_DELAY and not _player_transformed:
			if player_target and is_instance_valid(player_target):
				var rage: RageMeter = player_target.get_node_or_null("RageMeter") as RageMeter
				if rage and rage.is_full():
					rage.try_transform()
					_player_transformed = true
					_phase3_started = true
					attack_state = AttackState.IDLE
					_phase3_attack_timer = 0.0
		return

	# Phase 3 active combat.
	_phase3_attack_timer += delta

	match attack_state:
		AttackState.IDLE:
			if _phase3_attack_timer >= PHASE3_ATTACK_INTERVAL:
				_phase3_attack_timer = 0.0
				_telegraph_timer = 0.0

				# Cycle through attacks.
				match _phase3_attack_index % 3:
					0:
						_start_overhead_slam()
					1:
						_start_steam_blast()
					2:
						_start_phase3_grab()
				_phase3_attack_index += 1
				attack_state = AttackState.TELEGRAPHING

		AttackState.TELEGRAPHING:
			_telegraph_timer += delta
			# Telegraph handled by individual attack methods.

		AttackState.ATTACKING:
			_telegraph_timer += delta
			if _telegraph_timer >= 1.0:
				_cleanup_active_attacks()
				attack_state = AttackState.IDLE
				_phase3_attack_timer = 0.0

		AttackState.STAGGERED:
			_stagger_timer += delta
			if _stagger_timer >= 1.5:
				attack_state = AttackState.IDLE
				_phase3_attack_timer = 0.0


# ---------------------------------------------------------------------------
# Attack implementations
# ---------------------------------------------------------------------------

## Phase 1: Slow sweeping swipe (less dangerous).
func _execute_slow_swipe() -> void:
	var sweep: Area3D = _left_sweep_zone if _next_swipe_left else _right_sweep_zone
	sweep.monitoring = true
	_trigger_camera_shake(0.3)


## Phase 2: Fast, dangerous swipe with knockback.
func _execute_swipe() -> void:
	var sweep: Area3D = _left_sweep_zone if _next_swipe_left else _right_sweep_zone
	sweep.monitoring = true

	# Animate the arm swinging across.
	var arm: Node3D = _left_arm if _next_swipe_left else _right_arm
	var tween := create_tween()
	var swing_target: float = -60.0 if _next_swipe_left else 60.0
	tween.tween_property(arm, "rotation_degrees:z", swing_target, 0.5)
	tween.tween_property(arm, "rotation_degrees:z", 0.0, 0.3)

	_trigger_camera_shake(0.5)


func _end_swipe() -> void:
	_left_sweep_zone.monitoring = false
	_right_sweep_zone.monitoring = false

	# Reset arm rotation.
	_left_arm.rotation_degrees.z = 0.0
	_right_arm.rotation_degrees.z = 0.0


## Phase 2: Grab attack.
func _start_grab_attack() -> void:
	_telegraph_timer = 0.0
	attack_state = AttackState.TELEGRAPHING

	# After telegraph delay, activate grab zone.
	var timer := get_tree().create_timer(GRAB_TELEGRAPH)
	timer.timeout.connect(_execute_grab)


func _execute_grab() -> void:
	if attack_state != AttackState.TELEGRAPHING:
		return
	_grab_zone.monitoring = true
	attack_state = AttackState.ATTACKING
	_telegraph_timer = 0.0

	# Deactivate after a short window.
	var timer := get_tree().create_timer(1.0)
	timer.timeout.connect(_end_grab)


func _end_grab() -> void:
	_grab_zone.monitoring = false


## Phase 3: Overhead slam.
func _start_overhead_slam() -> void:
	# Visual telegraph: both arms raise up.
	var tween := create_tween()
	tween.tween_property(_left_arm, "rotation_degrees:x", -45.0, SLAM_TELEGRAPH * 0.5)
	tween.parallel().tween_property(_right_arm, "rotation_degrees:x", -45.0, SLAM_TELEGRAPH * 0.5)

	var timer := get_tree().create_timer(SLAM_TELEGRAPH)
	timer.timeout.connect(_execute_overhead_slam)


func _execute_overhead_slam() -> void:
	if current_phase != Phase.PHASE_3:
		return

	attack_state = AttackState.ATTACKING
	_telegraph_timer = 0.0

	# Slam arms down.
	var tween := create_tween()
	tween.tween_property(_left_arm, "rotation_degrees:x", 30.0, 0.3)
	tween.parallel().tween_property(_right_arm, "rotation_degrees:x", 30.0, 0.3)
	tween.tween_property(_left_arm, "rotation_degrees:x", 0.0, 0.5)
	tween.parallel().tween_property(_right_arm, "rotation_degrees:x", 0.0, 0.5)

	# Create slam damage zone in front of the boss.
	if player_target and is_instance_valid(player_target):
		var forward: Vector3 = -_rotation_pivot.basis.z
		var slam_pos: Vector3 = global_position + forward * (ARENA_OUTER_RADIUS * 0.7)
		slam_pos.y = ARENA_CENTER_Y

		var slam_zone := _create_attack_area(slam_pos, Vector3(12.0, 6.0, 12.0), 2)
		_active_attack_zones.append(slam_zone)

	_trigger_camera_shake(0.8)


## Phase 3: Steam blast (cone of steam forward).
func _start_steam_blast() -> void:
	# Visual telegraph: steam begins to build.
	var timer := get_tree().create_timer(STEAM_BLAST_TELEGRAPH)
	timer.timeout.connect(_execute_steam_blast)


func _execute_steam_blast() -> void:
	if current_phase != Phase.PHASE_3:
		return

	attack_state = AttackState.ATTACKING
	_telegraph_timer = 0.0

	# Create a cone-like series of damage zones in front of the boss.
	if player_target and is_instance_valid(player_target):
		var forward: Vector3 = -_rotation_pivot.basis.z
		for dist in [10.0, 18.0, 26.0]:
			var blast_pos: Vector3 = global_position + forward * dist
			blast_pos.y = ARENA_CENTER_Y
			var width: float = 4.0 + dist * 0.3
			var zone := _create_attack_area(blast_pos, Vector3(width, 6.0, 6.0), 1)
			_active_attack_zones.append(zone)

	_trigger_camera_shake(0.4)


## Phase 3: Grab attack (faster).
func _start_phase3_grab() -> void:
	var timer := get_tree().create_timer(PHASE3_GRAB_TELEGRAPH)
	timer.timeout.connect(_execute_phase3_grab)


func _execute_phase3_grab() -> void:
	if current_phase != Phase.PHASE_3:
		return

	attack_state = AttackState.ATTACKING
	_telegraph_timer = 0.0
	_grab_zone.monitoring = true

	var timer := get_tree().create_timer(0.8)
	timer.timeout.connect(func() -> void:
		_grab_zone.monitoring = false
	)


## Create a temporary damage Area3D at a world position.
func _create_attack_area(pos: Vector3, size: Vector3, damage: int) -> Area3D:
	var area := Area3D.new()
	area.global_position = pos
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	area.add_child(col)

	area.body_entered.connect(func(body: Node3D) -> void:
		if body.is_in_group("player"):
			_deal_damage_to_player(body, damage)
	)

	get_tree().root.add_child(area)

	# Auto-destroy after 1 second.
	var timer := get_tree().create_timer(1.0)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(area):
			area.queue_free()
	)

	return area


func _cleanup_active_attacks() -> void:
	for zone: Area3D in _active_attack_zones:
		if is_instance_valid(zone):
			zone.queue_free()
	_active_attack_zones.clear()


# ---------------------------------------------------------------------------
# Artillery (Phase 2)
# ---------------------------------------------------------------------------

func _call_artillery(target_pos: Vector3) -> void:
	var danger_zone := Area3D.new()
	danger_zone.global_position = target_pos
	danger_zone.collision_layer = LAYER_KILL_ZONE
	danger_zone.collision_mask = 1

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = ARTILLERY_RADIUS
	col.shape = sphere
	danger_zone.add_child(col)

	# Red flare telegraph.
	var flare := _create_flare_particles()
	danger_zone.add_child(flare)

	get_tree().root.add_child(danger_zone)
	danger_zone.global_position = target_pos

	var timer := get_tree().create_timer(ARTILLERY_DELAY)
	timer.timeout.connect(_artillery_impact.bind(danger_zone))


func _artillery_impact(danger_zone: Area3D) -> void:
	if not is_instance_valid(danger_zone):
		return

	var bodies: Array[Node3D] = danger_zone.get_overlapping_bodies()
	for body: Node3D in bodies:
		if body.is_in_group("player"):
			var health_sys: Node = body.get_node_or_null("HealthSystem")
			if health_sys and health_sys.has_method("take_damage_from"):
				# HealthSystem.DamageSource.ARTILLERY == 3
				health_sys.take_damage_from(3)

	danger_zone.queue_free()
	_trigger_camera_shake(0.6)


func _create_flare_particles() -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.emitting = true
	particles.amount = 20
	particles.lifetime = ARTILLERY_DELAY
	particles.one_shot = true
	particles.explosiveness = 0.1

	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0.0, 1.0, 0.0)
	mat.spread = 15.0
	mat.initial_velocity_min = 2.0
	mat.initial_velocity_max = 4.0
	mat.gravity = Vector3(0.0, -1.0, 0.0)
	mat.color = Color(1.0, 0.2, 0.1, 1.0)
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 1.0
	particles.process_material = mat

	var mesh := SphereMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.2
	particles.draw_pass_1 = mesh

	return particles


# ---------------------------------------------------------------------------
# Damage handling — signal callbacks
# ---------------------------------------------------------------------------

## Called when a weapon hitbox enters a tendon area.
func _on_tendon_area_entered(area: Area3D, tendon_name: String) -> void:
	if not area.is_in_group("weapon_hitbox"):
		return
	if current_phase == Phase.PHASE_3 or current_phase == Phase.DEFEATED:
		return

	_tendon_strikes += 1

	# Visual feedback — dim the struck tendon.
	var tendon: Area3D = _left_tendon if tendon_name == "LeftTendon" else _right_tendon
	_dim_tendon_visual(tendon)

	# Check if phase should end.
	if _tendon_strikes >= TENDONS_PER_PHASE:
		_on_phase_tendons_severed()
	else:
		# Brief stagger.
		attack_state = AttackState.STAGGERED
		_stagger_timer = 0.0
		boss_staggered.emit()


func _on_nape_hitbox_area_entered(area: Area3D) -> void:
	if current_phase != Phase.PHASE_3:
		return
	if not area.is_in_group("weapon_hitbox") and not area.is_in_group("titan_punch"):
		return

	_nape_strikes += 1
	boss_health -= NAPE_DAMAGE_PER_PUNCH

	# Brief stagger.
	attack_state = AttackState.STAGGERED
	_stagger_timer = 0.0
	boss_staggered.emit()

	_trigger_camera_shake(0.6)

	if _nape_strikes >= NAPE_STRIKES_TO_WIN or boss_health <= 0:
		_on_boss_killed()


func _on_phase_tendons_severed() -> void:
	# Phase transition.
	attack_state = AttackState.TRANSITIONING

	# Stagger animation.
	var tween := create_tween()
	tween.tween_property(_rotation_pivot, "rotation_degrees:x", 10.0, 0.5)
	tween.tween_property(_rotation_pivot, "rotation_degrees:x", 0.0, 0.5)

	if current_phase == Phase.PHASE_1:
		tween.tween_callback(_enter_phase_2)
	elif current_phase == Phase.PHASE_2:
		tween.tween_callback(_enter_phase_3)


## Called when sweep zone hits player.
func _on_sweep_zone_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		var damage: int = SWIPE_DAMAGE if current_phase == Phase.PHASE_2 else 1
		_deal_damage_to_player(body, damage)

		# Knockback — push the player outward from the boss center.
		if body is CharacterBody3D:
			var knockback_dir: Vector3 = (body.global_position - global_position).normalized()
			knockback_dir.y = 0.3
			(body as CharacterBody3D).velocity += knockback_dir * 20.0


## Called when grab zone catches player.
func _on_grab_zone_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		_deal_damage_to_player(body, GRAB_DAMAGE)
		# Hold effect would be implemented in the player script.
		# For now, just apply damage.


# ---------------------------------------------------------------------------
# Steam column damage (Phase 1 steam wall overlap tracking)
# ---------------------------------------------------------------------------

## Per-column steam tracking — reuses the zone_5 steam overlap pattern.
var _column_steam_overlaps: Dictionary = {}
var _column_steam_timer: float = 0.0

func _on_steam_column_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		if not _column_steam_overlaps.has(body):
			_column_steam_overlaps[body] = 0
		_column_steam_overlaps[body] += 1


func _on_steam_column_body_exited(body: Node3D) -> void:
	if body.is_in_group("player") and _column_steam_overlaps.has(body):
		_column_steam_overlaps[body] -= 1
		if _column_steam_overlaps[body] <= 0:
			_column_steam_overlaps.erase(body)


# Called from _process to tick steam column damage.
func _tick_column_steam_damage(delta: float) -> void:
	if _column_steam_overlaps.is_empty():
		return
	_column_steam_timer += delta
	if _column_steam_timer >= 1.0:
		_column_steam_timer -= 1.0
		for player_node: Node3D in _column_steam_overlaps:
			if is_instance_valid(player_node) and _column_steam_overlaps[player_node] > 0:
				var health_sys: Node = player_node.get_node_or_null("HealthSystem")
				if health_sys and health_sys.has_method("take_damage_from"):
					health_sys.take_damage_from(2)  # DamageSource.STEAM


# ---------------------------------------------------------------------------
# Damage dealing
# ---------------------------------------------------------------------------

func _deal_damage_to_player(player: Node3D, amount: int) -> void:
	var health_sys: Node = player.get_node_or_null("HealthSystem")
	if health_sys and health_sys.has_method("take_damage"):
		# HealthSystem.DamageSource.GENERIC == 6
		health_sys.take_damage(amount, 6)


# ---------------------------------------------------------------------------
# Boss death
# ---------------------------------------------------------------------------

func _on_boss_killed() -> void:
	is_alive = false
	current_phase = Phase.DEFEATED
	attack_state = AttackState.IDLE

	# Disable all zones.
	_set_steam_columns_active(false)
	_left_tendon.monitorable = false
	_right_tendon.monitorable = false
	_nape_hitbox.monitorable = false
	_grab_zone.monitoring = false
	_left_sweep_zone.monitoring = false
	_right_sweep_zone.monitoring = false
	_cleanup_active_attacks()

	# Death animation: fall backward into the crater.
	var tween := create_tween()
	tween.tween_property(_rotation_pivot, "rotation_degrees:x", -45.0, 3.0).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(_rotation_pivot, "position:y", -40.0, 3.0).set_ease(Tween.EASE_IN)
	tween.tween_interval(1.0)
	tween.tween_callback(func() -> void:
		boss_defeated.emit()
	)

	_trigger_camera_shake(1.0)


# ---------------------------------------------------------------------------
# Tendon visuals
# ---------------------------------------------------------------------------

func _dim_tendon_visual(tendon: Area3D) -> void:
	# Find the mesh child and darken it.
	for child in tendon.get_children():
		if child is MeshInstance3D:
			var mat: StandardMaterial3D = child.get_surface_override_material(0) as StandardMaterial3D
			if mat:
				var tween := create_tween()
				tween.tween_property(mat, "albedo_color", FLESH_DARK_COLOR, 0.3)
				tween.parallel().tween_property(mat, "emission_energy_multiplier", 0.1, 0.3)


func _reset_tendon_visual(tendon: Area3D) -> void:
	for child in tendon.get_children():
		if child is MeshInstance3D:
			var mat: StandardMaterial3D = child.get_surface_override_material(0) as StandardMaterial3D
			if mat:
				mat.albedo_color = TENDON_COLOR
				mat.emission_energy_multiplier = 0.8


# ---------------------------------------------------------------------------
# Camera shake
# ---------------------------------------------------------------------------

func _trigger_camera_shake(intensity: float) -> void:
	if not player_target or not is_instance_valid(player_target):
		return

	# Look for a camera on the player.
	var camera: Camera3D = null
	if player_target.has_node("Camera3D"):
		camera = player_target.get_node("Camera3D") as Camera3D
	elif player_target.has_node("CameraPivot/Camera3D"):
		camera = player_target.get_node("CameraPivot/Camera3D") as Camera3D

	if not camera:
		# Try to find any camera.
		camera = get_viewport().get_camera_3d()

	if camera:
		var original_pos: Vector3 = camera.position
		var tween := create_tween()
		var shake_count: int = int(intensity * 8.0)
		for i in range(shake_count):
			var offset := Vector3(
				randf_range(-intensity * 0.1, intensity * 0.1),
				randf_range(-intensity * 0.1, intensity * 0.1),
				0.0
			)
			var decay: float = 1.0 - (float(i) / float(shake_count))
			tween.tween_property(camera, "position", original_pos + offset * decay, 0.05)
		tween.tween_property(camera, "position", original_pos, 0.05)
