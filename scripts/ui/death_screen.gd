extends CanvasLayer
## Death screen overlay — red flash, then "FALLEN" with zone info and buttons.
##
## Pauses the game tree while visible. process_mode is ALWAYS so it keeps
## running during pause. Connect to HealthSystem.player_died or call show_death() directly.

signal retry_pressed
signal quit_pressed

const ZONE_NAMES: Dictionary = {
	1: "Treeline",
	2: "Rocky Slopes",
	3: "Ice Fields",
	4: "Death Zone",
	5: "Crater Rim",
}

@onready var overlay: ColorRect = %Overlay
@onready var red_flash: ColorRect = %RedFlash
@onready var fallen_label: Label = %FallenLabel
@onready var zone_label: Label = %ZoneLabel
@onready var retry_button: Button = %RetryButton
@onready var abandon_button: Button = %AbandonButton
@onready var button_container: VBoxContainer = %ButtonContainer

var _is_showing: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	retry_button.pressed.connect(_on_retry_pressed)
	abandon_button.pressed.connect(_on_abandon_pressed)

	# Hide all elements initially.
	overlay.modulate.a = 0.0
	red_flash.modulate.a = 0.0
	fallen_label.modulate.a = 0.0
	zone_label.modulate.a = 0.0
	button_container.modulate.a = 0.0


## Show the death screen. [param zone] is the zone number (1-5).
func show_death(zone: int = 1) -> void:
	if _is_showing:
		return
	_is_showing = true
	visible = true

	# Set zone text.
	var zone_name: String = ZONE_NAMES.get(zone, "Unknown")
	zone_label.text = "Zone %d - %s" % [zone, zone_name]

	# Pause the game tree.
	get_tree().paused = true

	# Animate: red flash -> fade to dark -> show text -> show buttons.
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)

	# Red flash.
	tween.tween_property(red_flash, "modulate:a", 0.6, 0.15)
	tween.tween_property(red_flash, "modulate:a", 0.0, 0.5)

	# Darken overlay.
	tween.parallel().tween_property(overlay, "modulate:a", 1.0, 0.8).set_delay(0.3)

	# Fade in "FALLEN" text.
	tween.tween_property(fallen_label, "modulate:a", 1.0, 1.0)

	# Fade in zone label.
	tween.tween_property(zone_label, "modulate:a", 1.0, 0.5)

	# Fade in buttons.
	tween.tween_property(button_container, "modulate:a", 1.0, 0.4)
	tween.tween_callback(func(): retry_button.grab_focus())


## Hide the death screen and unpause.
func hide_death() -> void:
	if not _is_showing:
		return
	_is_showing = false
	visible = false
	get_tree().paused = false

	# Reset alphas.
	overlay.modulate.a = 0.0
	red_flash.modulate.a = 0.0
	fallen_label.modulate.a = 0.0
	zone_label.modulate.a = 0.0
	button_container.modulate.a = 0.0


var is_showing: bool:
	get:
		return _is_showing


func _on_retry_pressed() -> void:
	retry_pressed.emit()
	hide_death()


func _on_abandon_pressed() -> void:
	quit_pressed.emit()
	hide_death()
	get_tree().change_scene_to_file("res://scenes/title_screen/title_screen.tscn")
