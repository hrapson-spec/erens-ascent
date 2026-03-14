class_name RiflePickup
extends Area3D
## Dropped by dead Marleyans. The player can walk over it to pick up a rifle.
##
## Disappears after 30 seconds if not collected. Emits a signal when the
## player enters the pickup area so external systems can handle equipping.

## Emitted when the player enters the pickup area.
signal rifle_available(pickup_node: RiflePickup)
## Emitted when the pickup is collected.
signal rifle_collected(pickup_node: RiflePickup)

## Time in seconds before the pickup despawns.
const DESPAWN_TIME: float = 30.0

## Whether this pickup has been collected.
var _collected: bool = false
## Despawn timer.
var _despawn_timer: float = 0.0


func _ready() -> void:
	# Set collision: pickup on layer 6 (anchor_points — reused for pickups),
	# detect player on layer 1.
	collision_layer = 0
	collision_mask = 1  # Detect player.
	monitoring = true
	monitorable = false

	body_entered.connect(_on_body_entered)

	# Build visual if no children present (runtime-spawned pickup).
	if get_child_count() == 0 or not _has_collision_child():
		_build_visual()


func _has_collision_child() -> bool:
	for child: Node in get_children():
		if child is CollisionShape3D:
			return true
	return false


func _process(delta: float) -> void:
	if _collected:
		return

	_despawn_timer += delta
	if _despawn_timer >= DESPAWN_TIME:
		queue_free()

	# Slow rotation for visibility.
	rotate_y(delta * 2.0)


## Build a simple box mesh that looks vaguely like a rifle.
func _build_visual() -> void:
	# Collision shape.
	var col: CollisionShape3D = CollisionShape3D.new()
	var box_shape: BoxShape3D = BoxShape3D.new()
	box_shape.size = Vector3(0.3, 0.2, 1.0)
	col.shape = box_shape
	add_child(col)

	# Visual mesh — elongated box.
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	var box_mesh: BoxMesh = BoxMesh.new()
	box_mesh.size = Vector3(0.15, 0.12, 0.9)  # Gun-like proportions.
	mesh_instance.mesh = box_mesh

	# Dark material.
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.2, 0.22, 1.0)
	mat.metallic = 0.6
	mat.roughness = 0.4
	mesh_instance.material_override = mat

	add_child(mesh_instance)

	# Barrel — smaller box offset forward.
	var barrel: MeshInstance3D = MeshInstance3D.new()
	var barrel_mesh: BoxMesh = BoxMesh.new()
	barrel_mesh.size = Vector3(0.06, 0.06, 0.4)
	barrel.mesh = barrel_mesh
	barrel.position = Vector3(0.0, 0.02, -0.6)
	barrel.material_override = mat
	add_child(barrel)


func _on_body_entered(body: Node3D) -> void:
	if _collected:
		return
	if body.is_in_group("player"):
		rifle_available.emit(self)


## Call this to mark the pickup as collected and remove it.
func collect() -> void:
	if _collected:
		return
	_collected = true
	rifle_collected.emit(self)
	queue_free()
