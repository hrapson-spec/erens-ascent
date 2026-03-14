extends CanvasLayer
## Title screen — dark, moody. "EREN'S ASCENT" with fog particles.
##
## BEGIN ASCENT transitions to the mountain level with a fade.
## QUIT exits the application.

const GAME_SCENE_PATH: String = "res://scenes/mountain_level/mountain_level.tscn"

@onready var begin_button: Button = %BeginButton
@onready var quit_button: Button = %QuitButton
@onready var fog_particles: GPUParticles2D = %FogParticles


func _ready() -> void:
	begin_button.pressed.connect(_on_begin_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	begin_button.grab_focus()

	# Let the mouse be visible on the title screen.
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_on_begin_pressed()
	elif event.is_action_pressed("ui_cancel"):
		_on_quit_pressed()


func _on_begin_pressed() -> void:
	# Disable buttons so they cannot be double-clicked.
	begin_button.disabled = true
	quit_button.disabled = true

	var fade := _get_screen_fade()
	if fade:
		await fade.fade_to_black(0.8)

	get_tree().change_scene_to_file(GAME_SCENE_PATH)


func _on_quit_pressed() -> void:
	var fade := _get_screen_fade()
	if fade:
		await fade.fade_to_black(0.4)
	get_tree().quit()


func _get_screen_fade() -> ScreenFade:
	return get_node_or_null("/root/ScreenFade") as ScreenFade
