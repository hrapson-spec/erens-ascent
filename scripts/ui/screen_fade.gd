extends CanvasLayer
## Full-screen fade overlay for scene transitions.
##
## Autoloaded singleton. Call fade_to_black() / fade_from_black() from anywhere
## via ScreenFade.fade_to_black(0.5) etc.

signal fade_finished

var _color_rect: ColorRect
var _tween: Tween


func _ready() -> void:
	layer = 100  # Render above everything else.
	_color_rect = ColorRect.new()
	_color_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_color_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_color_rect)


## Fade the screen to opaque black over [param duration] seconds.
func fade_to_black(duration: float = 0.5) -> void:
	_kill_tween()
	_color_rect.mouse_filter = Control.MOUSE_FILTER_STOP  # Block clicks during fade.
	_tween = create_tween()
	_tween.tween_property(_color_rect, "color:a", 1.0, duration)
	_tween.tween_callback(_on_fade_done)
	await _tween.finished


## Fade from opaque black back to transparent over [param duration] seconds.
func fade_from_black(duration: float = 0.5) -> void:
	_kill_tween()
	_color_rect.color.a = 1.0
	_tween = create_tween()
	_tween.tween_property(_color_rect, "color:a", 0.0, duration)
	_tween.tween_callback(_on_fade_done)
	await _tween.finished


func _on_fade_done() -> void:
	_color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_finished.emit()


func _kill_tween() -> void:
	if _tween and _tween.is_running():
		_tween.kill()
	_tween = null
