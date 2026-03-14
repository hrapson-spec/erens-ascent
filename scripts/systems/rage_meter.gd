class_name RageMeter
extends Node
## Tracks rage accumulation toward Attack Titan transformation.
##
## Rage builds through combat actions (kills, taking damage, near-death moments)
## and decays slowly when out of combat. At 100.0 the player can trigger Titan form
## for 20 seconds. Rage persists across checkpoints — it does NOT reset on respawn.

const MAX_RAGE: float = 100.0
const RAGE_ON_KILL: float = 20.0
const RAGE_ON_NEAR_DEATH: float = 15.0
const RAGE_ON_DAMAGE: float = 10.0
const DECAY_AMOUNT: float = 5.0
const DECAY_INTERVAL: float = 30.0        ## Seconds of no combat before decay ticks.
const TITAN_FORM_DURATION: float = 20.0   ## Seconds in Attack Titan form.

signal rage_changed(current: float, max_rage: float)
signal rage_full()
signal titan_form_started()
signal titan_form_ended()

var _rage: float = 0.0
var _in_titan_form: bool = false
var _titan_timer: float = 0.0
var _combat_timer: float = 0.0  ## Time since last combat event; decay starts after DECAY_INTERVAL.
var _decay_accumulator: float = 0.0


## Current rage value (read-only).
var rage: float:
	get:
		return _rage


## Whether the player is currently in Attack Titan form (read-only).
var in_titan_form: bool:
	get:
		return _in_titan_form


func _process(delta: float) -> void:
	if _in_titan_form:
		_titan_timer -= delta
		if _titan_timer <= 0.0:
			_end_titan_form()
		return

	# Decay logic: count time since last combat action.
	_combat_timer += delta
	if _combat_timer >= DECAY_INTERVAL and _rage > 0.0:
		_decay_accumulator += delta
		# Apply decay every DECAY_INTERVAL seconds of continuous peace.
		while _decay_accumulator >= DECAY_INTERVAL:
			_decay_accumulator -= DECAY_INTERVAL
			_add_rage(-DECAY_AMOUNT)


## Add rage from a combat kill.
func on_kill() -> void:
	_reset_combat_timer()
	_add_rage(RAGE_ON_KILL)


## Add rage from a near-death moment (took damage while at 1 HP and survived).
func on_near_death() -> void:
	_reset_combat_timer()
	_add_rage(RAGE_ON_NEAR_DEATH)


## Add rage from taking damage.
func on_damage_taken() -> void:
	_reset_combat_timer()
	_add_rage(RAGE_ON_DAMAGE)


## Attempt to activate Attack Titan form. Returns true if successful.
func try_transform() -> bool:
	if _rage < MAX_RAGE:
		return false
	if _in_titan_form:
		return false
	_start_titan_form()
	return true


## Returns true if the meter is full and transformation is available.
func is_full() -> bool:
	return _rage >= MAX_RAGE and not _in_titan_form


## Returns the remaining duration of titan form in seconds (0 if not transformed).
func titan_time_remaining() -> float:
	if _in_titan_form:
		return maxf(_titan_timer, 0.0)
	return 0.0


func _add_rage(amount: float) -> void:
	if _in_titan_form:
		return
	var old_rage: float = _rage
	_rage = clampf(_rage + amount, 0.0, MAX_RAGE)
	if _rage != old_rage:
		rage_changed.emit(_rage, MAX_RAGE)
	if _rage >= MAX_RAGE and old_rage < MAX_RAGE:
		rage_full.emit()


func _reset_combat_timer() -> void:
	_combat_timer = 0.0
	_decay_accumulator = 0.0


func _start_titan_form() -> void:
	_in_titan_form = true
	_titan_timer = TITAN_FORM_DURATION
	titan_form_started.emit()


func _end_titan_form() -> void:
	_in_titan_form = false
	_titan_timer = 0.0
	_rage = 0.0
	_combat_timer = 0.0
	_decay_accumulator = 0.0
	rage_changed.emit(_rage, MAX_RAGE)
	titan_form_ended.emit()
