class_name SupplyCache
extends StaticBody3D
## Interactable supply crate placed on ledges throughout the mountain.
##
## When the player enters the trigger area, resources are restored based
## on the exported configuration. Each cache is single-use and disappears
## after collection.

# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal collected(cache: SupplyCache)

# ---------------------------------------------------------------------------
# Exports
# ---------------------------------------------------------------------------

## Number of blade pairs to restore (0 = none). BladeSystem.resupply() adds 2.
@export var restore_blades: bool = false

## Whether to fully refill ODM gas.
@export var restore_gas: bool = false

## Whether to heal 1 HP via bandage.
@export var restore_health: bool = false

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

var _collected: bool = false

# ---------------------------------------------------------------------------
# Child references (built in _ready)
# ---------------------------------------------------------------------------

var _trigger_area: Area3D
var _mesh: MeshInstance3D
var _glow_light: OmniLight3D


func _ready() -> void:
	# Set collision layer to terrain (layer 2) so the crate is solid.
	collision_layer = 2
	collision_mask = 0

	_build_visual()
	_build_trigger()


# ---------------------------------------------------------------------------
# Visual construction
# ---------------------------------------------------------------------------

func _build_visual() -> void:
	# Crate mesh — a small box.
	_mesh = MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.8, 0.6, 0.8)
	_mesh.mesh = box_mesh
	_mesh.position.y = 0.3

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.32, 0.18, 1.0)  # Wooden crate color
	mat.roughness = 0.85
	_mesh.set_surface_override_material(0, mat)
	add_child(_mesh)

	# Collision for the solid crate body.
	var col := CollisionShape3D.new()
	var col_shape := BoxShape3D.new()
	col_shape.size = Vector3(0.8, 0.6, 0.8)
	col.shape = col_shape
	col.position.y = 0.3
	add_child(col)

	# Faint glow light.
	_glow_light = OmniLight3D.new()
	_glow_light.position.y = 0.6
	_glow_light.light_energy = 0.5
	_glow_light.omni_range = 3.0

	# Color based on cache type.
	if restore_health:
		_glow_light.light_color = Color(0.2, 0.8, 0.3)  # Green for health
	elif restore_gas:
		_glow_light.light_color = Color(0.3, 0.7, 0.9)  # Cyan for gas
	else:
		_glow_light.light_color = Color(0.9, 0.7, 0.3)  # Gold for blades

	add_child(_glow_light)


func _build_trigger() -> void:
	# Area3D trigger zone — slightly larger than the crate.
	_trigger_area = Area3D.new()
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = 1  # Player layer
	_trigger_area.monitoring = true

	var trigger_col := CollisionShape3D.new()
	var trigger_shape := SphereShape3D.new()
	trigger_shape.radius = 1.5
	trigger_col.shape = trigger_shape
	trigger_col.position.y = 0.3
	_trigger_area.add_child(trigger_col)

	_trigger_area.body_entered.connect(_on_body_entered)
	add_child(_trigger_area)


# ---------------------------------------------------------------------------
# Collection logic
# ---------------------------------------------------------------------------

func _on_body_entered(body: Node3D) -> void:
	if _collected:
		return
	if not body.is_in_group("player"):
		return

	_collected = true
	_apply_resources(body)
	collected.emit(self)

	# Fade out and free.
	# Disable trigger immediately so it can't be collected again.
	_trigger_area.set_deferred("monitoring", false)

	var tween := create_tween()
	# Fade out the mesh via material transparency.
	var mat: StandardMaterial3D = _mesh.get_surface_override_material(0)
	if mat:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tween.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tween.parallel().tween_property(_glow_light, "light_energy", 0.0, 0.5)
	tween.tween_callback(queue_free)


func _apply_resources(player: Node3D) -> void:
	# Systems may live on the player node or on the MountainLevel node.
	var level := get_tree().get_first_node_in_group("mountain_level")

	# Restore blades.
	if restore_blades:
		var blade_sys: Node = _find_system(player, level, "BladeSystem")
		if blade_sys and blade_sys.has_method("resupply"):
			blade_sys.resupply()

	# Restore gas.
	if restore_gas:
		# ODMSystem lives on the player.
		var odm_sys := player.get_node_or_null("ODMSystem")
		if odm_sys and odm_sys.has_method("refill_gas"):
			odm_sys.refill_gas()

	# Restore health.
	if restore_health:
		var health_sys: Node = _find_system(player, level, "HealthSystem")
		if health_sys and health_sys.has_method("apply_bandage"):
			health_sys.apply_bandage()


## Look for a named node on the player first, then on the level scene.
func _find_system(player: Node, level: Node, system_name: String) -> Node:
	if player:
		var node := player.get_node_or_null(system_name)
		if node:
			return node
	if level:
		var node := level.get_node_or_null(system_name)
		if node:
			return node
	return null
