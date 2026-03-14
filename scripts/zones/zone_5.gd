extends Node3D
## Zone 5 — Crater Rim (3200–3776 m altitude).
##
## The final zone: a short steam-vent gauntlet leading to a circular crater rim
## arena where the Colossal Titan boss fight takes place. No regular enemies.
## The zone builds the approach terrain, the circular arena, kill zones, anchor
## points, and spawns the boss. Victory is handled via signals from the boss.
##
## All terrain is built from primitive shapes (StaticBody3D + MeshInstance3D).
## Grip points are on physics layer 5, anchor points on layer 6, terrain on layer 2.

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

## Physics layer bits.
const LAYER_TERRAIN: int = 2       # Layer 2
const LAYER_GRIP: int = 16         # Layer 5 (bit 4)
const LAYER_ANCHOR: int = 32       # Layer 6 (bit 5)
const LAYER_KILL_ZONE: int = 64    # Layer 7 (bit 6)

## Preloaded scenes.
const ANCHOR_SCENE: String = "res://scenes/player/odm_anchor.tscn"
const COLOSSAL_SCENE: String = "res://scenes/enemies/titans/colossal_titan.tscn"
const TITLE_SCENE: String = "res://scenes/title_screen/title_screen.tscn"

## Zone dimensions.
const ZONE_BASE: float = 3200.0     # Lower altitude boundary
const ZONE_TOP: float = 3776.0      # Summit
const ZONE_HEIGHT: float = 576.0    # Total vertical span
const APPROACH_TOP: float = 3400.0  # Where the rim arena starts

## Arena geometry.
const ARENA_CENTER_Y: float = 3400.0
const ARENA_OUTER_RADIUS: float = 25.0   # 50m diameter
const ARENA_INNER_RADIUS: float = 20.0   # 5m wide ring
const ARENA_RING_SEGMENTS: int = 24       # Segments forming the ring

## Colors — dark volcanic rock with reddish/orange glow.
const ROCK_COLOR := Color(0.18, 0.16, 0.15, 1.0)          # Dark volcanic
const ROCK_DARK_COLOR := Color(0.12, 0.10, 0.10, 1.0)     # Near-black basalt
const LEDGE_COLOR := Color(0.20, 0.18, 0.17, 1.0)
const GLOW_COLOR := Color(0.95, 0.35, 0.08, 1.0)          # Orange lava glow
const STEAM_COLOR := Color(0.85, 0.85, 0.85, 0.5)

## Approach wall dimensions.
const WALL_WIDTH: float = 20.0
const WALL_DEPTH: float = 2.5

# ---------------------------------------------------------------------------
# Preloaded resources
# ---------------------------------------------------------------------------

var _anchor_packed: PackedScene
var _colossal_packed: PackedScene

# ---------------------------------------------------------------------------
# Container nodes
# ---------------------------------------------------------------------------

var _terrain_container: Node3D
var _grip_container: Node3D
var _anchor_container: Node3D
var _steam_container: Node3D
var _boss_container: Node3D
var _supply_container: Node3D
var _decoration_container: Node3D

# ---------------------------------------------------------------------------
# Boss reference
# ---------------------------------------------------------------------------

var _colossal_titan: Node3D = null

# ---------------------------------------------------------------------------
# Victory screen UI
# ---------------------------------------------------------------------------

var _victory_layer: CanvasLayer = null
var _victory_active: bool = false

# ---------------------------------------------------------------------------
# Steam vent damage tracking
# ---------------------------------------------------------------------------

## Maps player node -> number of steam vents they are currently inside.
var _steam_overlap_count: Dictionary = {}
## Accumulated steam damage timer.
var _steam_damage_timer: float = 0.0
const STEAM_DAMAGE_INTERVAL: float = 1.0

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	# Load packed scenes.
	_anchor_packed = load(ANCHOR_SCENE) as PackedScene
	if ResourceLoader.exists(COLOSSAL_SCENE):
		_colossal_packed = load(COLOSSAL_SCENE) as PackedScene

	# Create container nodes for organization.
	_terrain_container = Node3D.new()
	_terrain_container.name = "Terrain"
	add_child(_terrain_container)

	_grip_container = Node3D.new()
	_grip_container.name = "GripPoints"
	add_child(_grip_container)

	_anchor_container = Node3D.new()
	_anchor_container.name = "AnchorPoints"
	add_child(_anchor_container)

	_steam_container = Node3D.new()
	_steam_container.name = "SteamVents"
	add_child(_steam_container)

	_boss_container = Node3D.new()
	_boss_container.name = "Boss"
	add_child(_boss_container)

	_supply_container = Node3D.new()
	_supply_container.name = "SupplyCaches"
	add_child(_supply_container)

	_decoration_container = Node3D.new()
	_decoration_container.name = "Decorations"
	add_child(_decoration_container)

	# Build everything.
	_build_transition_platform()
	_build_approach_section()
	_build_steam_vents()
	_build_crater_rim_arena()
	_build_kill_zones()
	_build_approach_grip_points()
	_build_approach_anchors()
	_build_arena_anchors()
	_build_arena_cover()
	_build_supply_cache()
	_build_decorations()
	_spawn_boss()


func _process(delta: float) -> void:
	if _victory_active:
		return

	# Tick steam damage for players inside steam vents.
	if not _steam_overlap_count.is_empty():
		_steam_damage_timer += delta
		if _steam_damage_timer >= STEAM_DAMAGE_INTERVAL:
			_steam_damage_timer -= STEAM_DAMAGE_INTERVAL
			for player_node: Node3D in _steam_overlap_count:
				if is_instance_valid(player_node) and _steam_overlap_count[player_node] > 0:
					_apply_steam_damage(player_node)


# ---------------------------------------------------------------------------
# Transition Platform (y=3200)
# ---------------------------------------------------------------------------

func _build_transition_platform() -> void:
	var platform := _create_terrain_box(
		Vector3(16.0, 1.5, 10.0),
		Vector3(0.0, ZONE_BASE - 0.75, 0.0),
		ROCK_COLOR
	)
	platform.name = "TransitionPlatform"
	_terrain_container.add_child(platform)

	# A ramp leading up into the approach.
	var ramp := _create_terrain_box(
		Vector3(6.0, 0.5, 5.0),
		Vector3(0.0, ZONE_BASE + 2.0, -4.0),
		ROCK_DARK_COLOR
	)
	ramp.name = "Ramp"
	ramp.rotation_degrees.x = -25.0
	_terrain_container.add_child(ramp)


# ---------------------------------------------------------------------------
# Approach Section (3200 -> 3400, 200m climb through steam vents)
# ---------------------------------------------------------------------------

func _build_approach_section() -> void:
	# Main wall for the approach climb.
	var wall_sections: Array[Dictionary] = [
		# Section 0: Initial climb wall.
		{"base_y": ZONE_BASE + 10.0, "height": 100.0, "x_offset": 0.0, "z_offset": -8.0, "rot_y": 0.0, "width": WALL_WIDTH},
		# Section 1: Second wall, slightly offset.
		{"base_y": ZONE_BASE + 110.0, "height": 90.0, "x_offset": 5.0, "z_offset": -14.0, "rot_y": 8.0, "width": 18.0},
	]

	for i in range(wall_sections.size()):
		var section: Dictionary = wall_sections[i]
		var wall := _create_wall_section(section, i)
		wall.name = "ApproachWall_%d" % i
		_terrain_container.add_child(wall)

	# Ledge before the arena rim.
	var pre_rim_ledge := _create_terrain_box(
		Vector3(10.0, 1.5, 6.0),
		Vector3(2.0, APPROACH_TOP - 5.0, -18.0),
		LEDGE_COLOR
	)
	pre_rim_ledge.name = "PreRimLedge"
	_terrain_container.add_child(pre_rim_ledge)


func _create_wall_section(section: Dictionary, _index: int) -> Node3D:
	var wall_root := Node3D.new()

	var height: float = section["height"]
	var width: float = section["width"]
	var base_y: float = section["base_y"]
	var x_off: float = section["x_offset"]
	var z_off: float = section["z_offset"]
	var rot_y: float = section["rot_y"]

	# Main wall body.
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_TERRAIN
	body.collision_mask = 0
	body.position = Vector3(x_off, base_y + height * 0.5, z_off)
	body.rotation_degrees.y = rot_y

	# Mesh.
	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(width, height, WALL_DEPTH)
	mesh_inst.mesh = box_mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = ROCK_COLOR
	mat.roughness = 0.95
	mesh_inst.set_surface_override_material(0, mat)
	body.add_child(mesh_inst)

	# Collision.
	var col := CollisionShape3D.new()
	var col_shape := BoxShape3D.new()
	col_shape.size = Vector3(width, height, WALL_DEPTH)
	col.shape = col_shape
	body.add_child(col)

	wall_root.add_child(body)

	# Rock features.
	var num_features: int = randi_range(2, 4)
	for f in range(num_features):
		var feature_y: float = base_y + randf_range(10.0, height - 10.0)
		var feature_x: float = x_off + randf_range(-width * 0.4, width * 0.4)
		var feature_z: float = z_off + WALL_DEPTH * 0.5 + randf_range(0.3, 1.0)

		var feature := _create_terrain_box(
			Vector3(randf_range(1.0, 3.0), randf_range(0.8, 2.5), randf_range(0.4, 1.2)),
			Vector3(feature_x, feature_y, feature_z),
			ROCK_DARK_COLOR
		)
		feature.name = "RockFeature_%d" % f
		feature.rotation_degrees.y = rot_y + randf_range(-15.0, 15.0)
		wall_root.add_child(feature)

	return wall_root


# ---------------------------------------------------------------------------
# Steam Vents (approach section — 5 vents creating a dodge path)
# ---------------------------------------------------------------------------

func _build_steam_vents() -> void:
	## Steam vent placements in the approach area.
	var vent_data: Array[Dictionary] = [
		{"pos": Vector3(-3.0, ZONE_BASE + 30.0, -5.0), "radius": 1.5, "height": 8.0},
		{"pos": Vector3(4.0, ZONE_BASE + 60.0, -7.0), "radius": 1.8, "height": 10.0},
		{"pos": Vector3(-2.0, ZONE_BASE + 90.0, -10.0), "radius": 1.5, "height": 9.0},
		{"pos": Vector3(6.0, ZONE_BASE + 130.0, -12.0), "radius": 2.0, "height": 12.0},
		{"pos": Vector3(0.0, ZONE_BASE + 170.0, -16.0), "radius": 1.8, "height": 10.0},
	]

	for i in range(vent_data.size()):
		var vent: Dictionary = vent_data[i]
		var vent_node := _create_steam_vent(vent["pos"], vent["radius"], vent["height"])
		vent_node.name = "SteamVent_%d" % i
		_steam_container.add_child(vent_node)


func _create_steam_vent(pos: Vector3, radius: float, height: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos

	# Area3D damage zone — cylindrical approximation using a box.
	var damage_area := Area3D.new()
	damage_area.collision_layer = 0
	damage_area.collision_mask = 1  # Detect player (layer 1).
	damage_area.monitoring = true
	damage_area.position.y = height * 0.5

	var col := CollisionShape3D.new()
	var col_shape := CylinderShape3D.new()
	col_shape.radius = radius
	col_shape.height = height
	col.shape = col_shape
	damage_area.add_child(col)

	damage_area.body_entered.connect(_on_steam_vent_body_entered)
	damage_area.body_exited.connect(_on_steam_vent_body_exited)

	root.add_child(damage_area)

	# Visual: GPUParticles3D shooting white/grey particles upward.
	var particles := GPUParticles3D.new()
	particles.emitting = true
	particles.amount = 40
	particles.lifetime = 2.0
	particles.explosiveness = 0.05
	particles.position.y = 0.0

	var p_mat := ParticleProcessMaterial.new()
	p_mat.direction = Vector3(0.0, 1.0, 0.0)
	p_mat.spread = 10.0
	p_mat.initial_velocity_min = 3.0
	p_mat.initial_velocity_max = 6.0
	p_mat.gravity = Vector3(0.0, 0.5, 0.0)
	p_mat.color = STEAM_COLOR
	p_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p_mat.emission_sphere_radius = radius * 0.5
	p_mat.scale_min = 1.0
	p_mat.scale_max = 3.0
	particles.process_material = p_mat

	var p_mesh := SphereMesh.new()
	p_mesh.radius = 0.3
	p_mesh.height = 0.6
	particles.draw_pass_1 = p_mesh

	root.add_child(particles)

	# Vent opening on the ground — small dark rock ring.
	var vent_base := _create_decoration_mesh(
		Vector3(radius * 2.5, 0.4, radius * 2.5),
		Vector3.ZERO,
		ROCK_DARK_COLOR
	)
	vent_base.name = "VentBase"
	root.add_child(vent_base)

	return root


func _on_steam_vent_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		if not _steam_overlap_count.has(body):
			_steam_overlap_count[body] = 0
		_steam_overlap_count[body] += 1


func _on_steam_vent_body_exited(body: Node3D) -> void:
	if body.is_in_group("player") and _steam_overlap_count.has(body):
		_steam_overlap_count[body] -= 1
		if _steam_overlap_count[body] <= 0:
			_steam_overlap_count.erase(body)


func _apply_steam_damage(player: Node3D) -> void:
	# Apply steam damage through the HealthSystem.
	var health_sys: Node = player.get_node_or_null("HealthSystem")
	if health_sys and health_sys.has_method("take_damage_from"):
		# HealthSystem.DamageSource.STEAM == 2
		health_sys.take_damage_from(2)


# ---------------------------------------------------------------------------
# Crater Rim Arena (circular ring at y=3400)
# ---------------------------------------------------------------------------

func _build_crater_rim_arena() -> void:
	# Build the ring as segments of terrain boxes arranged in a circle.
	var segment_angle: float = TAU / float(ARENA_RING_SEGMENTS)

	for i in range(ARENA_RING_SEGMENTS):
		var angle: float = float(i) * segment_angle
		var mid_radius: float = (ARENA_OUTER_RADIUS + ARENA_INNER_RADIUS) * 0.5
		var ring_width: float = ARENA_OUTER_RADIUS - ARENA_INNER_RADIUS  # 5m

		# Position of this segment's center.
		var seg_x: float = cos(angle) * mid_radius
		var seg_z: float = sin(angle) * mid_radius

		# Segment length (arc approximation).
		var seg_length: float = segment_angle * mid_radius * 1.1  # Slight overlap

		var segment := _create_terrain_box(
			Vector3(seg_length, 2.0, ring_width),
			Vector3(seg_x, ARENA_CENTER_Y - 1.0, seg_z),
			ROCK_COLOR
		)
		segment.rotation_degrees.y = -rad_to_deg(angle) + 90.0
		segment.name = "RimSegment_%d" % i
		_terrain_container.add_child(segment)

	# Ramp connecting the approach ledge to the rim.
	var ramp := _create_terrain_box(
		Vector3(6.0, 1.0, 10.0),
		Vector3(0.0, ARENA_CENTER_Y - 1.5, -ARENA_OUTER_RADIUS + 2.0),
		LEDGE_COLOR
	)
	ramp.name = "ArenaRamp"
	ramp.rotation_degrees.x = -8.0
	_terrain_container.add_child(ramp)

	# Orange glow light from below (the crater).
	var glow_light := OmniLight3D.new()
	glow_light.name = "CraterGlow"
	glow_light.position = Vector3(0.0, ARENA_CENTER_Y - 10.0, 0.0)
	glow_light.light_color = GLOW_COLOR
	glow_light.light_energy = 3.0
	glow_light.omni_range = 60.0
	glow_light.omni_attenuation = 1.5
	_decoration_container.add_child(glow_light)

	# Secondary glow lights around the rim for ambient reddish light.
	for i in range(6):
		var angle: float = float(i) * TAU / 6.0
		var glow := OmniLight3D.new()
		glow.name = "RimGlow_%d" % i
		glow.position = Vector3(
			cos(angle) * ARENA_INNER_RADIUS * 0.8,
			ARENA_CENTER_Y - 3.0,
			sin(angle) * ARENA_INNER_RADIUS * 0.8
		)
		glow.light_color = Color(0.9, 0.25, 0.05, 1.0)
		glow.light_energy = 1.5
		glow.omni_range = 20.0
		_decoration_container.add_child(glow)


# ---------------------------------------------------------------------------
# Kill Zones (crater center + outer edge)
# ---------------------------------------------------------------------------

func _build_kill_zones() -> void:
	# Inner kill zone — the volcanic crater (falling in = death).
	var inner_kill := Area3D.new()
	inner_kill.name = "CraterKillZone"
	inner_kill.collision_layer = LAYER_KILL_ZONE
	inner_kill.collision_mask = 1  # Detect player.
	inner_kill.monitoring = true
	inner_kill.position = Vector3(0.0, ARENA_CENTER_Y - 15.0, 0.0)

	var inner_col := CollisionShape3D.new()
	var inner_shape := CylinderShape3D.new()
	inner_shape.radius = ARENA_INNER_RADIUS
	inner_shape.height = 30.0
	inner_col.shape = inner_shape
	inner_kill.add_child(inner_col)

	inner_kill.body_entered.connect(_on_kill_zone_body_entered)
	_terrain_container.add_child(inner_kill)

	# Outer kill zone — falling off the mountain. Ring of kill zones around the arena.
	var outer_kill := Area3D.new()
	outer_kill.name = "OuterKillZone"
	outer_kill.collision_layer = LAYER_KILL_ZONE
	outer_kill.collision_mask = 1
	outer_kill.monitoring = true
	outer_kill.position = Vector3(0.0, ARENA_CENTER_Y - 20.0, 0.0)

	var outer_col := CollisionShape3D.new()
	var outer_shape := CylinderShape3D.new()
	outer_shape.radius = ARENA_OUTER_RADIUS + 30.0  # Large zone past the edge
	outer_shape.height = 60.0
	outer_col.shape = outer_shape
	outer_kill.add_child(outer_col)

	# Exclude the arena area — we create an inverted kill zone by checking
	# if the player is outside the ring rather than inside it.
	outer_kill.body_entered.connect(_on_outer_kill_zone_body_entered)
	_terrain_container.add_child(outer_kill)


func _on_kill_zone_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		# Instant kill — lethal fall.
		var health_sys: Node = body.get_node_or_null("HealthSystem")
		if health_sys and health_sys.has_method("take_damage_from"):
			# HealthSystem.DamageSource.FALL_LETHAL == 5
			health_sys.take_damage_from(5)


func _on_outer_kill_zone_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		# Check if they are actually outside the arena ring.
		var arena_center := Vector3(0.0, ARENA_CENTER_Y, 0.0)
		var horizontal_dist: float = Vector2(
			body.global_position.x - arena_center.x,
			body.global_position.z - arena_center.z
		).length()

		# Only kill if they are outside the outer radius AND below the rim.
		if horizontal_dist > ARENA_OUTER_RADIUS + 3.0 and body.global_position.y < ARENA_CENTER_Y - 5.0:
			var health_sys: Node = body.get_node_or_null("HealthSystem")
			if health_sys and health_sys.has_method("take_damage_from"):
				health_sys.take_damage_from(5)


# ---------------------------------------------------------------------------
# Approach Grip Points (~40)
# ---------------------------------------------------------------------------

func _build_approach_grip_points() -> void:
	# Grip points on the approach walls.
	var grip_data: Array[Dictionary] = [
		{"base_y": ZONE_BASE + 10.0, "height": 100.0, "x_offset": 0.0, "z_offset": -8.0, "rot_y": 0.0, "width": WALL_WIDTH, "count": 22},
		{"base_y": ZONE_BASE + 110.0, "height": 90.0, "x_offset": 5.0, "z_offset": -14.0, "rot_y": 8.0, "width": 18.0, "count": 18},
	]

	for section in grip_data:
		var rot_rad: float = deg_to_rad(section["rot_y"])
		var count: int = section["count"]

		for g in range(count):
			var local_x: float = randf_range(-section["width"] * 0.45, section["width"] * 0.45)
			var local_y: float = randf_range(3.0, section["height"] - 3.0)
			var local_z: float = WALL_DEPTH * 0.5 + 0.15

			var world_x: float = section["x_offset"] + local_x * cos(rot_rad) - local_z * sin(rot_rad)
			var world_z: float = section["z_offset"] + local_x * sin(rot_rad) + local_z * cos(rot_rad)
			var world_y: float = section["base_y"] + local_y

			_create_grip_point(Vector3(world_x, world_y, world_z))


func _create_grip_point(pos: Vector3) -> void:
	var grip := StaticBody3D.new()
	grip.collision_layer = LAYER_GRIP
	grip.collision_mask = 0
	grip.position = pos

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 0.3, 0.3)
	col.shape = box
	grip.add_child(col)

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.25, 0.15, 0.2)
	mesh.mesh = box_mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = ROCK_DARK_COLOR
	mat.roughness = 1.0
	mesh.set_surface_override_material(0, mat)
	grip.add_child(mesh)

	grip.set_meta("surface_type", "rock")
	_grip_container.add_child(grip)


# ---------------------------------------------------------------------------
# Approach Anchors (~30)
# ---------------------------------------------------------------------------

func _build_approach_anchors() -> void:
	if not _anchor_packed:
		push_warning("Zone5: Could not load anchor scene")
		return

	var approach_sections: Array[Dictionary] = [
		{"base_y": ZONE_BASE + 10.0, "height": 100.0, "x_offset": 0.0, "z_offset": -8.0, "width": WALL_WIDTH, "rot_y": 0.0},
		{"base_y": ZONE_BASE + 110.0, "height": 90.0, "x_offset": 5.0, "z_offset": -14.0, "width": 18.0, "rot_y": 8.0},
	]

	for section in approach_sections:
		var height: float = section["height"]
		var base_y: float = section["base_y"]
		var x_off: float = section["x_offset"]
		var z_off: float = section["z_offset"]
		var width: float = section["width"]
		var rot_y: float = section["rot_y"]
		var rot_rad: float = deg_to_rad(rot_y)

		var num_anchors: int = int(height / 7.0)
		for a in range(num_anchors):
			var local_x: float = randf_range(-width * 0.4, width * 0.4)
			var local_y: float = base_y + (float(a) / float(num_anchors)) * height + randf_range(-2.0, 2.0)
			var local_z: float = WALL_DEPTH * 0.5 + randf_range(0.5, 2.5)

			var world_x: float = x_off + local_x * cos(rot_rad) - local_z * sin(rot_rad)
			var world_z: float = z_off + local_x * sin(rot_rad) + local_z * cos(rot_rad)

			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(world_x, local_y, world_z)
			_anchor_container.add_child(anchor)


# ---------------------------------------------------------------------------
# Arena Anchors (20 around the ring for ODM during boss fight)
# ---------------------------------------------------------------------------

func _build_arena_anchors() -> void:
	if not _anchor_packed:
		return

	for i in range(20):
		var angle: float = float(i) * TAU / 20.0
		var radius: float = ARENA_OUTER_RADIUS - 1.0
		var height_offset: float = randf_range(5.0, 20.0)

		var anchor: Node3D = _anchor_packed.instantiate()
		anchor.position = Vector3(
			cos(angle) * radius,
			ARENA_CENTER_Y + height_offset,
			sin(angle) * radius
		)
		_anchor_container.add_child(anchor)


# ---------------------------------------------------------------------------
# Arena Cover (rock formations on the rim)
# ---------------------------------------------------------------------------

func _build_arena_cover() -> void:
	# 6 rock formations spaced around the ring for partial cover.
	for i in range(6):
		var angle: float = float(i) * TAU / 6.0 + TAU / 12.0  # Offset from anchors
		var mid_radius: float = (ARENA_OUTER_RADIUS + ARENA_INNER_RADIUS) * 0.5

		var rock_x: float = cos(angle) * mid_radius
		var rock_z: float = sin(angle) * mid_radius

		# Main rock.
		var rock := _create_terrain_box(
			Vector3(randf_range(2.0, 3.5), randf_range(2.5, 4.0), randf_range(1.5, 2.5)),
			Vector3(rock_x, ARENA_CENTER_Y + randf_range(0.5, 1.5), rock_z),
			ROCK_DARK_COLOR
		)
		rock.name = "CoverRock_%d" % i
		rock.rotation_degrees.y = rad_to_deg(angle) + randf_range(-20.0, 20.0)
		_terrain_container.add_child(rock)

		# Smaller companion rock.
		var offset_angle: float = angle + randf_range(-0.2, 0.2)
		var offset_radius: float = mid_radius + randf_range(-1.5, 1.5)
		var companion := _create_terrain_box(
			Vector3(randf_range(1.0, 2.0), randf_range(1.5, 2.5), randf_range(1.0, 1.5)),
			Vector3(cos(offset_angle) * offset_radius, ARENA_CENTER_Y + randf_range(0.3, 1.0), sin(offset_angle) * offset_radius),
			ROCK_COLOR
		)
		companion.name = "CoverRockSmall_%d" % i
		_terrain_container.add_child(companion)


# ---------------------------------------------------------------------------
# Supply Cache (1 full cache before the rim)
# ---------------------------------------------------------------------------

func _build_supply_cache() -> void:
	# Full resupply cache: blade + gas + bandage — final resupply before the boss.
	var cache := SupplyCache.new()
	cache.name = "FinalSupplyCache"
	cache.restore_blades = true
	cache.restore_gas = true
	cache.restore_health = true
	cache.position = Vector3(1.0, APPROACH_TOP - 5.0, -ARENA_OUTER_RADIUS + 5.0)
	_supply_container.add_child(cache)


# ---------------------------------------------------------------------------
# Decorations
# ---------------------------------------------------------------------------

func _build_decorations() -> void:
	# Scattered volcanic rock debris on the approach.
	var debris_areas: Array[Dictionary] = [
		{"center": Vector3(0.0, ZONE_BASE, 0.0), "count": 6, "spread": 5.0},
		{"center": Vector3(2.0, ZONE_BASE + 100.0, -8.0), "count": 5, "spread": 4.0},
		{"center": Vector3(3.0, APPROACH_TOP - 5.0, -16.0), "count": 5, "spread": 3.0},
	]

	for area in debris_areas:
		var center: Vector3 = area["center"]
		var count: int = area["count"]
		var spread: float = area["spread"]

		for s in range(count):
			var debris_pos := Vector3(
				center.x + randf_range(-spread, spread),
				center.y + randf_range(-0.2, 0.5),
				center.z + randf_range(-spread * 0.5, spread * 0.5)
			)
			var debris_size := Vector3(
				randf_range(0.15, 0.6),
				randf_range(0.1, 0.35),
				randf_range(0.15, 0.5)
			)
			var debris := _create_decoration_mesh(debris_size, debris_pos, ROCK_DARK_COLOR)
			debris.name = "Debris_%d" % s
			debris.rotation_degrees = Vector3(
				randf_range(-15.0, 15.0),
				randf_range(0.0, 360.0),
				randf_range(-15.0, 15.0)
			)
			_decoration_container.add_child(debris)

	# Small lava/glow cracks on the crater rim — narrow orange-emitting boxes in the floor.
	for i in range(8):
		var angle: float = float(i) * TAU / 8.0 + randf_range(-0.2, 0.2)
		var crack_radius: float = ARENA_INNER_RADIUS + 1.0
		var crack := _create_decoration_mesh(
			Vector3(randf_range(2.0, 4.0), 0.1, randf_range(0.1, 0.3)),
			Vector3(cos(angle) * crack_radius, ARENA_CENTER_Y - 0.9, sin(angle) * crack_radius),
			GLOW_COLOR
		)
		crack.name = "LavaCrack_%d" % i
		crack.rotation_degrees.y = rad_to_deg(angle) + 90.0
		_decoration_container.add_child(crack)


# ---------------------------------------------------------------------------
# Boss Spawn
# ---------------------------------------------------------------------------

func _spawn_boss() -> void:
	if _colossal_packed:
		_colossal_titan = _colossal_packed.instantiate()
	else:
		# Fallback: create via script.
		var colossal_script: Script = load("res://scripts/enemies/colossal_titan.gd") as Script
		if colossal_script:
			_colossal_titan = Node3D.new()
			_colossal_titan.set_script(colossal_script)
		else:
			push_warning("Zone5: Could not load Colossal Titan")
			return

	_colossal_titan.position = Vector3(0.0, ARENA_CENTER_Y - 30.0, 0.0)
	_colossal_titan.name = "ColossalTitan"

	# Connect victory signal.
	if _colossal_titan.has_signal("boss_defeated"):
		_colossal_titan.boss_defeated.connect(_on_boss_defeated)

	_boss_container.add_child(_colossal_titan)


func _on_boss_defeated() -> void:
	_trigger_victory_sequence()


# ---------------------------------------------------------------------------
# Victory Sequence
# ---------------------------------------------------------------------------

func _trigger_victory_sequence() -> void:
	_victory_active = true

	# Fade to white instead of black.
	_victory_layer = CanvasLayer.new()
	_victory_layer.layer = 95
	_victory_layer.name = "VictoryScreen"
	add_child(_victory_layer)

	# White overlay.
	var white_rect := ColorRect.new()
	white_rect.name = "WhiteOverlay"
	white_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	white_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	white_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_victory_layer.add_child(white_rect)

	# Content container.
	var content := VBoxContainer.new()
	content.name = "ContentContainer"
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.modulate.a = 0.0
	_victory_layer.add_child(content)

	# SUMMIT REACHED label.
	var summit_label := Label.new()
	summit_label.name = "SummitLabel"
	summit_label.text = "SUMMIT REACHED"
	summit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summit_label.add_theme_font_size_override("font_size", 80)
	summit_label.add_theme_color_override("font_color", Color(0.15, 0.12, 0.10, 1.0))
	content.add_child(summit_label)

	# Spacer.
	var spacer1 := Control.new()
	spacer1.custom_minimum_size = Vector2(0, 16)
	content.add_child(spacer1)

	# Altitude subtitle.
	var altitude_label := Label.new()
	altitude_label.name = "AltitudeLabel"
	altitude_label.text = "3,776m \u2014 Mt. Fuji"
	altitude_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	altitude_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	altitude_label.add_theme_font_size_override("font_size", 28)
	altitude_label.add_theme_color_override("font_color", Color(0.3, 0.27, 0.24, 0.8))
	content.add_child(altitude_label)

	# Spacer.
	var spacer2 := Control.new()
	spacer2.custom_minimum_size = Vector2(0, 40)
	content.add_child(spacer2)

	# "YOU SURVIVED THE ASCENT" — hidden initially, appears after delay.
	var survived_label := Label.new()
	survived_label.name = "SurvivedLabel"
	survived_label.text = "YOU SURVIVED THE ASCENT"
	survived_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	survived_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	survived_label.add_theme_font_size_override("font_size", 32)
	survived_label.add_theme_color_override("font_color", Color(0.2, 0.18, 0.15, 0.9))
	survived_label.modulate.a = 0.0
	content.add_child(survived_label)

	# Spacer.
	var spacer3 := Control.new()
	spacer3.custom_minimum_size = Vector2(0, 60)
	content.add_child(spacer3)

	# RETURN button — hidden initially.
	var return_button := Button.new()
	return_button.name = "ReturnButton"
	return_button.text = "RETURN"
	return_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return_button.add_theme_font_size_override("font_size", 22)
	return_button.add_theme_color_override("font_color", Color(0.15, 0.12, 0.10, 0.85))
	return_button.add_theme_color_override("font_hover_color", Color(0.15, 0.12, 0.10, 1.0))
	return_button.flat = true
	return_button.modulate.a = 0.0

	# Button styling.
	var btn_style := StyleBoxFlat.new()
	btn_style.bg_color = Color(0.9, 0.88, 0.85, 0.3)
	btn_style.border_color = Color(0.3, 0.27, 0.24, 0.6)
	btn_style.set_border_width_all(1)
	btn_style.set_corner_radius_all(2)
	btn_style.content_margin_left = 40.0
	btn_style.content_margin_right = 40.0
	btn_style.content_margin_top = 14.0
	btn_style.content_margin_bottom = 14.0
	return_button.add_theme_stylebox_override("normal", btn_style)

	var btn_hover := btn_style.duplicate() as StyleBoxFlat
	btn_hover.bg_color = Color(0.85, 0.83, 0.80, 0.5)
	btn_hover.border_color = Color(0.2, 0.18, 0.15, 0.8)
	return_button.add_theme_stylebox_override("hover", btn_hover)

	return_button.pressed.connect(_on_return_pressed)
	content.add_child(return_button)

	# Show mouse cursor.
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Animated sequence using tweens.
	var tween := create_tween()

	# Phase 1: Fade to white (2 seconds).
	tween.tween_property(white_rect, "color:a", 1.0, 2.0)

	# Phase 2: Show text content (fade in over 1 second).
	tween.tween_property(content, "modulate:a", 1.0, 1.0)

	# Phase 3: Wait 3 seconds then show "YOU SURVIVED" text.
	tween.tween_interval(3.0)
	tween.tween_property(survived_label, "modulate:a", 1.0, 1.5)

	# Phase 4: Wait 1 second then show RETURN button.
	tween.tween_interval(1.0)
	tween.tween_property(return_button, "modulate:a", 1.0, 1.0)


func _on_return_pressed() -> void:
	# Fade out and return to title screen.
	var fade := get_node_or_null("/root/ScreenFade") as ScreenFade
	if fade:
		await fade.fade_to_black(0.8)
	get_tree().change_scene_to_file(TITLE_SCENE)


# ---------------------------------------------------------------------------
# Utility: Create a terrain StaticBody3D with box mesh and collision
# ---------------------------------------------------------------------------

func _create_terrain_box(size: Vector3, pos: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_TERRAIN
	body.collision_mask = 0
	body.position = pos

	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_inst.mesh = box_mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	mesh_inst.set_surface_override_material(0, mat)
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var col_shape := BoxShape3D.new()
	col_shape.size = size
	col.shape = col_shape
	body.add_child(col)

	return body


# ---------------------------------------------------------------------------
# Utility: Create a decoration-only MeshInstance3D (no collision)
# ---------------------------------------------------------------------------

func _create_decoration_mesh(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_inst.mesh = box_mesh
	mesh_inst.position = pos

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mesh_inst.set_surface_override_material(0, mat)

	return mesh_inst
