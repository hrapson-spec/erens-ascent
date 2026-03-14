extends Node3D
## Zone 2 — Rocky Slopes (500–1200 m altitude).
##
## The second playable zone. Above the treeline — rocky, angular terrain with
## steep cliff faces, boulder fields, narrow ridgelines, and overhangs.
## Introduces Marleyan Scouts (ranged enemies) alongside Pure Titans.
##
## All terrain is built from primitive shapes (StaticBody3D + MeshInstance3D).
## Grip points are on physics layer 5, anchor points on layer 6, terrain on layer 2.

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

## Physics layer bits (1-indexed in Godot editor, but bit-shifted for code).
const LAYER_TERRAIN: int = 2       # Layer 2
const LAYER_GRIP: int = 16         # Layer 5 (bit 4)
const LAYER_ANCHOR: int = 32       # Layer 6 (bit 5)
const LAYER_KILL_ZONE: int = 64    # Layer 7 (bit 6)

## Preloaded scenes.
const ANCHOR_SCENE: String = "res://scenes/player/odm_anchor.tscn"
const TITAN_SCENE: String = "res://scenes/enemies/titans/pure_titan.tscn"
const SCOUT_SCENE: String = "res://scenes/enemies/marleyans/marleyan_scout.tscn"

## Zone dimensions.
const ZONE_BASE: float = 500.0      # Bottom of zone (connects from Zone 1)
const ZONE_TOP: float = 1200.0      # Top of zone (connects to Zone 3)
const ZONE_HEIGHT: float = 700.0    # Total vertical climb
const WALL_WIDTH: float = 30.0      # Width of each wall section (X axis)
const WALL_DEPTH: float = 2.5       # Thickness of walls (Z axis) — thicker for rocky feel

## Colors — exposed rock above treeline, bleached and angular.
const ROCK_COLOR := Color(0.50, 0.46, 0.40, 1.0)
const ROCK_DARK_COLOR := Color(0.38, 0.34, 0.30, 1.0)
const ROCK_LIGHT_COLOR := Color(0.58, 0.54, 0.48, 1.0)
const LEDGE_COLOR := Color(0.44, 0.40, 0.36, 1.0)
const BOULDER_COLOR := Color(0.46, 0.42, 0.38, 1.0)
const ARCH_COLOR := Color(0.52, 0.48, 0.42, 1.0)
const OVERHANG_COLOR := Color(0.36, 0.32, 0.28, 1.0)

# ---------------------------------------------------------------------------
# Preloaded resources
# ---------------------------------------------------------------------------

var _anchor_packed: PackedScene
var _titan_packed: PackedScene
var _scout_packed: PackedScene

# ---------------------------------------------------------------------------
# Container nodes
# ---------------------------------------------------------------------------

var _terrain_container: Node3D
var _grip_container: Node3D
var _anchor_container: Node3D
var _enemy_container: Node3D
var _supply_container: Node3D
var _decoration_container: Node3D

# ---------------------------------------------------------------------------
# Wall section data — defines the climbing course layout
# ---------------------------------------------------------------------------

## Each wall section: {base_y, height, x_offset, z_offset, rotation_y, width, type}
## type can be: "cliff", "overhang", "ridgeline"
## The climbing course zigzags with more varied geometry than Zone 1.
var _wall_sections: Array[Dictionary] = [
	# Section 0: Steep cliff face — first real challenge above treeline
	{"base_y": 510.0, "height": 130.0, "x_offset": 0.0, "z_offset": -15.0, "rot_y": 0.0, "width": WALL_WIDTH, "type": "cliff"},
	# Section 1: Angled wall shifting left with overhang near the top
	{"base_y": 650.0, "height": 120.0, "x_offset": -10.0, "z_offset": -22.0, "rot_y": -12.0, "width": 25.0, "type": "overhang"},
	# Section 2: Narrow ridgeline section — thin walkable path
	{"base_y": 780.0, "height": 100.0, "x_offset": 5.0, "z_offset": -30.0, "rot_y": 8.0, "width": 12.0, "type": "ridgeline"},
	# Section 3: Wide cliff face with boulder field at base
	{"base_y": 890.0, "height": 140.0, "x_offset": -5.0, "z_offset": -38.0, "rot_y": -5.0, "width": WALL_WIDTH, "type": "cliff"},
	# Section 4: Another overhang — nearly vertical with outward lean
	{"base_y": 1040.0, "height": 110.0, "x_offset": 8.0, "z_offset": -45.0, "rot_y": 10.0, "width": 22.0, "type": "overhang"},
	# Section 5: Final push to the rock arch — exposed cliff
	{"base_y": 1155.0, "height": 40.0, "x_offset": 0.0, "z_offset": -50.0, "rot_y": 0.0, "width": WALL_WIDTH, "type": "cliff"},
]

## Ledge definitions: {y, x_offset, z_offset, size_x, size_z}
## Rest points between wall sections.
var _ledges: Array[Dictionary] = [
	# Transition platform connecting from Zone 1
	{"y": ZONE_BASE, "x_offset": 5.0, "z_offset": -10.0, "size_x": 15.0, "size_z": 8.0},
	# Between section 0 and 1
	{"y": 645.0, "x_offset": -5.0, "z_offset": -18.0, "size_x": 10.0, "size_z": 5.0},
	# Between section 1 and 2 (narrow)
	{"y": 775.0, "x_offset": 0.0, "z_offset": -26.0, "size_x": 7.0, "size_z": 4.0},
	# Between section 2 and 3 (wider for combat)
	{"y": 885.0, "x_offset": -3.0, "z_offset": -34.0, "size_x": 12.0, "size_z": 6.0},
	# Between section 3 and 4
	{"y": 1035.0, "x_offset": 5.0, "z_offset": -42.0, "size_x": 8.0, "size_z": 5.0},
	# Between section 4 and 5
	{"y": 1150.0, "x_offset": 3.0, "z_offset": -48.0, "size_x": 9.0, "size_z": 5.0},
	# Zone boundary platform at y=1200
	{"y": ZONE_TOP, "x_offset": 0.0, "z_offset": -52.0, "size_x": 15.0, "size_z": 8.0},
]

## Boulder field definitions: clusters of large rocks to navigate around.
## {center_y, center_x, center_z, count, spread}
var _boulder_fields: Array[Dictionary] = [
	# Boulder field at base of section 3
	{"center_y": 888.0, "center_x": -3.0, "center_z": -34.0, "count": 8, "spread": 8.0},
	# Scattered boulders on transition ledge
	{"center_y": 502.0, "center_x": 5.0, "center_z": -9.0, "count": 5, "spread": 6.0},
	# Boulder cluster near ridgeline
	{"center_y": 780.0, "center_x": 8.0, "center_z": -28.0, "count": 4, "spread": 5.0},
]


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	# Load packed scenes.
	_anchor_packed = load(ANCHOR_SCENE) as PackedScene
	_titan_packed = load(TITAN_SCENE) as PackedScene
	_scout_packed = load(SCOUT_SCENE) as PackedScene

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

	_enemy_container = Node3D.new()
	_enemy_container.name = "Enemies"
	add_child(_enemy_container)

	_supply_container = Node3D.new()
	_supply_container.name = "SupplyCaches"
	add_child(_supply_container)

	_decoration_container = Node3D.new()
	_decoration_container.name = "Decorations"
	add_child(_decoration_container)

	# Build everything.
	_build_transition_platform()
	_build_wall_sections()
	_build_ledges()
	_build_boulder_fields()
	_build_overhangs()
	_build_anchor_points()
	_build_enemies()
	_build_supply_caches()
	_build_decorations()
	_build_zone_boundary_marker()


# ---------------------------------------------------------------------------
# Transition Platform (y=500, connecting from Zone 1)
# ---------------------------------------------------------------------------

func _build_transition_platform() -> void:
	var platform := _create_terrain_box(
		Vector3(15.0, 1.5, 10.0),
		Vector3(5.0, ZONE_BASE - 0.75, -10.0),
		ROCK_COLOR
	)
	platform.name = "TransitionPlatform"
	_terrain_container.add_child(platform)

	# A ramp leading from the Zone 1 exit toward the first wall.
	var ramp := _create_terrain_box(
		Vector3(8.0, 0.5, 6.0),
		Vector3(2.0, ZONE_BASE + 2.0, -13.0),
		ROCK_DARK_COLOR
	)
	ramp.name = "TransitionRamp"
	ramp.rotation_degrees.x = -20.0
	_terrain_container.add_child(ramp)


# ---------------------------------------------------------------------------
# Wall Sections
# ---------------------------------------------------------------------------

func _build_wall_sections() -> void:
	for i in range(_wall_sections.size()):
		var section: Dictionary = _wall_sections[i]
		var wall := _create_wall_section(section, i)
		wall.name = "WallSection_%d" % i
		_terrain_container.add_child(wall)

		# Generate grip points on this wall.
		_generate_grip_points_for_wall(section)


func _create_wall_section(section: Dictionary, _index: int) -> Node3D:
	var wall_root := Node3D.new()

	var height: float = section["height"]
	var width: float = section["width"]
	var base_y: float = section["base_y"]
	var x_off: float = section["x_offset"]
	var z_off: float = section["z_offset"]
	var rot_y: float = section["rot_y"]
	var wall_type: String = section["type"]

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

	var color: Color = ROCK_COLOR
	if wall_type == "overhang":
		color = OVERHANG_COLOR
	elif wall_type == "ridgeline":
		color = ROCK_LIGHT_COLOR

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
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

	# Add protruding rock features — more angular than Zone 1.
	var num_features: int = randi_range(4, 8)
	for f in range(num_features):
		var feature_y: float = base_y + randf_range(10.0, height - 10.0)
		var feature_x: float = x_off + randf_range(-width * 0.4, width * 0.4)
		var feature_z: float = z_off + WALL_DEPTH * 0.5 + randf_range(0.3, 1.5)

		var feature := _create_terrain_box(
			Vector3(randf_range(1.5, 5.0), randf_range(1.0, 4.0), randf_range(0.5, 2.0)),
			Vector3(feature_x, feature_y, feature_z),
			ROCK_DARK_COLOR
		)
		feature.name = "RockFeature_%d" % f
		# More angular rotations than Zone 1.
		feature.rotation_degrees.y = rot_y + randf_range(-25.0, 25.0)
		feature.rotation_degrees.z = randf_range(-10.0, 10.0)
		wall_root.add_child(feature)

	# Add cliff face cracks/ledge lines for visual variety on cliff type.
	if wall_type == "cliff":
		var num_cracks: int = randi_range(2, 4)
		for c in range(num_cracks):
			var crack_y: float = base_y + randf_range(20.0, height - 20.0)
			var crack_x: float = x_off + randf_range(-width * 0.3, width * 0.3)
			var crack := _create_terrain_box(
				Vector3(randf_range(3.0, 8.0), 0.3, 0.4),
				Vector3(crack_x, crack_y, z_off + WALL_DEPTH * 0.5 + 0.1),
				ROCK_DARK_COLOR
			)
			crack.name = "CrackLine_%d" % c
			crack.rotation_degrees.z = randf_range(-15.0, 15.0)
			wall_root.add_child(crack)

	return wall_root


# ---------------------------------------------------------------------------
# Overhangs — sections where the wall leans outward
# ---------------------------------------------------------------------------

func _build_overhangs() -> void:
	# Build overhang geometry for overhang-type wall sections.
	for i in range(_wall_sections.size()):
		var section: Dictionary = _wall_sections[i]
		if section["type"] != "overhang":
			continue

		var height: float = section["height"]
		var width: float = section["width"]
		var base_y: float = section["base_y"]
		var x_off: float = section["x_offset"]
		var z_off: float = section["z_offset"]
		var rot_y: float = section["rot_y"]

		# Create an angled slab that leans outward from the top third of the wall.
		# This makes climbing harder — the player hangs underneath.
		var overhang_base_y: float = base_y + height * 0.65
		var overhang_height: float = height * 0.35
		var overhang_body := StaticBody3D.new()
		overhang_body.collision_layer = LAYER_TERRAIN
		overhang_body.collision_mask = 0
		overhang_body.position = Vector3(
			x_off,
			overhang_base_y + overhang_height * 0.5,
			z_off + 2.0  # Shifted outward
		)
		overhang_body.rotation_degrees.y = rot_y
		# Lean outward by tilting on X axis.
		overhang_body.rotation_degrees.x = 15.0

		var oh_mesh := MeshInstance3D.new()
		var oh_box := BoxMesh.new()
		oh_box.size = Vector3(width * 0.8, overhang_height, WALL_DEPTH * 1.5)
		oh_mesh.mesh = oh_box

		var oh_mat := StandardMaterial3D.new()
		oh_mat.albedo_color = OVERHANG_COLOR
		oh_mat.roughness = 0.95
		oh_mesh.set_surface_override_material(0, oh_mat)
		overhang_body.add_child(oh_mesh)

		var oh_col := CollisionShape3D.new()
		var oh_shape := BoxShape3D.new()
		oh_shape.size = Vector3(width * 0.8, overhang_height, WALL_DEPTH * 1.5)
		oh_col.shape = oh_shape
		overhang_body.add_child(oh_col)

		overhang_body.name = "Overhang_%d" % i
		_terrain_container.add_child(overhang_body)


# ---------------------------------------------------------------------------
# Boulder Fields
# ---------------------------------------------------------------------------

func _build_boulder_fields() -> void:
	for field_idx in range(_boulder_fields.size()):
		var field: Dictionary = _boulder_fields[field_idx]
		var center := Vector3(field["center_x"], field["center_y"], field["center_z"])
		var count: int = field["count"]
		var spread: float = field["spread"]

		for b in range(count):
			var boulder_pos := Vector3(
				center.x + randf_range(-spread, spread),
				center.y + randf_range(-1.0, 2.0),
				center.z + randf_range(-spread * 0.5, spread * 0.5)
			)
			var boulder_size := Vector3(
				randf_range(1.0, 3.5),
				randf_range(1.0, 3.0),
				randf_range(1.0, 3.5)
			)

			var boulder := _create_terrain_box(boulder_size, boulder_pos, BOULDER_COLOR)
			boulder.name = "Boulder_%d_%d" % [field_idx, b]
			# Random angular rotation for rocky feel.
			boulder.rotation_degrees.x = randf_range(-20.0, 20.0)
			boulder.rotation_degrees.y = randf_range(0.0, 360.0)
			boulder.rotation_degrees.z = randf_range(-15.0, 15.0)
			_terrain_container.add_child(boulder)


# ---------------------------------------------------------------------------
# Grip Points
# ---------------------------------------------------------------------------

func _generate_grip_points_for_wall(section: Dictionary) -> void:
	var height: float = section["height"]
	var width: float = section["width"]
	var base_y: float = section["base_y"]
	var x_off: float = section["x_offset"]
	var z_off: float = section["z_offset"]
	var rot_y: float = section["rot_y"]
	var wall_type: String = section["type"]

	# Determine grip density based on wall type.
	# ~150 total: cliff sections sparser (rely on ODM), overhangs denser.
	var grip_count: int
	match wall_type:
		"cliff":
			grip_count = 22  # Sparser on steep cliffs — rely on ODM
		"overhang":
			grip_count = 32  # Denser near overhangs — need careful hand placement
		"ridgeline":
			grip_count = 18  # Very sparse on ridgelines — exposed
		_:
			grip_count = 24

	# Rotation to transform local offsets.
	var rot_rad: float = deg_to_rad(rot_y)

	for g in range(grip_count):
		# Random position on the wall face.
		var local_x: float = randf_range(-width * 0.45, width * 0.45)
		var local_y: float = randf_range(3.0, height - 3.0)
		var local_z: float = WALL_DEPTH * 0.5 + 0.15  # Slightly in front of wall

		# Rotate the local x/z offset by the wall's Y rotation.
		var world_x: float = x_off + local_x * cos(rot_rad) - local_z * sin(rot_rad)
		var world_z: float = z_off + local_x * sin(rot_rad) + local_z * cos(rot_rad)
		var world_y: float = base_y + local_y

		_create_grip_point(Vector3(world_x, world_y, world_z))


func _create_grip_point(pos: Vector3) -> void:
	var grip := StaticBody3D.new()
	grip.collision_layer = LAYER_GRIP
	grip.collision_mask = 0
	grip.position = pos

	# Small collision box for the grip surface.
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 0.3, 0.3)
	col.shape = box
	grip.add_child(col)

	# Small visual nub.
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.25, 0.15, 0.2)
	mesh.mesh = box_mesh

	var mat := StandardMaterial3D.new()
	mat.albedo_color = ROCK_DARK_COLOR
	mat.roughness = 1.0
	mesh.set_surface_override_material(0, mat)
	grip.add_child(mesh)

	# Set surface metadata for the climbing system.
	grip.set_meta("surface_type", "rock")

	_grip_container.add_child(grip)


# ---------------------------------------------------------------------------
# Ledges
# ---------------------------------------------------------------------------

func _build_ledges() -> void:
	for i in range(_ledges.size()):
		var ledge_data: Dictionary = _ledges[i]
		var ledge := _create_terrain_box(
			Vector3(ledge_data["size_x"], 1.5, ledge_data["size_z"]),
			Vector3(ledge_data["x_offset"], ledge_data["y"] - 0.75, ledge_data["z_offset"]),
			LEDGE_COLOR
		)
		ledge.name = "Ledge_%d" % i
		_terrain_container.add_child(ledge)


# ---------------------------------------------------------------------------
# Anchor Points (ODM grapple targets) — more than Zone 1, ODM is essential
# ---------------------------------------------------------------------------

func _build_anchor_points() -> void:
	if not _anchor_packed:
		push_warning("Zone2: Could not load anchor scene")
		return

	# Generate anchors along each wall section — denser than Zone 1.
	for section in _wall_sections:
		var height: float = section["height"]
		var base_y: float = section["base_y"]
		var x_off: float = section["x_offset"]
		var z_off: float = section["z_offset"]
		var width: float = section["width"]
		var rot_y: float = section["rot_y"]
		var rot_rad: float = deg_to_rad(rot_y)
		var wall_type: String = section["type"]

		# ~1 anchor per 6m of vertical height, with overhang bonus.
		# Yields ~120 total anchors across the zone.
		var num_anchors: int = int(height / 6.0)

		# Extra anchors near overhangs (ODM is critical there).
		if wall_type == "overhang":
			num_anchors = int(num_anchors * 1.4)

		for a in range(num_anchors):
			var local_x: float = randf_range(-width * 0.4, width * 0.4)
			var local_y: float = base_y + (float(a) / float(num_anchors)) * height + randf_range(-2.0, 2.0)
			var local_z: float = WALL_DEPTH * 0.5 + randf_range(0.5, 3.0)

			var world_x: float = x_off + local_x * cos(rot_rad) - local_z * sin(rot_rad)
			var world_z: float = z_off + local_x * sin(rot_rad) + local_z * cos(rot_rad)

			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(world_x, local_y, world_z)
			_anchor_container.add_child(anchor)

	# Extra anchors near combat areas (on ledges) — not every ledge needs them.
	# Skip the first and last ledge (transition platforms) to control count.
	for i in range(1, _ledges.size() - 1):
		var ledge: Dictionary = _ledges[i]
		var ledge_y: float = ledge["y"]
		var ledge_x: float = ledge["x_offset"]
		var ledge_z: float = ledge["z_offset"]
		var ledge_sx: float = ledge["size_x"]

		# 2-3 anchors around each interior ledge at varying heights above it.
		for a in range(randi_range(2, 3)):
			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(
				ledge_x + randf_range(-ledge_sx * 0.6, ledge_sx * 0.6),
				ledge_y + randf_range(3.0, 15.0),
				ledge_z + randf_range(-3.0, 3.0)
			)
			_anchor_container.add_child(anchor)

	# Extra anchors near scout positions — give the player dodge options.
	var scout_positions: Array[Vector3] = [
		Vector3(12.0, 660.0, -17.0),
		Vector3(-8.0, 790.0, -27.0),
		Vector3(10.0, 1050.0, -40.0),
		Vector3(-3.0, 1160.0, -46.0),
	]
	for scout_pos in scout_positions:
		for a in range(randi_range(2, 3)):
			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(
				scout_pos.x + randf_range(-6.0, 6.0),
				scout_pos.y + randf_range(-5.0, 10.0),
				scout_pos.z + randf_range(-4.0, 4.0)
			)
			_anchor_container.add_child(anchor)


# ---------------------------------------------------------------------------
# Enemies — Pure Titans and Marleyan Scouts
# ---------------------------------------------------------------------------

func _build_enemies() -> void:
	_build_titans()
	_build_scouts()


func _build_titans() -> void:
	if not _titan_packed:
		push_warning("Zone2: Could not load titan scene")
		return

	## 6 Pure Titans on ledges and boulder fields — tighter spaces than Zone 1.
	var titan_placements: Array[Dictionary] = [
		# On the transition ledge — guards the entrance
		{"pos": Vector3(8.0, ZONE_BASE, -8.0)},
		# On ledge between section 0 and 1
		{"pos": Vector3(-3.0, 645.0, -16.0)},
		# In the boulder field near section 3
		{"pos": Vector3(-5.0, 888.0, -32.0)},
		{"pos": Vector3(2.0, 888.0, -36.0)},
		# On ledge between section 3 and 4
		{"pos": Vector3(7.0, 1035.0, -41.0)},
		# On the pre-boundary ledge
		{"pos": Vector3(5.0, 1150.0, -47.0)},
	]

	for placement in titan_placements:
		var titan: Node3D = _titan_packed.instantiate()
		titan.position = placement["pos"]
		_enemy_container.add_child(titan)


func _build_scouts() -> void:
	if not _scout_packed:
		push_warning("Zone2: Could not load scout scene")
		return

	## 4 Marleyan Scouts on elevated perches/ridgelines with clear sightlines.
	## Positioned where they have line of sight to climbing paths,
	## but near ODM anchors so the player can dodge.
	var scout_placements: Array[Dictionary] = [
		# Perched on a rock outcrop overlooking the section 0-1 transition
		{"pos": Vector3(12.0, 660.0, -17.0)},
		# On the ridgeline section — commands view of the narrow path
		{"pos": Vector3(-8.0, 790.0, -27.0)},
		# High perch overlooking the section 3-4 transition
		{"pos": Vector3(10.0, 1050.0, -40.0)},
		# Near the top — guards approach to the rock arch
		{"pos": Vector3(-3.0, 1160.0, -46.0)},
	]

	for placement in scout_placements:
		var scout: Node3D = _scout_packed.instantiate()
		scout.position = placement["pos"]
		_enemy_container.add_child(scout)

		# Create a small elevated perch for the scout to stand on.
		var perch := _create_terrain_box(
			Vector3(3.0, 1.0, 2.5),
			placement["pos"] + Vector3(0.0, -0.5, 0.0),
			ROCK_DARK_COLOR
		)
		perch.name = "ScoutPerch"
		_terrain_container.add_child(perch)


# ---------------------------------------------------------------------------
# Supply Caches
# ---------------------------------------------------------------------------

func _build_supply_caches() -> void:
	# Cache 1: Blade cache on the first major ledge (between sections 0-1).
	var cache_1 := SupplyCache.new()
	cache_1.name = "BladeCache_Z2"
	cache_1.restore_blades = true
	cache_1.position = Vector3(-2.0, 645.0, -17.0)
	_supply_container.add_child(cache_1)

	# Cache 2: Gas cache before the big cliff (between sections 2-3).
	# ODM gas is critical in this zone.
	var cache_2 := SupplyCache.new()
	cache_2.name = "GasCache_Z2"
	cache_2.restore_gas = true
	cache_2.position = Vector3(-1.0, 885.0, -33.0)
	_supply_container.add_child(cache_2)

	# Cache 3: Bandage (health) before the final push (between sections 4-5).
	var cache_3 := SupplyCache.new()
	cache_3.name = "BandageCache_Z2"
	cache_3.restore_health = true
	cache_3.position = Vector3(5.0, 1150.0, -47.0)
	_supply_container.add_child(cache_3)


# ---------------------------------------------------------------------------
# Decorations — no trees (above treeline), loose rocks and outcrops
# ---------------------------------------------------------------------------

func _build_decorations() -> void:
	# Scattered loose rocks on ledges for visual variety.
	var loose_rock_positions: Array[Vector3] = [
		# Transition platform rocks
		Vector3(9.0, ZONE_BASE, -8.0),
		Vector3(-2.0, ZONE_BASE, -12.0),
		Vector3(12.0, ZONE_BASE, -11.0),
		# Ledge rocks
		Vector3(-8.0, 645.0, -16.0),
		Vector3(3.0, 645.0, -20.0),
		Vector3(2.0, 775.0, -25.0),
		Vector3(-6.0, 885.0, -32.0),
		Vector3(8.0, 1035.0, -40.0),
		Vector3(-1.0, 1150.0, -49.0),
		Vector3(7.0, 1150.0, -46.0),
	]

	for pos in loose_rock_positions:
		var rock := _create_loose_rock(pos)
		_decoration_container.add_child(rock)

	# Rocky outcrops along the walls — larger decorative formations.
	var outcrop_positions: Array[Vector3] = [
		Vector3(18.0, 560.0, -14.0),
		Vector3(-18.0, 700.0, -20.0),
		Vector3(15.0, 850.0, -35.0),
		Vector3(-12.0, 950.0, -42.0),
		Vector3(14.0, 1100.0, -47.0),
	]

	for pos in outcrop_positions:
		var outcrop := _create_rocky_outcrop(pos)
		_decoration_container.add_child(outcrop)


func _create_loose_rock(pos: Vector3) -> Node3D:
	var rock_root := Node3D.new()
	rock_root.position = pos

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	var size := Vector3(
		randf_range(0.3, 1.2),
		randf_range(0.2, 0.8),
		randf_range(0.3, 1.0)
	)
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.position.y = size.y * 0.5

	var mat := StandardMaterial3D.new()
	mat.albedo_color = BOULDER_COLOR.lerp(ROCK_DARK_COLOR, randf_range(0.0, 0.5))
	mat.roughness = 1.0
	mesh.set_surface_override_material(0, mat)

	# Random rotation for natural look.
	mesh.rotation_degrees.y = randf_range(0.0, 360.0)
	mesh.rotation_degrees.x = randf_range(-10.0, 10.0)

	rock_root.add_child(mesh)
	return rock_root


func _create_rocky_outcrop(pos: Vector3) -> Node3D:
	var outcrop_root := Node3D.new()
	outcrop_root.position = pos

	# Build 2-4 stacked/overlapping boxes for a craggy formation.
	var num_blocks: int = randi_range(2, 4)
	for i in range(num_blocks):
		var block_mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(
			randf_range(2.0, 5.0),
			randf_range(2.0, 6.0),
			randf_range(1.5, 4.0)
		)
		block_mesh.mesh = box
		block_mesh.position = Vector3(
			randf_range(-1.5, 1.5),
			float(i) * randf_range(1.5, 3.0),
			randf_range(-1.0, 1.0)
		)
		block_mesh.rotation_degrees.y = randf_range(-30.0, 30.0)
		block_mesh.rotation_degrees.z = randf_range(-8.0, 8.0)

		var mat := StandardMaterial3D.new()
		mat.albedo_color = ROCK_COLOR.lerp(ROCK_LIGHT_COLOR, randf_range(0.0, 0.4))
		mat.roughness = 0.95
		block_mesh.set_surface_override_material(0, mat)

		outcrop_root.add_child(block_mesh)

	return outcrop_root


# ---------------------------------------------------------------------------
# Zone Boundary Marker (y = 1200) — Rock Arch
# ---------------------------------------------------------------------------

func _build_zone_boundary_marker() -> void:
	# A large rock arch the player passes through marking transition to Zone 3.
	var arch_pos := Vector3(0.0, ZONE_TOP, -52.0)

	# Left pillar of the arch.
	var left_pillar := _create_terrain_box(
		Vector3(2.0, 10.0, 2.0),
		arch_pos + Vector3(-5.0, 5.0, 0.0),
		ARCH_COLOR
	)
	left_pillar.name = "ArchPillarLeft"
	_decoration_container.add_child(left_pillar)

	# Right pillar of the arch.
	var right_pillar := _create_terrain_box(
		Vector3(2.0, 10.0, 2.0),
		arch_pos + Vector3(5.0, 5.0, 0.0),
		ARCH_COLOR
	)
	right_pillar.name = "ArchPillarRight"
	_decoration_container.add_child(right_pillar)

	# Arch top — curved by angling two slabs that meet in the middle.
	var arch_left := _create_terrain_box(
		Vector3(6.0, 1.5, 2.5),
		arch_pos + Vector3(-2.5, 10.5, 0.0),
		ARCH_COLOR
	)
	arch_left.name = "ArchTopLeft"
	arch_left.rotation_degrees.z = 15.0  # Angled inward
	_decoration_container.add_child(arch_left)

	var arch_right := _create_terrain_box(
		Vector3(6.0, 1.5, 2.5),
		arch_pos + Vector3(2.5, 10.5, 0.0),
		ARCH_COLOR
	)
	arch_right.name = "ArchTopRight"
	arch_right.rotation_degrees.z = -15.0  # Angled inward
	_decoration_container.add_child(arch_right)

	# Keystone at the top of the arch.
	var keystone := _create_terrain_box(
		Vector3(2.5, 2.0, 2.5),
		arch_pos + Vector3(0.0, 11.5, 0.0),
		ROCK_LIGHT_COLOR
	)
	keystone.name = "ArchKeystone"
	_decoration_container.add_child(keystone)

	# Some rubble around the base of the arch.
	for i in range(6):
		var rubble_pos := arch_pos + Vector3(
			randf_range(-7.0, 7.0),
			randf_range(0.0, 1.5),
			randf_range(-2.0, 2.0)
		)
		var rubble := _create_loose_rock(rubble_pos)
		rubble.name = "ArchRubble_%d" % i
		_decoration_container.add_child(rubble)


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
