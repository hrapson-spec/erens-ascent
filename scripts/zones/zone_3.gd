extends Node3D
## Zone 3 — Ice Fields (1200–2200 m altitude).
##
## The longest zone: 1000 m of vertical climb across glacial terrain.
## Features ice walls (2x stamina drain), crevasses that must be ODM'd across,
## frozen waterfalls, and ice shelves. Only Abnormal Titans patrol here.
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
const ABNORMAL_SCENE: String = "res://scenes/enemies/titans/abnormal_titan.tscn"

## Zone dimensions.
const ZONE_BASE: float = 1200.0
const ZONE_TOP: float = 2200.0
const ZONE_HEIGHT: float = 1000.0   # Longest zone
const WALL_WIDTH: float = 30.0      # Width of each wall section (X axis)
const WALL_DEPTH: float = 2.0       # Thickness of walls (Z axis)

## Colors.
const ICE_COLOR := Color(0.75, 0.88, 0.95, 1.0)          # Light blue ice
const ICE_DARK_COLOR := Color(0.55, 0.72, 0.85, 1.0)     # Deeper ice
const ICE_WHITE_COLOR := Color(0.90, 0.94, 0.97, 1.0)    # Snow-white ice surface
const ROCK_COLOR := Color(0.42, 0.38, 0.32, 1.0)         # Grey rock
const ROCK_DARK_COLOR := Color(0.32, 0.28, 0.24, 1.0)    # Darker rock
const LEDGE_COLOR := Color(0.65, 0.78, 0.88, 1.0)        # Icy ledge
const CREVASSE_COLOR := Color(0.08, 0.10, 0.18, 1.0)     # Dark void
const FROZEN_WATERFALL_COLOR := Color(0.70, 0.85, 0.95, 1.0)
const ICICLE_COLOR := Color(0.80, 0.90, 0.97, 1.0)
const BOUNDARY_ROCK_COLOR := Color(0.28, 0.25, 0.22, 1.0)  # Dark exposed rock at top

# ---------------------------------------------------------------------------
# Preloaded resources
# ---------------------------------------------------------------------------

var _anchor_packed: PackedScene
var _abnormal_packed: PackedScene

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

## Each wall section: {base_y, height, x_offset, z_offset, rotation_y, width, surface}
## The climbing course zigzags through ice and rock as it goes up.
## surface: "ice" or "rock" — alternating between the two.
var _wall_sections: Array[Dictionary] = [
	# Section 0: First wall above transition platform — rock base
	{"base_y": 1210.0, "height": 150.0, "x_offset": 0.0, "z_offset": -12.0, "rot_y": 0.0, "width": WALL_WIDTH, "surface": "rock"},
	# Section 1: Ice wall, shifted right
	{"base_y": 1365.0, "height": 160.0, "x_offset": 12.0, "z_offset": -20.0, "rot_y": 10.0, "width": WALL_WIDTH, "surface": "ice"},
	# Section 2: Rock face, shifted left
	{"base_y": 1540.0, "height": 140.0, "x_offset": -8.0, "z_offset": -28.0, "rot_y": -12.0, "width": 25.0, "surface": "rock"},
	# Section 3: Tall ice wall — mid-zone, narrower
	{"base_y": 1695.0, "height": 155.0, "x_offset": 5.0, "z_offset": -35.0, "rot_y": 5.0, "width": 22.0, "surface": "ice"},
	# Section 4: Rock outcropping, angled
	{"base_y": 1865.0, "height": 130.0, "x_offset": -5.0, "z_offset": -42.0, "rot_y": -8.0, "width": WALL_WIDTH, "surface": "rock"},
	# Section 5: Ice wall, final push zone
	{"base_y": 2005.0, "height": 140.0, "x_offset": 8.0, "z_offset": -48.0, "rot_y": 12.0, "width": 28.0, "surface": "ice"},
	# Section 6: Last rock wall leading to zone boundary
	{"base_y": 2155.0, "height": 40.0, "x_offset": 3.0, "z_offset": -52.0, "rot_y": 0.0, "width": WALL_WIDTH, "surface": "rock"},
]

## Ledge / ice shelf definitions: {y, x_offset, z_offset, size_x, size_z, surface}
var _ledges: Array[Dictionary] = [
	# Transition ledge from Zone 2
	{"y": 1205.0, "x_offset": 0.0, "z_offset": -10.0, "size_x": 10.0, "size_z": 6.0, "surface": "rock"},
	# Between section 0 and 1 (ice shelf)
	{"y": 1360.0, "x_offset": 6.0, "z_offset": -16.0, "size_x": 9.0, "size_z": 5.0, "surface": "ice"},
	# Ice shelf mid-section 1 (unstable-sized, narrow)
	{"y": 1440.0, "x_offset": 14.0, "z_offset": -22.0, "size_x": 5.0, "size_z": 3.0, "surface": "ice"},
	# Between section 2 and 3
	{"y": 1690.0, "x_offset": -2.0, "z_offset": -32.0, "size_x": 10.0, "size_z": 5.0, "surface": "rock"},
	# Ice shelf mid-section 3
	{"y": 1775.0, "x_offset": 8.0, "z_offset": -37.0, "size_x": 6.0, "size_z": 3.5, "surface": "ice"},
	# Between section 4 and 5
	{"y": 2000.0, "x_offset": 2.0, "z_offset": -45.0, "size_x": 10.0, "size_z": 5.0, "surface": "rock"},
	# Ice shelf in final push
	{"y": 2080.0, "x_offset": 10.0, "z_offset": -49.0, "size_x": 6.0, "size_z": 3.0, "surface": "ice"},
	# Zone boundary platform (ice gives way to dark rock)
	{"y": ZONE_TOP, "x_offset": 3.0, "z_offset": -54.0, "size_x": 15.0, "size_z": 8.0, "surface": "rock"},
]

## Crevasse definitions: {y, x_offset, z_offset, gap_width, gap_length}
## Crevasses are horizontal gaps in the terrain with kill zones below.
var _crevasses: Array[Dictionary] = [
	# Crevasse 1: between sections 0 and 1
	{"y": 1358.0, "x_offset": 3.0, "z_offset": -15.0, "gap_width": 12.0, "gap_length": 25.0},
	# Crevasse 2: between sections 2 and 3
	{"y": 1688.0, "x_offset": -1.0, "z_offset": -31.0, "gap_width": 15.0, "gap_length": 28.0},
	# Crevasse 3: between sections 3 and 4
	{"y": 1860.0, "x_offset": 0.0, "z_offset": -39.0, "gap_width": 18.0, "gap_length": 30.0},
	# Crevasse 4: between sections 5 and 6 (widest — most dangerous)
	{"y": 2150.0, "x_offset": 5.0, "z_offset": -50.0, "gap_width": 20.0, "gap_length": 30.0},
]

## Frozen waterfall definitions: {y, x_offset, z_offset, height}
var _frozen_waterfalls: Array[Dictionary] = [
	{"y": 1380.0, "x_offset": -10.0, "z_offset": -18.0, "height": 30.0},
	{"y": 1550.0, "x_offset": 18.0, "z_offset": -25.0, "height": 25.0},
	{"y": 1880.0, "x_offset": -12.0, "z_offset": -40.0, "height": 35.0},
	{"y": 2050.0, "x_offset": 20.0, "z_offset": -47.0, "height": 28.0},
]


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	# Load packed scenes.
	_anchor_packed = load(ANCHOR_SCENE) as PackedScene
	_abnormal_packed = load(ABNORMAL_SCENE) as PackedScene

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
	_build_crevasses()
	_build_frozen_waterfalls()
	_build_anchor_points()
	_build_enemies()
	_build_supply_caches()
	_build_decorations()
	_build_zone_boundary_marker()


# ---------------------------------------------------------------------------
# Transition Platform (y=1200) — connects from Zone 2
# ---------------------------------------------------------------------------

func _build_transition_platform() -> void:
	var platform := _create_terrain_box(
		Vector3(20.0, 1.5, 20.0),
		Vector3(0.0, ZONE_BASE - 0.75, 0.0),
		ROCK_COLOR
	)
	platform.name = "TransitionPlatform"
	_terrain_container.add_child(platform)

	# Ice ramp leading toward the first wall.
	var ramp := _create_terrain_box(
		Vector3(8.0, 0.5, 6.0),
		Vector3(0.0, ZONE_BASE + 2.0, -10.0),
		ICE_COLOR
	)
	ramp.name = "IceRamp"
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
	var surface: String = section["surface"]

	var wall_color: Color = ICE_COLOR if surface == "ice" else ROCK_COLOR
	var feature_color: Color = ICE_DARK_COLOR if surface == "ice" else ROCK_DARK_COLOR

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
	mat.albedo_color = wall_color
	if surface == "ice":
		mat.roughness = 0.15  # Smooth, shiny ice
		mat.metallic = 0.1
	else:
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

	# Add protruding features for visual variety.
	var num_features: int = randi_range(3, 6)
	for f in range(num_features):
		var feature_y: float = base_y + randf_range(10.0, height - 10.0)
		var feature_x: float = x_off + randf_range(-width * 0.4, width * 0.4)
		var feature_z: float = z_off + WALL_DEPTH * 0.5 + randf_range(0.3, 1.0)

		var feature := _create_terrain_box(
			Vector3(randf_range(1.5, 4.0), randf_range(1.0, 3.0), randf_range(0.5, 1.5)),
			Vector3(feature_x, feature_y, feature_z),
			feature_color
		)
		feature.name = "Feature_%d" % f
		feature.rotation_degrees.y = rot_y + randf_range(-15.0, 15.0)
		wall_root.add_child(feature)

	return wall_root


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
	var surface: String = section["surface"]

	# ~130 total across 7 wall sections + frozen waterfalls.
	# Ice walls get fewer grips (harder to grip), rock walls get more.
	var grip_count: int
	if surface == "ice":
		grip_count = 13  # Fewer holds on ice
	else:
		grip_count = 18  # More holds on rock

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

		_create_grip_point(Vector3(world_x, world_y, world_z), surface)


func _create_grip_point(pos: Vector3, surface_type: String) -> void:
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
	if surface_type == "ice":
		mat.albedo_color = ICE_DARK_COLOR
		mat.roughness = 0.2
		mat.metallic = 0.1
	else:
		mat.albedo_color = ROCK_DARK_COLOR
		mat.roughness = 1.0
	mesh.set_surface_override_material(0, mat)
	grip.add_child(mesh)

	# Set surface metadata for the climbing system.
	# "ice" grips drain stamina at 2x rate.
	grip.set_meta("surface_type", surface_type)

	_grip_container.add_child(grip)


# ---------------------------------------------------------------------------
# Ledges / Ice Shelves
# ---------------------------------------------------------------------------

func _build_ledges() -> void:
	for i in range(_ledges.size()):
		var ledge_data: Dictionary = _ledges[i]
		var surface: String = ledge_data["surface"]
		var color: Color = ICE_COLOR if surface == "ice" else LEDGE_COLOR

		var ledge := _create_terrain_box(
			Vector3(ledge_data["size_x"], 1.5, ledge_data["size_z"]),
			Vector3(ledge_data["x_offset"], ledge_data["y"] - 0.75, ledge_data["z_offset"]),
			color
		)
		ledge.name = "Ledge_%d" % i
		_terrain_container.add_child(ledge)


# ---------------------------------------------------------------------------
# Crevasses — gaps with kill zones below
# ---------------------------------------------------------------------------

func _build_crevasses() -> void:
	for i in range(_crevasses.size()):
		var crev: Dictionary = _crevasses[i]
		var crev_root := Node3D.new()
		crev_root.name = "Crevasse_%d" % i

		var y: float = crev["y"]
		var x_off: float = crev["x_offset"]
		var z_off: float = crev["z_offset"]
		var gap_w: float = crev["gap_width"]
		var gap_l: float = crev["gap_length"]

		# Visual dark void — a dark box below the gap to represent the abyss.
		var void_visual := MeshInstance3D.new()
		var void_mesh := BoxMesh.new()
		void_mesh.size = Vector3(gap_l, 3.0, gap_w)
		void_visual.mesh = void_mesh
		void_visual.position = Vector3(x_off, y - 5.0, z_off)

		var void_mat := StandardMaterial3D.new()
		void_mat.albedo_color = CREVASSE_COLOR
		void_mat.roughness = 1.0
		void_visual.set_surface_override_material(0, void_mat)
		crev_root.add_child(void_visual)

		# Kill zone Area3D at the bottom of the crevasse.
		var kill_zone := Area3D.new()
		kill_zone.name = "KillZone_%d" % i
		kill_zone.collision_layer = LAYER_KILL_ZONE
		kill_zone.collision_mask = 1  # Player layer
		kill_zone.monitoring = true
		kill_zone.position = Vector3(x_off, y - 10.0, z_off)

		var kill_col := CollisionShape3D.new()
		var kill_shape := BoxShape3D.new()
		kill_shape.size = Vector3(gap_l + 4.0, 4.0, gap_w + 4.0)
		kill_col.shape = kill_shape
		kill_zone.add_child(kill_col)

		crev_root.add_child(kill_zone)

		# Ice walls on the edges of the crevasse for visual framing.
		# Left edge.
		var left_edge := _create_terrain_box(
			Vector3(gap_l, 4.0, 1.5),
			Vector3(x_off, y - 2.0, z_off - gap_w * 0.5 - 0.75),
			ICE_DARK_COLOR
		)
		left_edge.name = "LeftEdge"
		crev_root.add_child(left_edge)

		# Right edge.
		var right_edge := _create_terrain_box(
			Vector3(gap_l, 4.0, 1.5),
			Vector3(x_off, y - 2.0, z_off + gap_w * 0.5 + 0.75),
			ICE_DARK_COLOR
		)
		right_edge.name = "RightEdge"
		crev_root.add_child(right_edge)

		_terrain_container.add_child(crev_root)

		# Add anchor point chains across each crevasse for ODM crossing.
		_build_crevasse_anchors(crev)


func _build_crevasse_anchors(crev: Dictionary) -> void:
	if not _anchor_packed:
		return

	var y: float = crev["y"]
	var x_off: float = crev["x_offset"]
	var z_off: float = crev["z_offset"]
	var gap_w: float = crev["gap_width"]
	var gap_l: float = crev["gap_length"]

	# Chain of anchors across the crevasse — 5-7 anchors per crevasse.
	var num_anchors: int = randi_range(5, 7)
	for a in range(num_anchors):
		var anchor: Node3D = _anchor_packed.instantiate()
		var frac: float = float(a) / float(num_anchors - 1)
		anchor.position = Vector3(
			x_off + randf_range(-gap_l * 0.3, gap_l * 0.3),
			y + randf_range(3.0, 12.0),
			z_off + lerp(-gap_w * 0.5, gap_w * 0.5, frac)
		)
		_anchor_container.add_child(anchor)

	# Extra anchors on both sides of the crevasse for approach/departure.
	for side in [-1.0, 1.0]:
		for a in range(2):
			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(
				x_off + randf_range(-gap_l * 0.2, gap_l * 0.2),
				y + randf_range(5.0, 15.0),
				z_off + side * (gap_w * 0.5 + randf_range(2.0, 6.0))
			)
			_anchor_container.add_child(anchor)


# ---------------------------------------------------------------------------
# Frozen Waterfalls — vertical ice columns (climbable but slippery)
# ---------------------------------------------------------------------------

func _build_frozen_waterfalls() -> void:
	for i in range(_frozen_waterfalls.size()):
		var fw: Dictionary = _frozen_waterfalls[i]
		var fw_root := Node3D.new()
		fw_root.name = "FrozenWaterfall_%d" % i

		var y: float = fw["y"]
		var x_off: float = fw["x_offset"]
		var z_off: float = fw["z_offset"]
		var height: float = fw["height"]

		# Main ice column.
		var column := _create_terrain_box(
			Vector3(3.0, height, 2.5),
			Vector3(x_off, y + height * 0.5, z_off),
			FROZEN_WATERFALL_COLOR
		)
		column.name = "IceColumn"
		fw_root.add_child(column)

		# Secondary thinner columns for visual variety.
		for c in range(randi_range(1, 3)):
			var offset_x: float = randf_range(-2.0, 2.0)
			var col_height: float = height * randf_range(0.5, 0.85)
			var thin_col := _create_terrain_box(
				Vector3(randf_range(0.8, 1.5), col_height, randf_range(0.8, 1.5)),
				Vector3(x_off + offset_x, y + col_height * 0.5, z_off + randf_range(-1.0, 1.0)),
				ICE_WHITE_COLOR
			)
			thin_col.name = "ThinColumn_%d" % c
			fw_root.add_child(thin_col)

		_terrain_container.add_child(fw_root)

		# Add ice grip points on the frozen waterfall.
		_generate_waterfall_grips(fw)


func _generate_waterfall_grips(fw: Dictionary) -> void:
	var y: float = fw["y"]
	var x_off: float = fw["x_offset"]
	var z_off: float = fw["z_offset"]
	var height: float = fw["height"]

	# ~6 grip points per waterfall — ice surface type.
	for g in range(6):
		var grip_y: float = y + randf_range(3.0, height - 3.0)
		var grip_x: float = x_off + randf_range(-1.2, 1.2)
		var grip_z: float = z_off + 1.25 + 0.15  # Front face
		_create_grip_point(Vector3(grip_x, grip_y, grip_z), "ice")


# ---------------------------------------------------------------------------
# Anchor Points (ODM grapple targets)
# ---------------------------------------------------------------------------

func _build_anchor_points() -> void:
	if not _anchor_packed:
		push_warning("Zone3: Could not load anchor scene")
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

		# ~1 anchor per 6m of vertical height, spread horizontally.
		var num_anchors: int = int(height / 6.0)
		for a in range(num_anchors):
			var local_x: float = randf_range(-width * 0.4, width * 0.4)
			var local_y: float = base_y + (float(a) / float(num_anchors)) * height + randf_range(-2.0, 2.0)
			var local_z: float = WALL_DEPTH * 0.5 + randf_range(0.5, 2.5)

			var world_x: float = x_off + local_x * cos(rot_rad) - local_z * sin(rot_rad)
			var world_z: float = z_off + local_x * sin(rot_rad) + local_z * cos(rot_rad)

			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(world_x, local_y, world_z)
			_anchor_container.add_child(anchor)

	# Extra anchors near ledges / ice shelves.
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

	# Anchors near the transition platform.
	for a in range(5):
		var anchor: Node3D = _anchor_packed.instantiate()
		anchor.position = Vector3(
			randf_range(-8.0, 8.0),
			ZONE_BASE + randf_range(5.0, 20.0),
			randf_range(-10.0, -5.0)
		)
		_anchor_container.add_child(anchor)

	# Note: crevasse anchors are built in _build_crevasses().


# ---------------------------------------------------------------------------
# Enemies (Abnormal Titans only — pure Titan horror on ice)
# ---------------------------------------------------------------------------

func _build_enemies() -> void:
	if not _abnormal_packed:
		push_warning("Zone3: Could not load abnormal titan scene")
		return

	## 8 Abnormal Titans: 2 near start, 3 mid-zone, 3 near top.
	var titan_placements: Array[Dictionary] = [
		# 2 near the start — on ice shelves / transition area.
		{"pos": Vector3(4.0, 1205.0, -8.0)},
		{"pos": Vector3(-5.0, 1360.0, -14.0)},
		# 3 mid-zone — on ledges and near crevasses.
		{"pos": Vector3(10.0, 1440.0, -20.0)},
		{"pos": Vector3(-3.0, 1690.0, -30.0)},
		{"pos": Vector3(6.0, 1775.0, -35.0)},
		# 3 near the top — escalating pressure.
		{"pos": Vector3(-2.0, 2000.0, -43.0)},
		{"pos": Vector3(12.0, 2080.0, -47.0)},
		{"pos": Vector3(5.0, 2150.0, -51.0)},
	]

	for placement in titan_placements:
		var titan: Node3D = _abnormal_packed.instantiate()
		titan.position = placement["pos"]
		_enemy_container.add_child(titan)


# ---------------------------------------------------------------------------
# Supply Caches (4 total — long zone needs more supplies)
# ---------------------------------------------------------------------------

func _build_supply_caches() -> void:
	# Cache 1: Gas cache early — player may be low from Zone 2.
	var cache_1 := SupplyCache.new()
	cache_1.name = "GasCache_Early"
	cache_1.restore_gas = true
	cache_1.position = Vector3(4.0, 1360.0, -15.0)
	_supply_container.add_child(cache_1)

	# Cache 2: Blade cache mid-zone.
	var cache_2 := SupplyCache.new()
	cache_2.name = "BladeCache_Mid"
	cache_2.restore_blades = true
	cache_2.position = Vector3(-4.0, 1690.0, -31.0)
	_supply_container.add_child(cache_2)

	# Cache 3: Bandage before the hardest section (sections 4-5).
	var cache_3 := SupplyCache.new()
	cache_3.name = "BandageCache_Hard"
	cache_3.restore_health = true
	cache_3.position = Vector3(0.0, 2000.0, -44.0)
	_supply_container.add_child(cache_3)

	# Cache 4: Gas cache near the top — last resupply before Zone 4.
	var cache_4 := SupplyCache.new()
	cache_4.name = "GasCache_Top"
	cache_4.restore_gas = true
	cache_4.position = Vector3(8.0, 2150.0, -50.0)
	_supply_container.add_child(cache_4)


# ---------------------------------------------------------------------------
# Decorations — icicles, ice formations
# ---------------------------------------------------------------------------

func _build_decorations() -> void:
	# Icicle formations hanging from overhangs (decorative only).
	var icicle_positions: Array[Dictionary] = [
		# Near frozen waterfalls and wall overhangs.
		{"pos": Vector3(-8.0, 1420.0, -17.0), "count": 5},
		{"pos": Vector3(15.0, 1560.0, -24.0), "count": 4},
		{"pos": Vector3(-6.0, 1710.0, -33.0), "count": 6},
		{"pos": Vector3(10.0, 1800.0, -38.0), "count": 3},
		{"pos": Vector3(-10.0, 1910.0, -41.0), "count": 5},
		{"pos": Vector3(18.0, 2060.0, -48.0), "count": 4},
		{"pos": Vector3(0.0, 2170.0, -52.0), "count": 5},
	]

	for cluster in icicle_positions:
		var base_pos: Vector3 = cluster["pos"]
		var count: int = cluster["count"]
		_create_icicle_cluster(base_pos, count)

	# Large ice boulders scattered on ledges.
	var boulder_positions: Array[Vector3] = [
		Vector3(8.0, 1360.0, -14.0),
		Vector3(-5.0, 1690.0, -30.0),
		Vector3(4.0, 2000.0, -43.0),
		Vector3(12.0, 2080.0, -48.0),
	]

	for pos in boulder_positions:
		var boulder := _create_ice_boulder(pos)
		_decoration_container.add_child(boulder)


func _create_icicle_cluster(base_pos: Vector3, count: int) -> void:
	for i in range(count):
		var icicle := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		var icicle_height: float = randf_range(1.0, 4.0)
		cylinder.top_radius = 0.02
		cylinder.bottom_radius = randf_range(0.08, 0.2)
		cylinder.height = icicle_height
		icicle.mesh = cylinder

		# Position with slight spread.
		icicle.position = base_pos + Vector3(
			randf_range(-2.0, 2.0),
			-icicle_height * 0.5,
			randf_range(-1.0, 1.0)
		)
		# Point downward — default CylinderMesh points up, rotate 180.
		icicle.rotation_degrees.z = 180.0

		var mat := StandardMaterial3D.new()
		mat.albedo_color = ICICLE_COLOR
		mat.roughness = 0.1
		mat.metallic = 0.05
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.85
		icicle.set_surface_override_material(0, mat)

		icicle.name = "Icicle_%d" % i
		_decoration_container.add_child(icicle)


func _create_ice_boulder(pos: Vector3) -> MeshInstance3D:
	var boulder := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	var radius: float = randf_range(0.8, 2.0)
	sphere.radius = radius
	sphere.height = radius * 2.0
	boulder.mesh = sphere
	boulder.position = pos + Vector3(0.0, radius, 0.0)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = ICE_WHITE_COLOR
	mat.roughness = 0.2
	mat.metallic = 0.05
	boulder.set_surface_override_material(0, mat)

	boulder.name = "IceBoulder"
	return boulder


# ---------------------------------------------------------------------------
# Zone Boundary Marker (y = 2200) — ice gives way to dark exposed rock
# ---------------------------------------------------------------------------

func _build_zone_boundary_marker() -> void:
	var marker_pos := Vector3(3.0, ZONE_TOP, -54.0)

	# Left pillar — dark rock (the ice is ending).
	var left_pillar := _create_terrain_box(
		Vector3(0.8, 5.0, 0.8),
		marker_pos + Vector3(-3.0, 2.5, 0.0),
		BOUNDARY_ROCK_COLOR
	)
	left_pillar.name = "BoundaryPillarLeft"
	_decoration_container.add_child(left_pillar)

	# Right pillar — dark rock.
	var right_pillar := _create_terrain_box(
		Vector3(0.8, 5.0, 0.8),
		marker_pos + Vector3(3.0, 2.5, 0.0),
		BOUNDARY_ROCK_COLOR
	)
	right_pillar.name = "BoundaryPillarRight"
	_decoration_container.add_child(right_pillar)

	# Crossbeam — dark rock.
	var crossbeam := _create_terrain_box(
		Vector3(8.0, 0.6, 0.6),
		marker_pos + Vector3(0.0, 5.3, 0.0),
		BOUNDARY_ROCK_COLOR
	)
	crossbeam.name = "BoundaryCrossbeam"
	_decoration_container.add_child(crossbeam)

	# Visual color shift: small patch of dark rock behind the boundary
	# to signal the transition away from ice.
	var dark_rock_patch := _create_terrain_box(
		Vector3(20.0, 2.0, 10.0),
		marker_pos + Vector3(0.0, -1.0, -5.0),
		BOUNDARY_ROCK_COLOR
	)
	dark_rock_patch.name = "DarkRockTransition"
	_terrain_container.add_child(dark_rock_patch)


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
