class_name CombatSystem
extends Node
## Manages equipped weapon state and delegates attacks to the active weapon system.
##
## The player always has blades (until exhausted). Rifles are picked up from
## dead Marleyan soldiers and discarded when empty. Only one weapon is active
## at a time; switching is instant.

enum WeaponType {
	NONE,
	BLADE,
	RIFLE,
}

signal weapon_changed(weapon: WeaponType)
signal attack_requested(weapon: WeaponType)

## Child systems — wired up in _ready or via @export.
@export var blade_system: BladeSystem
@export var rifle_system: RifleSystem

var _current_weapon: WeaponType = WeaponType.BLADE
var _has_rifle: bool = false


## The currently equipped weapon (read-only).
var current_weapon: WeaponType:
	get:
		return _current_weapon


func _ready() -> void:
	# Listen to blade/rifle exhaustion to auto-switch.
	if blade_system:
		blade_system.blades_exhausted.connect(_on_blades_exhausted)
	if rifle_system:
		rifle_system.rifle_empty.connect(_on_rifle_empty)
		rifle_system.rifle_picked_up.connect(_on_rifle_picked_up)


## Switch to a specific weapon. Fails silently if weapon is unavailable.
func equip_weapon(weapon: WeaponType) -> void:
	if weapon == _current_weapon:
		return
	match weapon:
		WeaponType.BLADE:
			if blade_system and blade_system.has_blades():
				_current_weapon = WeaponType.BLADE
				weapon_changed.emit(_current_weapon)
		WeaponType.RIFLE:
			if _has_rifle and rifle_system and rifle_system.has_ammo():
				_current_weapon = WeaponType.RIFLE
				weapon_changed.emit(_current_weapon)
		WeaponType.NONE:
			_current_weapon = WeaponType.NONE
			weapon_changed.emit(_current_weapon)


## Attempt a primary attack with the current weapon.
## Returns true if the attack was executed.
func attack() -> bool:
	match _current_weapon:
		WeaponType.BLADE:
			if blade_system and blade_system.has_blades():
				blade_system.strike()
				attack_requested.emit(WeaponType.BLADE)
				return true
		WeaponType.RIFLE:
			if rifle_system and rifle_system.can_fire():
				rifle_system.fire()
				attack_requested.emit(WeaponType.RIFLE)
				return true
	return false


## Toggle between blade and rifle (if available).
func toggle_weapon() -> void:
	if _current_weapon == WeaponType.BLADE and _has_rifle:
		equip_weapon(WeaponType.RIFLE)
	elif _current_weapon == WeaponType.RIFLE:
		if blade_system and blade_system.has_blades():
			equip_weapon(WeaponType.BLADE)


## Returns true if the player can currently attack.
func can_attack() -> bool:
	match _current_weapon:
		WeaponType.BLADE:
			return blade_system != null and blade_system.has_blades()
		WeaponType.RIFLE:
			return rifle_system != null and rifle_system.can_fire()
	return false


func _on_blades_exhausted() -> void:
	if _current_weapon == WeaponType.BLADE:
		if _has_rifle and rifle_system and rifle_system.has_ammo():
			equip_weapon(WeaponType.RIFLE)
		else:
			_current_weapon = WeaponType.NONE
			weapon_changed.emit(_current_weapon)


func _on_rifle_empty() -> void:
	_has_rifle = false
	if _current_weapon == WeaponType.RIFLE:
		if blade_system and blade_system.has_blades():
			equip_weapon(WeaponType.BLADE)
		else:
			_current_weapon = WeaponType.NONE
			weapon_changed.emit(_current_weapon)


func _on_rifle_picked_up() -> void:
	_has_rifle = true
