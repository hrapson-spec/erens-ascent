extends Node
## Singleton (autoload) that owns the player's climbing stamina.
##
## Surface types multiply the base drain rate. Stamina recovers only
## while the player is resting on a ledge.

## Surface types that affect stamina drain rate.
enum SurfaceType {
	ROCK,
	WET,
	ICE,
}

## Drain multiplier per surface type (applied to base drain of 1.0/sec).
const DRAIN_MULTIPLIERS: Dictionary = {
	SurfaceType.ROCK: 1.0,
	SurfaceType.WET:  1.5,
	SurfaceType.ICE:  2.0,
}

## Maximum stamina in seconds of climbing.
const MAX_STAMINA: float = 10.0

## Base drain rate: 1 stamina unit per second of normal climbing.
const BASE_DRAIN_RATE: float = 1.0

## Recovery rate on ledges: full recovery (10.0) in 3 seconds = 3.33/sec.
const LEDGE_RECOVERY_RATE: float = 3.33

## Extra multiplier applied when aiming one-handed on a wall.
const AIMING_DRAIN_MULTIPLIER: float = 2.0

## Emitted whenever stamina changes. UI can bind to this.
signal stamina_changed(current: float, max_stamina: float)

## Emitted when stamina hits zero.
signal stamina_depleted

## Current stamina value.
var current_stamina: float = MAX_STAMINA

## Whether the player is currently aiming while climbing (doubles drain).
var is_aiming_while_climbing: bool = false

## The surface the player is currently on.
var current_surface: SurfaceType = SurfaceType.ROCK

## Whether the player is currently recovering on a ledge.
var is_on_ledge: bool = false


func _ready() -> void:
	current_stamina = MAX_STAMINA


## Call every frame while the player is climbing (not on a ledge).
func drain(delta: float) -> void:
	if current_stamina <= 0.0:
		return

	var multiplier: float = DRAIN_MULTIPLIERS.get(current_surface, 1.0)
	if is_aiming_while_climbing:
		multiplier *= AIMING_DRAIN_MULTIPLIER

	current_stamina = maxf(current_stamina - BASE_DRAIN_RATE * multiplier * delta, 0.0)
	stamina_changed.emit(current_stamina, MAX_STAMINA)

	if current_stamina <= 0.0:
		stamina_depleted.emit()


## Call every frame while the player is resting on a ledge.
func recover(delta: float) -> void:
	if current_stamina >= MAX_STAMINA:
		return

	current_stamina = minf(current_stamina + LEDGE_RECOVERY_RATE * delta, MAX_STAMINA)
	stamina_changed.emit(current_stamina, MAX_STAMINA)


## Fully restore stamina (e.g. reaching safe ground).
func reset() -> void:
	current_stamina = MAX_STAMINA
	is_aiming_while_climbing = false
	is_on_ledge = false
	stamina_changed.emit(current_stamina, MAX_STAMINA)


## Set the current surface type.
func set_surface(surface: SurfaceType) -> void:
	current_surface = surface


## Returns the current stamina as a 0-1 ratio.
func get_stamina_ratio() -> float:
	return current_stamina / MAX_STAMINA
