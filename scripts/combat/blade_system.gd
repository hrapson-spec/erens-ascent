class_name BladeSystem
extends Node
## Manages blade inventory and durability for melee combat.
##
## Eren starts with 4 blade pairs. Each pair lasts 8 strikes before breaking.
## When the current pair breaks, the next pair is auto-equipped. Supply caches
## restore 2 pairs. When all blades are gone, melee is disabled until resupply.

const MAX_PAIRS: int = 4
const STRIKES_PER_PAIR: int = 8
const CACHE_RESTORE_PAIRS: int = 2

signal blade_used(remaining_strikes: int)
signal blade_broken(pairs_remaining: int)
signal blades_exhausted()

var _pairs_remaining: int = MAX_PAIRS
var _current_pair_strikes: int = STRIKES_PER_PAIR


## How many full pairs remain (not counting current in-use pair).
var pairs_remaining: int:
	get:
		return _pairs_remaining


## Strikes left on the current blade pair.
var current_pair_strikes: int:
	get:
		return _current_pair_strikes


## Total strikes available across all remaining blades (including current pair).
var total_strikes_remaining: int:
	get:
		return _current_pair_strikes + (_pairs_remaining * STRIKES_PER_PAIR)


## Returns true if the player has any blade strikes left.
func has_blades() -> bool:
	return _current_pair_strikes > 0 or _pairs_remaining > 0


## Consume one strike from the current blade pair.
## Automatically swaps to the next pair if the current one breaks.
func strike() -> void:
	if not has_blades():
		return

	_current_pair_strikes -= 1
	blade_used.emit(_current_pair_strikes)

	if _current_pair_strikes <= 0:
		_break_current_pair()


## Restore blade pairs from a supply cache.
## Adds CACHE_RESTORE_PAIRS, clamped so total pairs (including current) do not exceed MAX_PAIRS.
func resupply() -> void:
	# Count the current in-use pair as 1 if it has any strikes left.
	var current_pair_count: int = 1 if _current_pair_strikes > 0 else 0
	var total_pairs: int = current_pair_count + _pairs_remaining

	var pairs_to_add: int = mini(CACHE_RESTORE_PAIRS, MAX_PAIRS - total_pairs)
	if pairs_to_add <= 0:
		return

	# If the current pair is empty, fill it first.
	if _current_pair_strikes <= 0 and pairs_to_add > 0:
		_current_pair_strikes = STRIKES_PER_PAIR
		pairs_to_add -= 1

	_pairs_remaining += pairs_to_add
	blade_used.emit(_current_pair_strikes)


## Reset to full loadout (checkpoint reset).
func reset() -> void:
	_pairs_remaining = MAX_PAIRS - 1  # One pair is "equipped"
	_current_pair_strikes = STRIKES_PER_PAIR


func _ready() -> void:
	# The first pair is already equipped, so remaining = MAX - 1.
	_pairs_remaining = MAX_PAIRS - 1
	_current_pair_strikes = STRIKES_PER_PAIR


func _break_current_pair() -> void:
	if _pairs_remaining > 0:
		_pairs_remaining -= 1
		_current_pair_strikes = STRIKES_PER_PAIR
		blade_broken.emit(_pairs_remaining)
	else:
		blade_broken.emit(0)
		blades_exhausted.emit()
