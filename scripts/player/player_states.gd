class_name PlayerStates
## Player finite state machine — enum-based with transition validation.
##
## Each state defines which states it can transition to. The FSM enforces
## that only valid transitions occur, with the exception of the universal
## Any -> DEAD transition (HP 0, artillery, kill zone).

enum State {
	GROUNDED,
	CLIMBING,
	AIMING,
	ODM_FLIGHT,
	FALLING,
	LANDING,
	TITAN_FORM,
	DEAD,
}

## Lookup table: for each state, which states can it transition TO?
const TRANSITIONS: Dictionary = {
	State.GROUNDED: [
		State.CLIMBING,   # approach wall + grip input
		State.AIMING,     # aim button
		State.ODM_FLIGHT, # grapple with target
		State.FALLING,    # walk off edge
		State.TITAN_FORM, # rage full + transform input
		State.DEAD,       # universal: HP 0 / artillery / kill zone
	],
	State.CLIMBING: [
		State.AIMING,     # aim while climbing (one-handed)
		State.ODM_FLIGHT, # grapple
		State.FALLING,    # stamina depleted / both triggers released
		State.GROUNDED,   # reach ledge top
		State.DEAD,
	],
	State.AIMING: [
		State.CLIMBING,   # release aim while on wall
		State.GROUNDED,   # release aim while on ground
		State.ODM_FLIGHT, # grapple while aiming
		State.DEAD,
	],
	State.ODM_FLIGHT: [
		State.FALLING,    # gas depleted / release
		State.CLIMBING,   # wall contact + grip
		State.GROUNDED,   # land on surface
		State.AIMING,     # aim button mid-flight
		State.DEAD,
	],
	State.FALLING: [
		State.DEAD,       # fall > 15m or kill zone
		State.LANDING,    # 5-15m fall, hit surface
		State.CLIMBING,   # wall contact + grip
		State.ODM_FLIGHT, # grapple while falling
		State.GROUNDED,   # fall < 5m, hit surface
	],
	State.LANDING: [
		State.GROUNDED,   # after 1s recovery (takes 1 HP)
		State.DEAD,
	],
	State.TITAN_FORM: [
		State.GROUNDED,   # expires on surface
		State.FALLING,    # expires mid-air
		State.DEAD,
	],
	State.DEAD: [],       # terminal state — no transitions out
}

## Human-readable state names for debug output.
const STATE_NAMES: Dictionary = {
	State.GROUNDED:   "GROUNDED",
	State.CLIMBING:   "CLIMBING",
	State.AIMING:     "AIMING",
	State.ODM_FLIGHT: "ODM_FLIGHT",
	State.FALLING:    "FALLING",
	State.LANDING:    "LANDING",
	State.TITAN_FORM: "TITAN_FORM",
	State.DEAD:       "DEAD",
}


## Returns true if transitioning from [param from_state] to [param to_state] is valid.
static func can_transition(from_state: State, to_state: State) -> bool:
	# Universal rule: anything -> DEAD is always valid
	if to_state == State.DEAD:
		return true
	if not TRANSITIONS.has(from_state):
		return false
	var allowed: Array = TRANSITIONS[from_state]
	return to_state in allowed


## Returns the human-readable name for [param state].
static func state_name(state: State) -> String:
	if STATE_NAMES.has(state):
		return STATE_NAMES[state]
	return "UNKNOWN"
