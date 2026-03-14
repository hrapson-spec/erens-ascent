class_name WindSystem
extends Node3D
## Lateral wind force applied to the player during the Zone 4 blizzard.
##
## Wind direction drifts slowly (randomises over 5–10 seconds) and pushes
## the player sideways at a constant strength. Also drains additional stamina
## while active.

# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal wind_changed(direction: Vector3, strength: float)

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

## Push force applied to the player (m/s).
const WIND_STRENGTH: float = 2.0

## Extra stamina drain per second while wind is active.
const WIND_STAMINA_DRAIN: float = 0.5

## Time range (seconds) between wind direction changes.
const DIRECTION_CHANGE_MIN: float = 5.0
const DIRECTION_CHANGE_MAX: float = 10.0

## How quickly the wind direction interpolates toward the new target (weight per second).
const DIRECTION_LERP_SPEED: float = 0.4

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

## Current normalised wind direction on the XZ plane.
var wind_direction: Vector3 = Vector3.ZERO

## Current wind strength (0 when inactive).
var wind_strength: float = 0.0

## Whether the wind system is actively blowing.
var _active: bool = false

## Target direction that wind_direction is lerping toward.
var _target_direction: Vector3 = Vector3.ZERO

## Timer until the next direction randomisation.
var _direction_timer: float = 0.0

## Reference to the player CharacterBody3D — set via register_player().
var _player: CharacterBody3D = null


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	set_process(false)  # Inactive until Zone 4.
	_pick_new_direction()
	# Connect to ZoneManager.
	call_deferred("_connect_zone_manager")


func _process(delta: float) -> void:
	if not _active:
		return

	# Slowly rotate toward the target direction.
	wind_direction = wind_direction.lerp(_target_direction, DIRECTION_LERP_SPEED * delta).normalized()
	wind_strength = WIND_STRENGTH

	# Count down to the next direction change.
	_direction_timer -= delta
	if _direction_timer <= 0.0:
		_pick_new_direction()

	# Apply lateral push to the player.
	_apply_wind_to_player(delta)

	# Apply additional stamina drain.
	_apply_stamina_drain(delta)

	wind_changed.emit(wind_direction, wind_strength)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Register the player so the wind system can push them.
func register_player(player: CharacterBody3D) -> void:
	_player = player


## Activate the wind (called when entering Zone 4).
func activate() -> void:
	_active = true
	wind_strength = WIND_STRENGTH
	set_process(true)
	_pick_new_direction()


## Deactivate the wind (called when leaving Zone 4).
func deactivate() -> void:
	_active = false
	wind_strength = 0.0
	wind_direction = Vector3.ZERO
	set_process(false)
	wind_changed.emit(Vector3.ZERO, 0.0)


## Returns true if wind is currently active.
func is_active() -> bool:
	return _active


# ---------------------------------------------------------------------------
# Signal connections
# ---------------------------------------------------------------------------

func _connect_zone_manager() -> void:
	var zone_mgr := get_node_or_null("/root/ZoneManager")
	if zone_mgr:
		zone_mgr.zone_changed.connect(_on_zone_changed)


func _on_zone_changed(zone_number: int) -> void:
	if zone_number == 4:
		activate()
	else:
		deactivate()


# ---------------------------------------------------------------------------
# Internal
# ---------------------------------------------------------------------------

## Pick a new random direction on the XZ plane and reset the timer.
func _pick_new_direction() -> void:
	var angle: float = randf() * TAU
	_target_direction = Vector3(cos(angle), 0.0, sin(angle)).normalized()
	_direction_timer = randf_range(DIRECTION_CHANGE_MIN, DIRECTION_CHANGE_MAX)


## Push the player laterally. The player controller should read velocity
## modifications from the CharacterBody3D.
func _apply_wind_to_player(_delta: float) -> void:
	if _player == null:
		return
	if not is_instance_valid(_player):
		return

	# Add wind velocity to the player's current velocity.
	_player.velocity += wind_direction * wind_strength * _delta


## Drain additional stamina while in the wind.
func _apply_stamina_drain(delta: float) -> void:
	var stamina_mgr := get_node_or_null("/root/StaminaManager") as StaminaManager
	if stamina_mgr == null:
		return
	# Only drain if the player is climbing (stamina only matters while climbing).
	if stamina_mgr.current_stamina > 0.0:
		stamina_mgr.current_stamina = maxf(
			stamina_mgr.current_stamina - WIND_STAMINA_DRAIN * delta, 0.0
		)
		stamina_mgr.stamina_changed.emit(stamina_mgr.current_stamina, StaminaManager.MAX_STAMINA)
		if stamina_mgr.current_stamina <= 0.0:
			stamina_mgr.stamina_depleted.emit()
