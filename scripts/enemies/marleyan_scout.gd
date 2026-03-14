class_name MarleyanScout
extends MarleyanBase
## Zone 2 Marleyan Scout — solo unit, low aggression.
##
## Has longer detection range (40 m), fires warning shots for 2 seconds
## before aiming properly, and flees when reduced to 1 HP.

## Duration of warning shot phase in seconds.
const WARNING_SHOT_DURATION: float = 2.0

## Whether the scout is still in the warning shot phase.
var _warning_phase: bool = false
## Timer for warning shot phase.
var _warning_timer: float = 0.0


func _ready() -> void:
	detection_range = 40.0
	weapon_range = 30.0
	base_accuracy = 0.30
	health = 2
	has_rifle = true
	super._ready()


## Override shooting to implement warning shots.
func _process_shooting(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0

	if not player_target or not is_instance_valid(player_target):
		_transition_to(State.PATROL)
		return

	_face_target(player_target.global_position)

	# Warning phase: fire intentional misses for WARNING_SHOT_DURATION.
	if _warning_phase:
		_warning_timer += delta
		_shoot_cooldown -= delta
		if _shoot_cooldown <= 0.0:
			_fire_warning_shot()
			_shoot_cooldown = SHOOT_INTERVAL

			if ammo <= 0:
				_transition_to(State.RELOADING)
				return

		if _warning_timer >= WARNING_SHOT_DURATION:
			_warning_phase = false
		return

	# Normal shooting after warning phase.
	_shoot_cooldown -= delta
	if _shoot_cooldown <= 0.0:
		_fire_at_player()
		_shoot_cooldown = SHOOT_INTERVAL

		if ammo <= 0:
			_transition_to(State.RELOADING)


## Fire a shot that intentionally misses (offset from player).
func _fire_warning_shot() -> void:
	if not player_target or not is_instance_valid(player_target):
		return

	ammo -= 1

	# Aim 2–4 metres off to one side.
	var miss_offset: Vector3 = Vector3(
		randf_range(-4.0, 4.0),
		randf_range(-2.0, 2.0),
		randf_range(-4.0, 4.0)
	)
	var target_pos: Vector3 = player_target.global_position + miss_offset
	shot_fired.emit(self, target_pos)


## Override state transition to start warning phase when entering SHOOTING.
func _transition_to(new_state: State) -> void:
	super._transition_to(new_state)
	if new_state == State.SHOOTING:
		_warning_phase = true
		_warning_timer = 0.0


## Override damage to make scout flee at 1 HP.
func take_damage(amount: int) -> void:
	if not is_alive:
		return
	health -= amount
	if health <= 1 and health > 0:
		_transition_to(State.FLEEING)
	if health <= 0:
		_die()
