extends Node
## Autoload singleton that manages in-memory checkpoints at zone boundaries.
##
## One checkpoint per zone boundary (5 total). On zone transition the system
## snapshots the player's resources. On death the player respawns at the last
## checkpoint with full HP but preserved rage, blades, and gas.

# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal checkpoint_saved(zone_number: int)
signal respawning(zone_number: int)

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

## Dictionary keys used in checkpoint data.
const KEY_ZONE: String = "zone"
const KEY_POSITION: String = "position"
const KEY_BLADE_PAIRS: String = "blade_pairs"
const KEY_BLADE_DURABILITY: String = "blade_durability"
const KEY_GAS: String = "gas"
const KEY_RAGE: String = "rage"

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

## In-memory checkpoint storage. Keys are zone numbers (int), values are Dicts.
var _checkpoints: Dictionary = {}

## The zone number of the most recently saved checkpoint.
var _last_checkpoint_zone: int = -1

## Cached node references — set via register_* methods or looked up at respawn.
var _player: CharacterBody3D = null
var _health_system: HealthSystem = null
var _blade_system: BladeSystem = null
var _odm_system: ODMSystem = null
var _rage_meter: RageMeter = null


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	# Connect to ZoneManager's zone_changed signal once the tree is ready.
	call_deferred("_connect_signals")


func _connect_signals() -> void:
	var zone_mgr := _get_zone_manager()
	if zone_mgr:
		zone_mgr.zone_changed.connect(_on_zone_changed)


# ---------------------------------------------------------------------------
# Public API — registration
# ---------------------------------------------------------------------------

## Register the player and its subsystems so the checkpoint system can
## snapshot and restore state.
func register_player(player: CharacterBody3D) -> void:
	_player = player


func register_health_system(system: HealthSystem) -> void:
	_health_system = system
	_health_system.player_died.connect(_on_player_died)


func register_blade_system(system: BladeSystem) -> void:
	_blade_system = system


func register_odm_system(system: ODMSystem) -> void:
	_odm_system = system


func register_rage_meter(meter: RageMeter) -> void:
	_rage_meter = meter


# ---------------------------------------------------------------------------
# Public API — queries
# ---------------------------------------------------------------------------

## Returns the most recently saved checkpoint data, or an empty Dictionary.
func get_last_checkpoint() -> Dictionary:
	if _last_checkpoint_zone < 0:
		return {}
	return _checkpoints.get(_last_checkpoint_zone, {})


## Returns the checkpoint data for a specific zone, or an empty Dictionary.
func get_checkpoint(zone_number: int) -> Dictionary:
	return _checkpoints.get(zone_number, {})


## Returns true if at least one checkpoint has been saved.
func has_checkpoint() -> bool:
	return _last_checkpoint_zone >= 0


# ---------------------------------------------------------------------------
# Public API — manual save/load (for testing or external use)
# ---------------------------------------------------------------------------

## Manually save a checkpoint for the given zone at the given position.
func save_checkpoint(zone_number: int, position: Vector3) -> void:
	var data: Dictionary = {
		KEY_ZONE: zone_number,
		KEY_POSITION: position,
		KEY_BLADE_PAIRS: _get_blade_pairs(),
		KEY_BLADE_DURABILITY: _get_blade_durability(),
		KEY_GAS: _get_gas(),
		KEY_RAGE: _get_rage(),
	}
	_checkpoints[zone_number] = data
	_last_checkpoint_zone = zone_number
	checkpoint_saved.emit(zone_number)


## Trigger a respawn at the last checkpoint. Called automatically on death,
## but can also be invoked manually.
func respawn() -> void:
	if not has_checkpoint():
		push_warning("CheckpointSystem: No checkpoint to respawn at.")
		return

	var data: Dictionary = _checkpoints[_last_checkpoint_zone]
	_restore_state(data)
	respawning.emit(_last_checkpoint_zone)


# ---------------------------------------------------------------------------
# Signal callbacks
# ---------------------------------------------------------------------------

func _on_zone_changed(zone_number: int) -> void:
	if _player == null:
		return
	# Save checkpoint at the zone boundary position.
	var boundary_position: Vector3 = _player.global_position
	save_checkpoint(zone_number, boundary_position)


func _on_player_died() -> void:
	# Defer the respawn so death animations/signals can propagate first.
	call_deferred("respawn")


# ---------------------------------------------------------------------------
# Internal — snapshot helpers
# ---------------------------------------------------------------------------

func _get_blade_pairs() -> int:
	if _blade_system:
		return _blade_system.pairs_remaining
	return BladeSystem.MAX_PAIRS - 1


func _get_blade_durability() -> int:
	if _blade_system:
		return _blade_system.current_pair_strikes
	return BladeSystem.STRIKES_PER_PAIR


func _get_gas() -> float:
	if _odm_system:
		return _odm_system.gas
	return ODMSystem.MAX_GAS


func _get_rage() -> float:
	if _rage_meter:
		return _rage_meter.rage
	return 0.0


# ---------------------------------------------------------------------------
# Internal — restoration
# ---------------------------------------------------------------------------

func _restore_state(data: Dictionary) -> void:
	# Restore player position.
	if _player and data.has(KEY_POSITION):
		_player.global_position = data[KEY_POSITION]
		_player.velocity = Vector3.ZERO

	# Full HP on respawn (never saved — always reset).
	if _health_system:
		_health_system.reset()

	# Restore blade state.
	if _blade_system and data.has(KEY_BLADE_PAIRS) and data.has(KEY_BLADE_DURABILITY):
		_blade_system._pairs_remaining = data[KEY_BLADE_PAIRS]
		_blade_system._current_pair_strikes = data[KEY_BLADE_DURABILITY]

	# Restore gas.
	if _odm_system and data.has(KEY_GAS):
		_odm_system.gas = data[KEY_GAS]

	# Restore rage (persists across checkpoints).
	if _rage_meter and data.has(KEY_RAGE):
		_rage_meter._rage = data[KEY_RAGE]

	# Tell the zone manager which zone we're in.
	var zone_mgr := _get_zone_manager()
	if zone_mgr and data.has(KEY_ZONE):
		zone_mgr.set_zone(data[KEY_ZONE])


# ---------------------------------------------------------------------------
# Internal — autoload lookup
# ---------------------------------------------------------------------------

func _get_zone_manager() -> Node:
	if Engine.has_singleton("ZoneManager"):
		return Engine.get_singleton("ZoneManager")
	# Fall back to tree autoload lookup.
	return get_node_or_null("/root/ZoneManager")
