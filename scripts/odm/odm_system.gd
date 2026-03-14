class_name ODMSystem
extends Node3D
## Omni-Directional Mobility Gear system. Handles grapple firing, cable
## physics, gas management, and camera effects during ODM flight.
##
## Attached as a child of the Player CharacterBody3D. Expects sibling nodes:
##   - SpringArm3D/Camera3D/GrappleRay  (RayCast3D targeting layer 6)
##   - GrappleLine                       (MeshInstance3D for cable visual)

# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal grapple_attached(anchor_position: Vector3)
signal grapple_detached()
signal gas_changed(current: float, max_gas: float)
signal gas_depleted()

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

const GRAPPLE_SPEED: float       = 15.0  ## m/s pull speed toward anchor
const LATERAL_SPEED: float       = 8.0   ## m/s WASD redirection while grappled
const MAX_GAS: float             = 30.0  ## seconds of total flight time
const GAS_DRAIN_RATE: float      = 1.0   ## gas units per second while grappled
const DETACH_DISTANCE: float     = 1.5   ## auto-detach when this close to anchor
const CAMERA_SPRING_NORMAL: float = 2.5
const CAMERA_SPRING_ODM: float   = 4.0
const CAMERA_FOV_NORMAL: float   = 70.0
const CAMERA_FOV_ODM: float      = 85.0
const CAMERA_LERP_WEIGHT: float  = 0.1

# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

var _player: CharacterBody3D
var _spring_arm: SpringArm3D
var _camera: Camera3D
var _grapple_ray: RayCast3D
var _grapple_line: MeshInstance3D

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

var gas: float = MAX_GAS
var is_grappled: bool = false
var anchor_position: Vector3 = Vector3.ZERO

## Cached ImmediateMesh for the cable visual.
var _cable_mesh: ImmediateMesh

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	assert(_player != null, "ODMSystem must be a child of a CharacterBody3D")

	_spring_arm = _player.get_node("SpringArm3D") as SpringArm3D
	_camera = _player.get_node("SpringArm3D/Camera3D") as Camera3D
	_grapple_ray = _player.get_node("SpringArm3D/Camera3D/GrappleRay") as RayCast3D
	_grapple_line = _player.get_node("GrappleLine") as MeshInstance3D

	# Set up the ImmediateMesh for the cable line.
	_cable_mesh = ImmediateMesh.new()
	_grapple_line.mesh = _cable_mesh
	_grapple_line.visible = false

	# Ensure the grapple ray is enabled.
	_grapple_ray.enabled = true

	gas = MAX_GAS


func _physics_process(delta: float) -> void:
	_update_target_indicator()

	if is_grappled:
		_drain_gas(delta)
		_update_cable_visual()
		_update_camera_odm(delta)
	else:
		_update_camera_normal(delta)


# ---------------------------------------------------------------------------
# Public API — called by PlayerController
# ---------------------------------------------------------------------------

## Returns true if the grapple ray is hitting a valid anchor point.
func has_valid_target() -> bool:
	if not _grapple_ray.is_colliding():
		return false
	var collider := _grapple_ray.get_collider()
	return collider is StaticBody3D and collider.has_method("is_anchor")


## Attempt to fire the grapple. Returns true if successfully attached.
func try_attach() -> bool:
	if is_grappled:
		return false
	if gas <= 0.0:
		return false
	if not has_valid_target():
		return false

	anchor_position = _grapple_ray.get_collision_point()
	is_grappled = true
	_grapple_line.visible = true

	grapple_attached.emit(anchor_position)
	return true


## Detach the grapple cable.
func detach() -> void:
	if not is_grappled:
		return
	is_grappled = false
	_grapple_line.visible = false
	_cable_mesh.clear_surfaces()

	grapple_detached.emit()


## Process ODM flight movement. Called by PlayerController during ODM_FLIGHT.
## Returns the velocity to apply to the CharacterBody3D.
func compute_odm_velocity(_delta: float) -> Vector3:
	if not is_grappled:
		return Vector3.ZERO

	# --- Pull toward anchor ---
	var to_anchor := (anchor_position - _player.global_position).normalized()
	var pull_velocity := to_anchor * GRAPPLE_SPEED

	# --- Lateral redirection from WASD ---
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_axis("move_left", "move_right")
	input_dir.y = Input.get_axis("move_forward", "move_back")

	var lateral := Vector3.ZERO
	if input_dir.length_squared() > 0.01:
		lateral = (_player.transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
		lateral *= LATERAL_SPEED

	var final_velocity := pull_velocity + lateral

	# --- Auto-detach when close enough to anchor ---
	var distance_to_anchor := _player.global_position.distance_to(anchor_position)
	if distance_to_anchor < DETACH_DISTANCE:
		detach()

	return final_velocity


## Refill gas to maximum (called when player hits a supply cache).
func refill_gas() -> void:
	gas = MAX_GAS
	gas_changed.emit(gas, MAX_GAS)


# ---------------------------------------------------------------------------
# Internal
# ---------------------------------------------------------------------------

func _drain_gas(delta: float) -> void:
	gas -= GAS_DRAIN_RATE * delta
	gas = maxf(gas, 0.0)
	gas_changed.emit(gas, MAX_GAS)

	if gas <= 0.0:
		detach()
		gas_depleted.emit()


func _update_cable_visual() -> void:
	_cable_mesh.clear_surfaces()
	if not is_grappled:
		return

	# Cable origin: player hip area (approximate).
	var hip_position := _player.global_position + Vector3(0.0, 0.7, 0.0)
	# Convert both positions to local space of the GrappleLine node.
	var local_start := _grapple_line.to_local(hip_position)
	var local_end := _grapple_line.to_local(anchor_position)

	_cable_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_cable_mesh.surface_add_vertex(local_start)
	_cable_mesh.surface_add_vertex(local_end)
	_cable_mesh.surface_end()


func _update_target_indicator() -> void:
	# Update the player controller's has_grapple_target flag.
	var controller := _player as PlayerController
	if controller:
		controller.has_grapple_target = has_valid_target()


func _update_camera_odm(_delta: float) -> void:
	# Lerp spring arm and FOV toward ODM values.
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, CAMERA_SPRING_ODM, CAMERA_LERP_WEIGHT)
	_camera.fov = lerpf(_camera.fov, CAMERA_FOV_ODM, CAMERA_LERP_WEIGHT)


func _update_camera_normal(_delta: float) -> void:
	# Lerp spring arm and FOV back toward normal values.
	_spring_arm.spring_length = lerpf(_spring_arm.spring_length, CAMERA_SPRING_NORMAL, CAMERA_LERP_WEIGHT)
	_camera.fov = lerpf(_camera.fov, CAMERA_FOV_NORMAL, CAMERA_LERP_WEIGHT)
