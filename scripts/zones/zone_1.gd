extends Node3D
## Zone 1 — Treeline (0–500 m altitude).
##
## The first playable zone. Procedurally generates a vertical climbing course
## consisting of rock wall sections, grip points, ODM anchor points, ledges,
## Pure Titan enemies, supply caches, and decorative trees.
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

## Zone dimensions.
const ZONE_HEIGHT: float = 500.0
const WALL_WIDTH: float = 30.0      # Width of each wall section (X axis)
const WALL_DEPTH: float = 2.0       # Thickness of walls (Z axis)

## Colors.
const ROCK_COLOR := Color(0.42, 0.38, 0.32, 1.0)
const ROCK_DARK_COLOR := Color(0.32, 0.28, 0.24, 1.0)
const LEDGE_COLOR := Color(0.38, 0.35, 0.30, 1.0)
const TREE_TRUNK_COLOR := Color(0.35, 0.22, 0.12, 1.0)
const TREE_CANOPY_COLOR := Color(0.18, 0.38, 0.15, 1.0)
const SUMMIT_MARKER_COLOR := Color(0.55, 0.50, 0.42, 1.0)

# ---------------------------------------------------------------------------
# Preloaded resources
# ---------------------------------------------------------------------------

var _anchor_packed: PackedScene
var _titan_packed: PackedScene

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

## Each wall section: {base_y, height, x_offset, z_offset, rotation_y, width}
## The climbing course zigzags as it goes up.
var _wall_sections: Array[Dictionary] = [
	# Section 1: First wall straight ahead from spawn
	{"base_y": 5.0, "height": 120.0, "x_offset": 0.0, "z_offset": -12.0, "rot_y": 0.0, "width": WALL_WIDTH},
	# Section 2: Shifted right, slight angle
	{"base_y": 130.0, "height": 130.0, "x_offset": 10.0, "z_offset": -18.0, "rot_y": 15.0, "width": WALL_WIDTH},
	# Section 3A: Exposed path (left fork) — fewer grips, more anchors
	{"base_y": 265.0, "height": 110.0, "x_offset": -8.0, "z_offset": -25.0, "rot_y": -10.0, "width": 15.0},
	# Section 3B: Sheltered path (right fork) — more grips, safer
	{"base_y": 265.0, "height": 110.0, "x_offset": 20.0, "z_offset": -20.0, "rot_y": 5.0, "width": 18.0},
	# Section 4: Final push to zone boundary (paths merge)
	{"base_y": 380.0, "height": 115.0, "x_offset": 5.0, "z_offset": -30.0, "rot_y": 0.0, "width": WALL_WIDTH},
]

## Ledge definitions: {y, x_offset, z_offset, size_x, size_z}
var _ledges: Array[Dictionary] = [
	# Between section 1 and 2
	{"y": 125.0, "x_offset": 5.0, "z_offset": -14.0, "size_x": 8.0, "size_z": 5.0},
	# Before the fork
	{"y": 260.0, "x_offset": 5.0, "z_offset": -20.0, "size_x": 12.0, "size_z": 6.0},
	# Mid-fork rest ledge (exposed path)
	{"y": 320.0, "x_offset": -8.0, "z_offset": -24.0, "size_x": 5.0, "size_z": 3.0},
	# Mid-fork rest ledge (sheltered path)
	{"y": 315.0, "x_offset": 20.0, "z_offset": -19.0, "size_x": 6.0, "size_z": 4.0},
	# After paths merge, before final wall
	{"y": 375.0, "x_offset": 5.0, "z_offset": -28.0, "size_x": 10.0, "size_z": 5.0},
	# Zone boundary platform
	{"y": ZONE_HEIGHT, "x_offset": 5.0, "z_offset": -32.0, "size_x": 15.0, "size_z": 8.0},
]


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	# Load packed scenes.
	_anchor_packed = load(ANCHOR_SCENE) as PackedScene
	_titan_packed = load(TITAN_SCENE) as PackedScene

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
	_build_starting_platform()
	_build_wall_sections()
	_build_ledges()
	_build_anchor_points()
	_build_enemies()
	_build_supply_caches()
	_build_decorations()
	_build_zone_boundary_marker()


# ---------------------------------------------------------------------------
# Starting Platform (y=0)
# ---------------------------------------------------------------------------

func _build_starting_platform() -> void:
	var platform := _create_terrain_box(
		Vector3(20.0, 1.0, 20.0),
		Vector3(0.0, -0.5, 0.0),
		ROCK_COLOR
	)
	platform.name = "StartingPlatform"
	_terrain_container.add_child(platform)

	# A small ramp leading toward the first wall.
	var ramp := _create_terrain_box(
		Vector3(8.0, 0.5, 6.0),
		Vector3(0.0, 2.0, -10.0),
		ROCK_DARK_COLOR
	)
	ramp.name = "Ramp"
	# Tilt the ramp slightly upward.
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
		var is_exposed: bool = (i == 2)  # Section 3A is exposed path
		var is_sheltered: bool = (i == 3)  # Section 3B is sheltered path
		_generate_grip_points_for_wall(section, is_exposed, is_sheltered)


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

	# Add some protruding rock features for visual variety.
	var num_features: int = randi_range(3, 6)
	for f in range(num_features):
		var feature_y: float = base_y + randf_range(10.0, height - 10.0)
		var feature_x: float = x_off + randf_range(-width * 0.4, width * 0.4)
		var feature_z: float = z_off + WALL_DEPTH * 0.5 + randf_range(0.3, 1.0)

		var feature := _create_terrain_box(
			Vector3(randf_range(1.5, 4.0), randf_range(1.0, 3.0), randf_range(0.5, 1.5)),
			Vector3(feature_x, feature_y, feature_z),
			ROCK_DARK_COLOR
		)
		feature.name = "RockFeature_%d" % f
		feature.rotation_degrees.y = rot_y + randf_range(-15.0, 15.0)
		wall_root.add_child(feature)

	return wall_root


# ---------------------------------------------------------------------------
# Grip Points
# ---------------------------------------------------------------------------

func _generate_grip_points_for_wall(section: Dictionary, is_exposed: bool, is_sheltered: bool) -> void:
	var height: float = section["height"]
	var width: float = section["width"]
	var base_y: float = section["base_y"]
	var x_off: float = section["x_offset"]
	var z_off: float = section["z_offset"]
	var rot_y: float = section["rot_y"]

	# Determine grip density.
	var grip_count: int
	if is_exposed:
		grip_count = 12  # Fewer grips on exposed path
	elif is_sheltered:
		grip_count = 30  # More grips on sheltered path
	else:
		grip_count = 25  # Normal density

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
# Anchor Points (ODM grapple targets)
# ---------------------------------------------------------------------------

func _build_anchor_points() -> void:
	if not _anchor_packed:
		push_warning("Zone1: Could not load anchor scene")
		return

	# Generate anchors along each wall section.
	for section in _wall_sections:
		var height: float = section["height"]
		var base_y: float = section["base_y"]
		var x_off: float = section["x_offset"]
		var z_off: float = section["z_offset"]
		var width: float = section["width"]
		var rot_y: float = section["rot_y"]
		var rot_rad: float = deg_to_rad(rot_y)

		# ~1 anchor per 5m of vertical height, spread horizontally.
		var num_anchors: int = int(height / 5.0)
		for a in range(num_anchors):
			var local_x: float = randf_range(-width * 0.4, width * 0.4)
			var local_y: float = base_y + (float(a) / float(num_anchors)) * height + randf_range(-2.0, 2.0)
			var local_z: float = WALL_DEPTH * 0.5 + randf_range(0.5, 2.5)

			var world_x: float = x_off + local_x * cos(rot_rad) - local_z * sin(rot_rad)
			var world_z: float = z_off + local_x * sin(rot_rad) + local_z * cos(rot_rad)

			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(world_x, local_y, world_z)
			_anchor_container.add_child(anchor)

	# Extra anchors near combat areas (on ledges).
	for ledge in _ledges:
		var ledge_y: float = ledge["y"]
		var ledge_x: float = ledge["x_offset"]
		var ledge_z: float = ledge["z_offset"]
		var ledge_sx: float = ledge["size_x"]

		# 3-5 anchors around each ledge at varying heights above it.
		for a in range(randi_range(3, 5)):
			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(
				ledge_x + randf_range(-ledge_sx * 0.6, ledge_sx * 0.6),
				ledge_y + randf_range(3.0, 15.0),
				ledge_z + randf_range(-3.0, 3.0)
			)
			_anchor_container.add_child(anchor)

	# Anchors along the starting area and above spawn.
	for a in range(5):
		var anchor: Node3D = _anchor_packed.instantiate()
		anchor.position = Vector3(
			randf_range(-8.0, 8.0),
			randf_range(5.0, 20.0),
			randf_range(-10.0, -5.0)
		)
		_anchor_container.add_child(anchor)


# ---------------------------------------------------------------------------
# Enemies (Pure Titans)
# ---------------------------------------------------------------------------

func _build_enemies() -> void:
	if not _titan_packed:
		push_warning("Zone1: Could not load titan scene")
		return

	## Titan placement data: {position, patrol note}
	var titan_placements: Array[Dictionary] = [
		# Bottom tutorial encounters (widely spaced).
		{"pos": Vector3(8.0, 0.0, 5.0)},
		{"pos": Vector3(-6.0, 0.0, 8.0)},
		# Mid-zone on ledges.
		{"pos": Vector3(5.0, 125.0, -12.0)},
		{"pos": Vector3(5.0, 260.0, -18.0)},
		{"pos": Vector3(-8.0, 320.0, -22.0)},
		# Near the top (denser, more pressure).
		{"pos": Vector3(5.0, 375.0, -26.0)},
		{"pos": Vector3(10.0, 375.0, -30.0)},
		{"pos": Vector3(5.0, ZONE_HEIGHT, -30.0)},
	]

	for placement in titan_placements:
		var titan: Node3D = _titan_packed.instantiate()
		titan.position = placement["pos"]
		_enemy_container.add_child(titan)


# ---------------------------------------------------------------------------
# Supply Caches
# ---------------------------------------------------------------------------

func _build_supply_caches() -> void:
	# Cache 1: Blade cache on the first ledge.
	var cache_1 := SupplyCache.new()
	cache_1.name = "BladeCache_1"
	cache_1.restore_blades = true
	cache_1.position = Vector3(3.0, 125.0, -13.0)
	_supply_container.add_child(cache_1)

	# Cache 2: Gas cache before the fork.
	var cache_2 := SupplyCache.new()
	cache_2.name = "GasCache_1"
	cache_2.restore_gas = true
	cache_2.position = Vector3(7.0, 260.0, -19.0)
	_supply_container.add_child(cache_2)

	# Cache 3: Bandage (health) on the merge ledge before final wall.
	var cache_3 := SupplyCache.new()
	cache_3.name = "BandageCache_1"
	cache_3.restore_health = true
	cache_3.position = Vector3(3.0, 375.0, -27.0)
	_supply_container.add_child(cache_3)


# ---------------------------------------------------------------------------
# Decorative Trees
# ---------------------------------------------------------------------------

func _build_decorations() -> void:
	# Place trees on the starting platform and on ledges.
	var tree_positions: Array[Vector3] = [
		# Starting platform trees.
		Vector3(-7.0, 0.0, -3.0),
		Vector3(8.0, 0.0, 4.0),
		Vector3(-5.0, 0.0, 7.0),
		Vector3(6.0, 0.0, -6.0),
		Vector3(-3.0, 0.0, 9.0),
		# Ledge trees (lower altitude = treeline).
		Vector3(2.0, 125.0, -11.0),
		Vector3(8.0, 125.0, -15.0),
		Vector3(3.0, 260.0, -17.0),
		Vector3(9.0, 260.0, -22.0),
	]

	for pos in tree_positions:
		var tree := _create_tree(pos)
		_decoration_container.add_child(tree)


func _create_tree(pos: Vector3) -> Node3D:
	var tree_root := Node3D.new()
	tree_root.position = pos

	var trunk_height: float = randf_range(3.0, 6.0)
	var trunk_radius: float = randf_range(0.15, 0.3)
	var canopy_radius: float = randf_range(1.2, 2.5)

	# Trunk (CSG-like, using MeshInstance3D with CylinderMesh).
	var trunk_mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = trunk_radius * 0.7
	cylinder.bottom_radius = trunk_radius
	cylinder.height = trunk_height
	trunk_mesh.mesh = cylinder
	trunk_mesh.position.y = trunk_height * 0.5

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = TREE_TRUNK_COLOR
	trunk_mat.roughness = 1.0
	trunk_mesh.set_surface_override_material(0, trunk_mat)
	tree_root.add_child(trunk_mesh)

	# Canopy (sphere).
	var canopy_mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = canopy_radius
	sphere.height = canopy_radius * 2.0
	canopy_mesh.mesh = sphere
	canopy_mesh.position.y = trunk_height + canopy_radius * 0.6

	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.albedo_color = TREE_CANOPY_COLOR
	canopy_mat.roughness = 1.0
	canopy_mesh.set_surface_override_material(0, canopy_mat)
	tree_root.add_child(canopy_mesh)

	return tree_root


# ---------------------------------------------------------------------------
# Zone Boundary Marker (y = 500)
# ---------------------------------------------------------------------------

func _build_zone_boundary_marker() -> void:
	# A distinctive stone pillar/torii gate marking the zone transition.
	var marker_pos := Vector3(5.0, ZONE_HEIGHT, -32.0)

	# Left pillar.
	var left_pillar := _create_terrain_box(
		Vector3(0.8, 5.0, 0.8),
		marker_pos + Vector3(-3.0, 2.5, 0.0),
		SUMMIT_MARKER_COLOR
	)
	left_pillar.name = "BoundaryPillarLeft"
	_decoration_container.add_child(left_pillar)

	# Right pillar.
	var right_pillar := _create_terrain_box(
		Vector3(0.8, 5.0, 0.8),
		marker_pos + Vector3(3.0, 2.5, 0.0),
		SUMMIT_MARKER_COLOR
	)
	right_pillar.name = "BoundaryPillarRight"
	_decoration_container.add_child(right_pillar)

	# Crossbeam.
	var crossbeam := _create_terrain_box(
		Vector3(8.0, 0.6, 0.6),
		marker_pos + Vector3(0.0, 5.3, 0.0),
		SUMMIT_MARKER_COLOR
	)
	crossbeam.name = "BoundaryCrossbeam"
	_decoration_container.add_child(crossbeam)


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
