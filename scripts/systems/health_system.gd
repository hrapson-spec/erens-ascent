class_name HealthSystem
extends Node
## Tracks player health with 3 HP max, no regen.
##
## Damage is discrete (1 HP per hit for most sources, 99 for artillery/lethal falls).
## Visual state is exposed via DamageState enum — no health bar, just appearance changes.
## Healing only occurs through rare bandage pickups found in supply caches.

## Visual damage states driven by current HP.
enum DamageState {
	CLEAN,     ## 3 HP — no visible damage
	BLOODIED,  ## 2 HP — cuts, torn clothing
	CRITICAL,  ## 1 HP — heavy wounds, limping
}

## Source types for incoming damage.
enum DamageSource {
	TITAN_GRAB,
	MARLEYAN_BULLET,
	STEAM,
	ARTILLERY,
	FALL_MEDIUM,   ## 5–15 m
	FALL_LETHAL,   ## > 15 m
	GENERIC,
}

## Damage amounts per source.
const DAMAGE_TABLE: Dictionary = {
	DamageSource.TITAN_GRAB:     1,
	DamageSource.MARLEYAN_BULLET: 1,
	DamageSource.STEAM:          1,   # per second of exposure
	DamageSource.ARTILLERY:      99,
	DamageSource.FALL_MEDIUM:    1,
	DamageSource.FALL_LETHAL:    99,
	DamageSource.GENERIC:        1,
}

const MAX_HP: int = 3
const BANDAGE_HEAL_AMOUNT: int = 1

signal health_changed(current: int, max_hp: int)
signal damage_taken(amount: int, source: DamageSource)
signal player_died()

var _current_hp: int = MAX_HP
var _is_dead: bool = false


## Current hit points (read-only from outside).
var current_hp: int:
	get:
		return _current_hp


## Whether the player is dead (read-only from outside).
var is_dead: bool:
	get:
		return _is_dead


## Returns the visual damage state based on current HP.
func get_damage_state() -> DamageState:
	match _current_hp:
		3:
			return DamageState.CLEAN
		2:
			return DamageState.BLOODIED
		1:
			return DamageState.CRITICAL
		_:
			return DamageState.CRITICAL


## Apply damage from a specific source. Uses the damage table to determine amount.
## Pass [param apply_knockback] true for sources that should push the player (Titan grab).
func take_damage_from(source: DamageSource) -> void:
	if _is_dead:
		return
	var amount: int = DAMAGE_TABLE.get(source, 1)
	_apply_damage(amount, source)


## Apply a raw damage amount with a source tag.
func take_damage(amount: int, source: DamageSource = DamageSource.GENERIC) -> void:
	if _is_dead:
		return
	_apply_damage(amount, source)


## Calculate fall damage based on distance in metres.
## Returns the DamageSource used (FALL_MEDIUM, FALL_LETHAL, or null if no damage).
func apply_fall_damage(fall_distance_m: float) -> void:
	if _is_dead:
		return
	if fall_distance_m > 15.0:
		take_damage_from(DamageSource.FALL_LETHAL)
	elif fall_distance_m >= 5.0:
		take_damage_from(DamageSource.FALL_MEDIUM)
	# Falls under 5 m deal no damage.


## Heal by picking up a bandage. Clamped to MAX_HP. Does nothing if dead.
func apply_bandage() -> void:
	if _is_dead:
		return
	if _current_hp >= MAX_HP:
		return
	_current_hp = mini(_current_hp + BANDAGE_HEAL_AMOUNT, MAX_HP)
	health_changed.emit(_current_hp, MAX_HP)


## Reset health to full (used at checkpoint load, NOT respawn-regen).
func reset() -> void:
	_current_hp = MAX_HP
	_is_dead = false
	health_changed.emit(_current_hp, MAX_HP)


## Returns true if the player is at 1 HP (used by rage meter for near-death bonus).
func is_near_death() -> bool:
	return _current_hp == 1 and not _is_dead


func _apply_damage(amount: int, source: DamageSource) -> void:
	var was_near_death: bool = is_near_death()
	_current_hp = maxi(_current_hp - amount, 0)
	damage_taken.emit(amount, source)
	health_changed.emit(_current_hp, MAX_HP)
	if _current_hp <= 0:
		_is_dead = true
		player_died.emit()
