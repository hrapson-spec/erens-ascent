extends Node3D
## Zone 4 — Death Zone (2200–3200 m altitude).
##
## The harshest climbing zone. Bare dark rock, near-vertical cliff faces,
## narrow chimneys, and exposed ridgelines with no cover. The threat is
## entirely human — Marleyan squads with artillery support and solo snipers
## positioned to punish exposed climbing. No titans at this altitude.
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
const MARLEYAN_SCOUT_SCENE: String = "res://scenes/enemies/marleyans/marleyan_scout.tscn"

## Zone dimensions.
const ZONE_BASE: float = 2200.0    # Lower altitude boundary
const ZONE_TOP: float = 3200.0     # Upper altitude boundary
const ZONE_HEIGHT: float = 1000.0  # Total vertical climb
const WALL_WIDTH: float = 28.0     # Width of each wall section (X axis)
const WALL_DEPTH: float = 2.5      # Thickness of walls (Z axis)

## Colors — dark, harsh, exposed rock.
const ROCK_COLOR := Color(0.22, 0.20, 0.19, 1.0)         # Dark charcoal
const ROCK_DARK_COLOR := Color(0.15, 0.14, 0.13, 1.0)    # Near-black rock
const LEDGE_COLOR := Color(0.25, 0.23, 0.21, 1.0)        # Slightly lighter
const SCREE_COLOR := Color(0.30, 0.27, 0.25, 1.0)        # Loose debris
const CHIMNEY_COLOR := Color(0.18, 0.17, 0.16, 1.0)      # Deep shadow
const RIDGELINE_COLOR := Color(0.28, 0.26, 0.24, 1.0)    # Exposed ridge

# ---------------------------------------------------------------------------
# Preloaded resources
# ---------------------------------------------------------------------------

var _anchor_packed: PackedScene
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

## Each wall section: {base_y, height, x_offset, z_offset, rotation_y, width}
## Long, exposed faces with minimal shelter. Chimneys offer alternative routes.
var _wall_sections: Array[Dictionary] = [
	# Section 0: Transition from Zone 3 — steep ramp up
	{"base_y": ZONE_BASE + 10.0, "height": 180.0, "x_offset": 0.0, "z_offset": -14.0, "rot_y": 0.0, "width": WALL_WIDTH},
	# Section 1: First exposed face — long and sheer
	{"base_y": ZONE_BASE + 200.0, "height": 200.0, "x_offset": 8.0, "z_offset": -22.0, "rot_y": 10.0, "width": 26.0},
	# Section 2: Chimney route (left) — narrow, more grip points, sheltered
	{"base_y": ZONE_BASE + 400.0, "height": 180.0, "x_offset": -10.0, "z_offset": -30.0, "rot_y": -5.0, "width": 8.0},
	# Section 3: Exposed ridgeline (right) — wide but sparse grips, artillery danger
	{"base_y": ZONE_BASE + 400.0, "height": 180.0, "x_offset": 15.0, "z_offset": -28.0, "rot_y": 8.0, "width": 24.0},
	# Section 4: Second chimney — tight squeeze past squad 2
	{"base_y": ZONE_BASE + 600.0, "height": 200.0, "x_offset": -5.0, "z_offset": -38.0, "rot_y": -8.0, "width": 7.0},
	# Section 5: Final exposed push — near-vertical, heaviest fire
	{"base_y": ZONE_BASE + 800.0, "height": 200.0, "x_offset": 5.0, "z_offset": -44.0, "rot_y": 0.0, "width": WALL_WIDTH},
]

## Chimney data — vertical gaps between rock formations, 2-3 m wide.
## Each chimney has a left wall and right wall flanking the gap.
var _chimneys: Array[Dictionary] = [
	# Chimney 1: Between sections 0 and 2, sheltered route past first squad
	{
		"base_y": ZONE_BASE + 380.0, "height": 200.0,
		"center_x": -10.0, "center_z": -30.0,
		"gap_width": 2.5, "wall_thickness": 3.0,
	},
	# Chimney 2: Mid-zone, bypass for squad 2 artillery
	{
		"base_y": ZONE_BASE + 580.0, "height": 220.0,
		"center_x": -5.0, "center_z": -38.0,
		"gap_width": 3.0, "wall_thickness": 3.5,
	},
]

## Ledge definitions — very narrow and sparse at this altitude.
var _ledges: Array[Dictionary] = [
	# Transition platform from Zone 3
	{"y": ZONE_BASE, "x_offset": 0.0, "z_offset": -10.0, "size_x": 14.0, "size_z": 8.0},
	# Small rest ledge after first wall section
	{"y": ZONE_BASE + 195.0, "x_offset": 5.0, "z_offset": -18.0, "size_x": 6.0, "size_z": 3.0},
	# Ledge at chimney 1 entrance
	{"y": ZONE_BASE + 395.0, "x_offset": -6.0, "z_offset": -28.0, "size_x": 5.0, "size_z": 3.0},
	# Narrow ridge ledge (exposed path)
	{"y": ZONE_BASE + 450.0, "x_offset": 15.0, "z_offset": -26.0, "size_x": 4.0, "size_z": 2.5},
	# Ledge at chimney 2 entrance
	{"y": ZONE_BASE + 595.0, "x_offset": -3.0, "z_offset": -36.0, "size_x": 5.0, "size_z": 3.0},
	# Small rest before final push
	{"y": ZONE_BASE + 790.0, "x_offset": 3.0, "z_offset": -42.0, "size_x": 5.0, "size_z": 3.0},
	# Zone 5 transition platform at y=3200
	{"y": ZONE_TOP, "x_offset": 5.0, "z_offset": -48.0, "size_x": 16.0, "size_z": 10.0},
]

## Ridgeline definitions — exposed rock spines with no cover.
var _ridgelines: Array[Dictionary] = [
	# Ridgeline above section 1, squad 1 position
	{"base_y": ZONE_BASE + 380.0, "length": 20.0, "x_offset": 10.0, "z_offset": -24.0, "rot_y": 12.0},
	# Ridgeline above section 3, exposed crossing
	{"base_y": ZONE_BASE + 560.0, "length": 15.0, "x_offset": 12.0, "z_offset": -32.0, "rot_y": -5.0},
	# Final ridgeline before zone boundary, squad 2 overlooks
	{"base_y": ZONE_BASE + 780.0, "length": 18.0, "x_offset": 8.0, "z_offset": -40.0, "rot_y": 0.0},
]


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	# Load packed scenes.
	_anchor_packed = load(ANCHOR_SCENE) as PackedScene
	_scout_packed = load(MARLEYAN_SCOUT_SCENE) as PackedScene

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
	_build_chimneys()
	_build_ridgelines()
	_build_ledges()
	_build_anchor_points()
	_build_enemies()
	_build_supply_caches()
	_build_decorations()
	_build_zone_boundary_marker()


# ---------------------------------------------------------------------------
# Transition Platform (y=2200)
# ---------------------------------------------------------------------------

func _build_transition_platform() -> void:
	var platform := _create_terrain_box(
		Vector3(14.0, 1.5, 8.0),
		Vector3(0.0, ZONE_BASE - 0.75, -10.0),
		ROCK_COLOR
	)
	platform.name = "TransitionPlatform"
	_terrain_container.add_child(platform)

	# A small ramp leading toward the first wall.
	var ramp := _create_terrain_box(
		Vector3(6.0, 0.5, 5.0),
		Vector3(0.0, ZONE_BASE + 2.0, -13.0),
		ROCK_DARK_COLOR
	)
	ramp.name = "Ramp"
	ramp.rotation_degrees.x = -25.0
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
		# Chimneys (sections 2 and 4) get denser grips; exposed routes get sparse grips.
		var is_chimney: bool = (i == 2 or i == 4)
		var is_exposed: bool = (i == 3 or i == 5)
		_generate_grip_points_for_wall(section, is_chimney, is_exposed)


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

	# Add protruding rock features — fewer and darker than lower zones.
	var num_features: int = randi_range(2, 4)
	for f in range(num_features):
		var feature_y: float = base_y + randf_range(15.0, height - 15.0)
		var feature_x: float = x_off + randf_range(-width * 0.4, width * 0.4)
		var feature_z: float = z_off + WALL_DEPTH * 0.5 + randf_range(0.3, 1.2)

		var feature := _create_terrain_box(
			Vector3(randf_range(1.0, 3.0), randf_range(0.8, 2.5), randf_range(0.4, 1.2)),
			Vector3(feature_x, feature_y, feature_z),
			ROCK_DARK_COLOR
		)
		feature.name = "RockFeature_%d" % f
		feature.rotation_degrees.y = rot_y + randf_range(-20.0, 20.0)
		wall_root.add_child(feature)

	return wall_root


# ---------------------------------------------------------------------------
# Chimneys — narrow vertical gaps between rock walls
# ---------------------------------------------------------------------------

func _build_chimneys() -> void:
	for i in range(_chimneys.size()):
		var chimney: Dictionary = _chimneys[i]
		var chimney_node := _create_chimney(chimney, i)
		chimney_node.name = "Chimney_%d" % i
		_terrain_container.add_child(chimney_node)


func _create_chimney(chimney: Dictionary, _index: int) -> Node3D:
	var root := Node3D.new()

	var base_y: float = chimney["base_y"]
	var height: float = chimney["height"]
	var cx: float = chimney["center_x"]
	var cz: float = chimney["center_z"]
	var gap: float = chimney["gap_width"]
	var thickness: float = chimney["wall_thickness"]

	# Left wall of chimney.
	var left_wall := _create_terrain_box(
		Vector3(thickness, height, WALL_DEPTH + 1.0),
		Vector3(cx - gap * 0.5 - thickness * 0.5, base_y + height * 0.5, cz),
		CHIMNEY_COLOR
	)
	left_wall.name = "ChimneyLeftWall"
	root.add_child(left_wall)

	# Right wall of chimney.
	var right_wall := _create_terrain_box(
		Vector3(thickness, height, WALL_DEPTH + 1.0),
		Vector3(cx + gap * 0.5 + thickness * 0.5, base_y + height * 0.5, cz),
		CHIMNEY_COLOR
	)
	right_wall.name = "ChimneyRightWall"
	root.add_child(right_wall)

	# Back wall — partially closes the chimney for the confined feel.
	var back_wall := _create_terrain_box(
		Vector3(gap + thickness * 2.0, height, 1.0),
		Vector3(cx, base_y + height * 0.5, cz - WALL_DEPTH * 0.5 - 1.0),
		CHIMNEY_COLOR
	)
	back_wall.name = "ChimneyBackWall"
	root.add_child(back_wall)

	return root


# ---------------------------------------------------------------------------
# Ridgelines — exposed rock spines
# ---------------------------------------------------------------------------

func _build_ridgelines() -> void:
	for i in range(_ridgelines.size()):
		var ridge: Dictionary = _ridgelines[i]
		var ridge_node := _create_ridgeline(ridge, i)
		ridge_node.name = "Ridgeline_%d" % i
		_terrain_container.add_child(ridge_node)


func _create_ridgeline(ridge: Dictionary, _index: int) -> Node3D:
	var root := Node3D.new()

	var base_y: float = ridge["base_y"]
	var length: float = ridge["length"]
	var x_off: float = ridge["x_offset"]
	var z_off: float = ridge["z_offset"]
	var rot_y: float = ridge["rot_y"]

	# Spine — narrow, tall ridge of rock.
	var spine := _create_terrain_box(
		Vector3(length, 3.0, 1.5),
		Vector3(x_off, base_y + 1.5, z_off),
		RIDGELINE_COLOR
	)
	spine.rotation_degrees.y = rot_y
	spine.name = "RidgeSpine"
	root.add_child(spine)

	# A few jagged teeth along the ridge for visual variety.
	var num_teeth: int = randi_range(3, 5)
	for t in range(num_teeth):
		var tooth_x: float = x_off + randf_range(-length * 0.4, length * 0.4)
		var tooth_height: float = randf_range(1.5, 4.0)
		var tooth := _create_terrain_box(
			Vector3(randf_range(0.6, 1.5), tooth_height, randf_range(0.5, 1.2)),
			Vector3(tooth_x, base_y + 3.0 + tooth_height * 0.5, z_off + randf_range(-0.5, 0.5)),
			ROCK_DARK_COLOR
		)
		tooth.name = "RidgeTooth_%d" % t
		root.add_child(tooth)

	return root


# ---------------------------------------------------------------------------
# Grip Points
# ---------------------------------------------------------------------------

func _generate_grip_points_for_wall(section: Dictionary, is_chimney: bool, is_exposed: bool) -> void:
	var height: float = section["height"]
	var width: float = section["width"]
	var base_y: float = section["base_y"]
	var x_off: float = section["x_offset"]
	var z_off: float = section["z_offset"]
	var rot_y: float = section["rot_y"]

	# Determine grip density — SPARSER than any previous zone.
	# Chimneys are denser (sheltered but slow), exposed routes are very sparse.
	var grip_count: int
	if is_chimney:
		grip_count = 22  # Denser in chimneys — sheltered climbing
	elif is_exposed:
		grip_count = 10  # Very sparse — forces ODM use
	else:
		grip_count = 16  # Normal for Death Zone (still sparse overall)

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
		push_warning("Zone4: Could not load anchor scene")
		return

	# Generate anchors along each wall section — fewer than Zone 3.
	for section in _wall_sections:
		var height: float = section["height"]
		var base_y: float = section["base_y"]
		var x_off: float = section["x_offset"]
		var z_off: float = section["z_offset"]
		var width: float = section["width"]
		var rot_y: float = section["rot_y"]
		var rot_rad: float = deg_to_rad(rot_y)

		# ~1 anchor per 8m of vertical height (sparser than lower zones).
		var num_anchors: int = int(height / 8.0)
		for a in range(num_anchors):
			var local_x: float = randf_range(-width * 0.4, width * 0.4)
			var local_y: float = base_y + (float(a) / float(num_anchors)) * height + randf_range(-3.0, 3.0)
			var local_z: float = WALL_DEPTH * 0.5 + randf_range(0.5, 2.5)

			var world_x: float = x_off + local_x * cos(rot_rad) - local_z * sin(rot_rad)
			var world_z: float = z_off + local_x * sin(rot_rad) + local_z * cos(rot_rad)

			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(world_x, local_y, world_z)
			_anchor_container.add_child(anchor)

	# Extra anchors clustered at chimney entrances.
	for chimney in _chimneys:
		var base_y: float = chimney["base_y"]
		var cx: float = chimney["center_x"]
		var cz: float = chimney["center_z"]

		# Cluster of anchors at chimney entrance and exit.
		for a in range(randi_range(4, 6)):
			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(
				cx + randf_range(-2.0, 2.0),
				base_y + randf_range(-5.0, 20.0),
				cz + randf_range(-2.0, 2.0)
			)
			_anchor_container.add_child(anchor)

		# Anchors at chimney exit (top).
		var top_y: float = base_y + chimney["height"]
		for a in range(randi_range(3, 5)):
			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(
				cx + randf_range(-2.0, 2.0),
				top_y + randf_range(-10.0, 5.0),
				cz + randf_range(-2.0, 2.0)
			)
			_anchor_container.add_child(anchor)

	# Anchors near ledges.
	for ledge in _ledges:
		var ledge_y: float = ledge["y"]
		var ledge_x: float = ledge["x_offset"]
		var ledge_z: float = ledge["z_offset"]
		var ledge_sx: float = ledge["size_x"]

		# 2-3 anchors around each ledge (fewer than lower zones).
		for a in range(randi_range(2, 3)):
			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(
				ledge_x + randf_range(-ledge_sx * 0.5, ledge_sx * 0.5),
				ledge_y + randf_range(3.0, 12.0),
				ledge_z + randf_range(-2.0, 2.0)
			)
			_anchor_container.add_child(anchor)

	# Anchors near exposed sections to enable ODM gap-bridging.
	for ridge in _ridgelines:
		var base_y: float = ridge["base_y"]
		var x_off: float = ridge["x_offset"]
		var z_off: float = ridge["z_offset"]
		var length: float = ridge["length"]

		for a in range(randi_range(3, 4)):
			var anchor: Node3D = _anchor_packed.instantiate()
			anchor.position = Vector3(
				x_off + randf_range(-length * 0.3, length * 0.3),
				base_y + randf_range(5.0, 15.0),
				z_off + randf_range(-3.0, 3.0)
			)
			_anchor_container.add_child(anchor)


# ---------------------------------------------------------------------------
# Enemies — Marleyans with Artillery (NO TITANS)
# ---------------------------------------------------------------------------

func _build_enemies() -> void:
	# --- Squad 1: 4 soldiers on ridgeline at ~2600m, controls a chokepoint ---
	var squad_1 := MarleyanSquad.new()
	squad_1.name = "MarleyanSquad_1"
	squad_1.squad_size = 4
	squad_1.marleyan_scene = _scout_packed
	squad_1.position = Vector3(10.0, ZONE_BASE + 400.0, -24.0)
	_enemy_container.add_child(squad_1)

	# --- Squad 2: 3 soldiers with artillery at ~3000m ---
	var squad_2 := MarleyanSquad.new()
	squad_2.name = "MarleyanSquad_2"
	squad_2.squad_size = 3
	squad_2.marleyan_scene = _scout_packed
	squad_2.position = Vector3(8.0, ZONE_BASE + 800.0, -40.0)
	_enemy_container.add_child(squad_2)

	# --- 3 Solo Marleyan Scouts positioned as snipers on high points ---
	var sniper_positions: Array[Dictionary] = [
		# Sniper 1: Overlooking the first wall section from a high rock
		{"pos": Vector3(18.0, ZONE_BASE + 250.0, -20.0)},
		# Sniper 2: On the ridgeline, covering the exposed path
		{"pos": Vector3(-8.0, ZONE_BASE + 550.0, -34.0)},
		# Sniper 3: High position covering the final push
		{"pos": Vector3(15.0, ZONE_BASE + 900.0, -46.0)},
	]

	for sniper_data in sniper_positions:
		var sniper: Node3D
		if _scout_packed:
			sniper = _scout_packed.instantiate()
		else:
			sniper = MarleyanBase.new()
			# Minimal collision so it works standalone.
			var col := CollisionShape3D.new()
			var capsule := CapsuleShape3D.new()
			capsule.radius = 0.3
			capsule.height = 1.8
			col.shape = capsule
			col.position.y = 0.9
			sniper.add_child(col)

			var rc := RayCast3D.new()
			rc.name = "RayCast3D"
			rc.target_position = Vector3(0.0, 0.0, -30.0)
			rc.enabled = true
			sniper.add_child(rc)

		sniper.position = sniper_data["pos"]
		# Increase detection range for snipers — they have high ground advantage.
		if sniper is MarleyanBase:
			sniper.detection_range = 50.0
			sniper.weapon_range = 40.0
		_enemy_container.add_child(sniper)


# ---------------------------------------------------------------------------
# Supply Caches
# ---------------------------------------------------------------------------

func _build_supply_caches() -> void:
	# Cache 1: Gas cache in the first chimney (critical for exposed sections ahead).
	var cache_1 := SupplyCache.new()
	cache_1.name = "GasCache_Chimney1"
	cache_1.restore_gas = true
	cache_1.position = Vector3(-10.0, ZONE_BASE + 420.0, -30.0)
	_supply_container.add_child(cache_1)

	# Cache 2: Blade cache mid-zone, on the ledge at chimney 2 entrance.
	var cache_2 := SupplyCache.new()
	cache_2.name = "BladeCache_MidZone"
	cache_2.restore_blades = true
	cache_2.position = Vector3(-2.0, ZONE_BASE + 595.0, -35.0)
	_supply_container.add_child(cache_2)

	# Cache 3: Bandage before the final exposed push to Zone 5.
	var cache_3 := SupplyCache.new()
	cache_3.name = "BandageCache_FinalPush"
	cache_3.restore_health = true
	cache_3.position = Vector3(2.0, ZONE_BASE + 790.0, -41.0)
	_supply_container.add_child(cache_3)


# ---------------------------------------------------------------------------
# Decorations — minimal, just bare rock debris and scree
# ---------------------------------------------------------------------------

func _build_decorations() -> void:
	# Scree fields — small scattered rock debris.
	var scree_areas: Array[Dictionary] = [
		# At the base transition
		{"center": Vector3(3.0, ZONE_BASE, -12.0), "count": 8, "spread": 5.0},
		# On the first rest ledge
		{"center": Vector3(5.0, ZONE_BASE + 195.0, -17.0), "count": 5, "spread": 3.0},
		# Below the ridgeline
		{"center": Vector3(10.0, ZONE_BASE + 370.0, -22.0), "count": 10, "spread": 6.0},
		# Near chimney 2 entrance
		{"center": Vector3(-3.0, ZONE_BASE + 590.0, -37.0), "count": 6, "spread": 4.0},
		# Before final push
		{"center": Vector3(5.0, ZONE_BASE + 780.0, -43.0), "count": 8, "spread": 5.0},
		# At zone boundary
		{"center": Vector3(5.0, ZONE_TOP, -47.0), "count": 7, "spread": 5.0},
	]

	for area in scree_areas:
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
			var debris := _create_decoration_box(debris_size, debris_pos, SCREE_COLOR)
			debris.name = "Scree_%d" % s
			debris.rotation_degrees = Vector3(
				randf_range(-15.0, 15.0),
				randf_range(0.0, 360.0),
				randf_range(-15.0, 15.0)
			)
			_decoration_container.add_child(debris)


# ---------------------------------------------------------------------------
# Zone Boundary Marker (y = 3200)
# ---------------------------------------------------------------------------

func _build_zone_boundary_marker() -> void:
	# The rock face levels out — marker showing transition to Zone 5 (Crater Rim).
	# Two weathered stone pillars with steam vent visual hints ahead.
	var marker_pos := Vector3(5.0, ZONE_TOP, -48.0)

	# Left pillar — dark, weathered.
	var left_pillar := _create_terrain_box(
		Vector3(1.0, 6.0, 1.0),
		marker_pos + Vector3(-4.0, 3.0, 0.0),
		ROCK_COLOR
	)
	left_pillar.name = "BoundaryPillarLeft"
	_decoration_container.add_child(left_pillar)

	# Right pillar.
	var right_pillar := _create_terrain_box(
		Vector3(1.0, 6.0, 1.0),
		marker_pos + Vector3(4.0, 3.0, 0.0),
		ROCK_COLOR
	)
	right_pillar.name = "BoundaryPillarRight"
	_decoration_container.add_child(right_pillar)

	# Crossbeam — rougher, fractured look.
	var crossbeam := _create_terrain_box(
		Vector3(10.0, 0.8, 0.8),
		marker_pos + Vector3(0.0, 6.4, 0.0),
		ROCK_DARK_COLOR
	)
	crossbeam.name = "BoundaryCrossbeam"
	_decoration_container.add_child(crossbeam)

	# Steam vent hints — small vertical columns of "steam" ahead (simple white boxes).
	# These are purely decorative, signaling Zone 5 (Crater Rim) is ahead.
	var steam_color := Color(0.85, 0.85, 0.85, 0.4)
	for v in range(3):
		var vent_x: float = marker_pos.x + randf_range(-6.0, 6.0)
		var vent_z: float = marker_pos.z - randf_range(3.0, 8.0)
		var vent_height: float = randf_range(2.0, 5.0)

		var vent_mesh := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = randf_range(0.2, 0.5)
		cylinder.bottom_radius = randf_range(0.3, 0.7)
		cylinder.height = vent_height
		vent_mesh.mesh = cylinder
		vent_mesh.position = Vector3(vent_x, ZONE_TOP + vent_height * 0.5, vent_z)

		var vent_mat := StandardMaterial3D.new()
		vent_mat.albedo_color = steam_color
		vent_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		vent_mat.roughness = 1.0
		vent_mesh.set_surface_override_material(0, vent_mat)
		vent_mesh.name = "SteamVentHint_%d" % v
		_decoration_container.add_child(vent_mesh)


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

func _create_decoration_box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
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
