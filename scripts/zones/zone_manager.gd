extends Node
## Autoload singleton that tracks the player's altitude and manages zone
## loading/unloading across the five elevation bands of Mt. Fuji.
##
## Zones are one-directional — the player cannot backtrack past a boundary.
## The current zone plus the next zone are always loaded; the previous zone
## unloads once the player is 100 m above its upper boundary.

# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal zone_changed(zone_number: int)
signal zone_loading(zone_number: int)
signal zone_loaded(zone_number: int)

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

## Number of zones on the mountain.
const ZONE_COUNT: int = 5

## Altitude thresholds defining zone boundaries (lower bound inclusive).
## Zone 1: 0–500, Zone 2: 500–1200, Zone 3: 1200–2200,
## Zone 4: 2200–3200, Zone 5: 3200–3776.
const ZONE_THRESHOLDS: Array[float] = [0.0, 500.0, 1200.0, 2200.0, 3200.0]

## Summit altitude (upper bound of Zone 5).
const SUMMIT_ALTITUDE: float = 3776.0

## How far past a boundary the player must travel before the previous zone unloads.
const UNLOAD_BUFFER: float = 100.0

## Scene path template — zones live at res://scenes/zones/zone_X/zone_X.tscn
const ZONE_SCENE_TEMPLATE: String = "res://scenes/zones/zone_%d/zone_%d.tscn"

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

## The zone the player is currently in (1-indexed).
var current_zone: int = 1

## The highest zone the player has ever entered (used to prevent backtracking).
var highest_zone_reached: int = 1

## Tracks which zones are currently loaded (zone_number -> Node reference).
var _loaded_zones: Dictionary = {}

## Tracks which zones have a pending threaded load (zone_number -> path).
var _loading_zones: Dictionary = {}

## Reference to the player node — set via register_player().
var _player: Node3D = null


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	set_process(false)  # Disabled until a player is registered.


func _process(_delta: float) -> void:
	if _player == null:
		return

	var altitude: float = _player.global_position.y
	var new_zone: int = _altitude_to_zone(altitude)

	# Prevent backtracking: never go below the highest reached zone.
	if new_zone < highest_zone_reached:
		return

	if new_zone != current_zone:
		_transition_to_zone(new_zone)

	# Poll threaded loads.
	_poll_threaded_loads()

	# Check if we should unload the previous zone.
	_check_unload_previous(altitude)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Register the player node so the manager can track altitude.
func register_player(player: Node3D) -> void:
	_player = player
	set_process(true)
	# Determine starting zone from current position.
	current_zone = _altitude_to_zone(_player.global_position.y)
	highest_zone_reached = current_zone
	_ensure_zones_loaded(current_zone)


## Returns the scene path for a given zone number.
func get_zone_scene_path(zone_num: int) -> String:
	return ZONE_SCENE_TEMPLATE % [zone_num, zone_num]


## Returns the lower altitude boundary for a given zone (1-indexed).
func get_zone_lower_bound(zone_num: int) -> float:
	if zone_num < 1 or zone_num > ZONE_COUNT:
		return 0.0
	return ZONE_THRESHOLDS[zone_num - 1]


## Returns the upper altitude boundary for a given zone (1-indexed).
func get_zone_upper_bound(zone_num: int) -> float:
	if zone_num < 1 or zone_num > ZONE_COUNT:
		return SUMMIT_ALTITUDE
	if zone_num == ZONE_COUNT:
		return SUMMIT_ALTITUDE
	return ZONE_THRESHOLDS[zone_num]


## Force-set the current zone (used by checkpoint system on respawn).
func set_zone(zone_num: int) -> void:
	if zone_num < 1 or zone_num > ZONE_COUNT:
		return
	current_zone = zone_num
	highest_zone_reached = zone_num
	_ensure_zones_loaded(zone_num)
	zone_changed.emit(zone_num)


# ---------------------------------------------------------------------------
# Internal
# ---------------------------------------------------------------------------

## Convert a raw altitude to a 1-indexed zone number.
func _altitude_to_zone(altitude: float) -> int:
	# Walk thresholds from highest to lowest.
	for i in range(ZONE_COUNT - 1, -1, -1):
		if altitude >= ZONE_THRESHOLDS[i]:
			return i + 1  # 1-indexed
	return 1


## Handle the transition from current_zone to new_zone.
func _transition_to_zone(new_zone: int) -> void:
	var old_zone: int = current_zone
	current_zone = new_zone
	if new_zone > highest_zone_reached:
		highest_zone_reached = new_zone
	_ensure_zones_loaded(new_zone)
	zone_changed.emit(new_zone)


## Ensure the current zone and next zone are loaded (or loading).
func _ensure_zones_loaded(zone_num: int) -> void:
	_request_zone_load(zone_num)
	if zone_num < ZONE_COUNT:
		_request_zone_load(zone_num + 1)


## Request an async threaded load for a zone if not already loaded or loading.
func _request_zone_load(zone_num: int) -> void:
	if zone_num < 1 or zone_num > ZONE_COUNT:
		return
	if _loaded_zones.has(zone_num):
		return
	if _loading_zones.has(zone_num):
		return

	var path: String = get_zone_scene_path(zone_num)
	if not ResourceLoader.exists(path):
		push_warning("ZoneManager: Zone scene not found at %s" % path)
		return

	ResourceLoader.load_threaded_request(path)
	_loading_zones[zone_num] = path
	zone_loading.emit(zone_num)


## Poll all pending threaded loads and instantiate any that have finished.
func _poll_threaded_loads() -> void:
	var finished: Array[int] = []
	for zone_num: int in _loading_zones:
		var path: String = _loading_zones[zone_num]
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var scene: PackedScene = ResourceLoader.load_threaded_get(path) as PackedScene
			if scene:
				var instance: Node = scene.instantiate()
				get_tree().root.call_deferred("add_child", instance)
				_loaded_zones[zone_num] = instance
				zone_loaded.emit(zone_num)
			finished.append(zone_num)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("ZoneManager: Failed to load zone %d from %s" % [zone_num, path])
			finished.append(zone_num)

	for zone_num: int in finished:
		_loading_zones.erase(zone_num)


## Unload the previous zone once the player is UNLOAD_BUFFER metres past its
## upper boundary.
func _check_unload_previous(altitude: float) -> void:
	var prev_zone: int = current_zone - 1
	if prev_zone < 1:
		return
	if not _loaded_zones.has(prev_zone):
		return

	var boundary: float = get_zone_upper_bound(prev_zone)
	if altitude > boundary + UNLOAD_BUFFER:
		_unload_zone(prev_zone)


## Remove a loaded zone from the scene tree and free it.
func _unload_zone(zone_num: int) -> void:
	if not _loaded_zones.has(zone_num):
		return
	var instance: Node = _loaded_zones[zone_num]
	if is_instance_valid(instance):
		instance.queue_free()
	_loaded_zones.erase(zone_num)
