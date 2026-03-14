class_name RifleSystem
extends Node
## Manages the Marleyan rifle — a pickup weapon with limited ammo and slow fire rate.
##
## Rifles are looted from dead Marleyan soldiers. Each rifle holds 5 rounds with
## no spare ammo. Fire rate is 1 shot every 1.5 seconds (hitscan, 50 m range).
## When empty the rifle is automatically discarded.

const MAX_AMMO: int = 5
const FIRE_COOLDOWN: float = 1.5  ## Seconds between shots.
const RANGE: float = 50.0          ## Hitscan range in metres.

signal rifle_picked_up()
signal ammo_changed(current: int)
signal rifle_empty()

var _ammo: int = 0
var _has_rifle: bool = false
var _cooldown_timer: float = 0.0


## Current ammo count (read-only).
var ammo: int:
	get:
		return _ammo


## Whether the player is currently holding a rifle.
var has_rifle: bool:
	get:
		return _has_rifle


func _process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta
		if _cooldown_timer < 0.0:
			_cooldown_timer = 0.0


## Pick up a rifle from a dead Marleyan soldier.
## Replaces any currently held rifle (discards old one).
func pickup() -> void:
	_has_rifle = true
	_ammo = MAX_AMMO
	_cooldown_timer = 0.0
	rifle_picked_up.emit()
	ammo_changed.emit(_ammo)


## Returns true if the player can fire right now.
func can_fire() -> bool:
	return _has_rifle and _ammo > 0 and _cooldown_timer <= 0.0


## Returns true if the player has any ammo left.
func has_ammo() -> bool:
	return _has_rifle and _ammo > 0


## Fire one round. Call [method can_fire] first or check the return value.
## Returns true if the shot was fired.
func fire() -> bool:
	if not can_fire():
		return false

	_ammo -= 1
	_cooldown_timer = FIRE_COOLDOWN
	ammo_changed.emit(_ammo)

	if _ammo <= 0:
		_discard()

	return true


## Perform the hitscan raycast query. Call from a Node3D that has access to
## the physics space. Returns the collision dictionary or an empty dict on miss.
## [param origin]: Camera/muzzle world position.
## [param direction]: Normalised aim direction.
## [param space_state]: The PhysicsDirectSpaceState3D from get_world_3d().
func hitscan_query(origin: Vector3, direction: Vector3, space_state: PhysicsDirectSpaceState3D) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * RANGE)
	# Collision mask can be configured via export if needed.
	var result: Dictionary = space_state.intersect_ray(query)
	return result


## Force-discard the rifle (e.g. when entering Titan form).
func discard() -> void:
	if _has_rifle:
		_discard()


func _discard() -> void:
	_has_rifle = false
	_ammo = 0
	_cooldown_timer = 0.0
	rifle_empty.emit()
