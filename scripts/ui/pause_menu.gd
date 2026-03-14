extends CanvasLayer
## Pause menu overlay — toggled with Escape.
##
## Pauses the game tree. Cannot open during the death screen.
## process_mode = ALWAYS so it works while paused.

signal resume_pressed
signal retry_pressed
signal quit_pressed

@onready var overlay: ColorRect = %Overlay
@onready var paused_label: Label = %PausedLabel
@onready var resume_button: Button = %ResumeButton
@onready var retry_button: Button = %RetryButton
@onready var abandon_button: Button = %AbandonButton

var _is_open: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	resume_button.pressed.connect(_on_resume)
	retry_button.pressed.connect(_on_retry)
	abandon_button.pressed.connect(_on_abandon)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _is_open:
			_close()
		else:
			_open()
		get_viewport().set_input_as_handled()


var is_open: bool:
	get:
		return _is_open


func _open() -> void:
	# Do not open if the death screen is showing.
	var death_screen := _get_death_screen()
	if death_screen and death_screen.is_showing:
		return
	if _is_open:
		return

	_is_open = true
	visible = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	resume_button.grab_focus()


func _close() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	resume_pressed.emit()


func _on_resume() -> void:
	_close()


func _on_retry() -> void:
	retry_pressed.emit()
	_close()


func _on_abandon() -> void:
	quit_pressed.emit()
	_is_open = false
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://scenes/title_screen/title_screen.tscn")


func _get_death_screen() -> Node:
	# Look for a sibling or child DeathScreen in the scene tree.
	# Common pattern: both are children of the same UI root or level scene.
	var death := get_tree().get_first_node_in_group("death_screen")
	if death and death.has_method("is_showing"):
		return death
	# Fallback: walk up to parent and check siblings.
	var parent_node := get_parent()
	if parent_node:
		for child in parent_node.get_children():
			if child != self and child.has_method("show_death"):
				return child
	return null
