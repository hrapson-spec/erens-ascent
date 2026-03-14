extends CanvasLayer
## Minimal in-game HUD for Eren's Ascent.
##
## Displays gas gauge, blade counter, rage meter, zone indicator,
## crosshair, and ammo counter. All elements are muted and gritty.
## Connects to game systems via signals or direct polling.

const ZONE_NAMES: Dictionary = {
	1: "Treeline",
	2: "Rocky Slopes",
	3: "Ice Fields",
	4: "Death Zone",
	5: "Crater Rim",
}

const GAS_COLOR: Color = Color(0.35, 0.7, 0.7, 0.8)
const GAS_LOW_COLOR: Color = Color(0.7, 0.35, 0.25, 0.9)
const GAS_BG_COLOR: Color = Color(0.1, 0.1, 0.12, 0.5)
const RAGE_COLOR: Color = Color(0.7, 0.2, 0.08, 0.85)
const RAGE_FULL_COLOR: Color = Color(0.9, 0.4, 0.1, 1.0)
const RAGE_BG_COLOR: Color = Color(0.1, 0.1, 0.12, 0.5)
const BLADE_BRIGHT: Color = Color(0.8, 0.78, 0.72, 0.85)
const BLADE_DIM: Color = Color(0.3, 0.28, 0.25, 0.3)
const CROSSHAIR_NORMAL: Color = Color(0.85, 0.82, 0.78, 0.6)
const CROSSHAIR_TARGET: Color = Color(0.35, 0.7, 0.7, 0.9)
const AMMO_BRIGHT: Color = Color(0.8, 0.78, 0.72, 0.85)
const AMMO_DIM: Color = Color(0.3, 0.28, 0.25, 0.3)

const MAX_BLADE_PAIRS: int = 4
const MAX_AMMO: int = 5
const ZONE_DISPLAY_DURATION: float = 3.0
const LOW_GAS_THRESHOLD: float = 0.2

# --- Node references (populated in _ready) ---
var _gas_bar: ColorRect
var _gas_bg: ColorRect
var _rage_bar: ColorRect
var _rage_bg: ColorRect
var _blade_icons: Array[ColorRect] = []
var _ammo_dots: Array[ColorRect] = []
var _ammo_container: HBoxContainer
var _zone_label: Label
var _crosshair: ColorRect
var _crosshair_ring: ColorRect

# --- State ---
var _gas_ratio: float = 1.0
var _rage_ratio: float = 0.0
var _blade_pairs_available: int = 4
var _current_ammo: int = 0
var _has_rifle: bool = false
var _current_zone: int = 0
var _zone_timer: float = 0.0
var _zone_tween: Tween
var _gas_pulse_tween: Tween
var _rage_pulse_tween: Tween
var _has_grapple_target: bool = false


func _ready() -> void:
	layer = 10
	_build_hud()


func _process(delta: float) -> void:
	# Zone fade-out timer.
	if _zone_timer > 0.0:
		_zone_timer -= delta
		if _zone_timer <= 0.0:
			_fade_zone_label_out()

	# Gas low-pulse check.
	if _gas_ratio <= LOW_GAS_THRESHOLD and _gas_ratio > 0.0:
		if _gas_pulse_tween == null or not _gas_pulse_tween.is_running():
			_start_gas_pulse()
	else:
		_stop_gas_pulse()

	# Rage full-pulse check.
	if _rage_ratio >= 1.0:
		if _rage_pulse_tween == null or not _rage_pulse_tween.is_running():
			_start_rage_pulse()
	else:
		_stop_rage_pulse()


# ---------------------------------------------------------------------------
# Public API — call these from game systems
# ---------------------------------------------------------------------------

## Update gas gauge. [param current] and [param max_gas] are raw values.
func update_gas(current: float, max_gas: float) -> void:
	_gas_ratio = clampf(current / max_gas, 0.0, 1.0) if max_gas > 0.0 else 0.0
	_gas_bar.size.x = _gas_ratio * _gas_bg.size.x
	if _gas_ratio <= LOW_GAS_THRESHOLD:
		_gas_bar.color = GAS_LOW_COLOR
	else:
		_gas_bar.color = GAS_COLOR


## Update blade counter. [param pairs] is the number of available pairs (0-4).
## Include the current in-use pair if it has strikes remaining.
func update_blades(pairs: int) -> void:
	_blade_pairs_available = clampi(pairs, 0, MAX_BLADE_PAIRS)
	for i in range(MAX_BLADE_PAIRS):
		if i < _blade_pairs_available:
			_blade_icons[i].color = BLADE_BRIGHT
		else:
			_blade_icons[i].color = BLADE_DIM


## Update rage meter. [param current] and [param max_rage] are raw values.
func update_rage(current: float, max_rage: float) -> void:
	_rage_ratio = clampf(current / max_rage, 0.0, 1.0) if max_rage > 0.0 else 0.0
	var max_height: float = _rage_bg.size.y
	var filled_height: float = _rage_ratio * max_height
	_rage_bar.size.y = filled_height
	_rage_bar.position.y = _rage_bg.position.y + (max_height - filled_height)
	if _rage_ratio >= 1.0:
		_rage_bar.color = RAGE_FULL_COLOR
	else:
		_rage_bar.color = RAGE_COLOR


## Show zone indicator. [param zone] is the zone number (1-5).
func show_zone(zone: int) -> void:
	if zone == _current_zone:
		return
	_current_zone = zone
	var zone_name: String = ZONE_NAMES.get(zone, "Unknown")
	_zone_label.text = "Zone %d  —  %s" % [zone, zone_name]
	_zone_timer = ZONE_DISPLAY_DURATION

	# Fade in.
	if _zone_tween and _zone_tween.is_running():
		_zone_tween.kill()
	_zone_tween = create_tween()
	_zone_label.modulate.a = 0.0
	_zone_tween.tween_property(_zone_label, "modulate:a", 1.0, 0.6)


## Update crosshair state. [param has_target] true when an ODM anchor is in range.
func update_crosshair(has_target: bool) -> void:
	_has_grapple_target = has_target
	if has_target:
		_crosshair.color = CROSSHAIR_TARGET
		_crosshair_ring.visible = true
	else:
		_crosshair.color = CROSSHAIR_NORMAL
		_crosshair_ring.visible = false


## Update ammo display. [param ammo] is remaining rounds, [param equipped] whether rifle is held.
func update_ammo(ammo: int, equipped: bool) -> void:
	_current_ammo = ammo
	_has_rifle = equipped
	_ammo_container.visible = equipped
	if equipped:
		for i in range(MAX_AMMO):
			if i < ammo:
				_ammo_dots[i].color = AMMO_BRIGHT
			else:
				_ammo_dots[i].color = AMMO_DIM


# ---------------------------------------------------------------------------
# HUD construction — built in code to avoid external texture dependencies
# ---------------------------------------------------------------------------

func _build_hud() -> void:
	_build_gas_gauge()
	_build_blade_counter()
	_build_rage_meter()
	_build_zone_indicator()
	_build_crosshair()
	_build_ammo_counter()


func _build_gas_gauge() -> void:
	# Bottom-left: thin horizontal bar.
	# Background
	_gas_bg = ColorRect.new()
	_gas_bg.color = GAS_BG_COLOR
	_gas_bg.size = Vector2(200, 6)
	_gas_bg.position = Vector2(40, 1020)
	_gas_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gas_bg)

	# Fill bar
	_gas_bar = ColorRect.new()
	_gas_bar.color = GAS_COLOR
	_gas_bar.size = Vector2(200, 6)
	_gas_bar.position = Vector2(40, 1020)
	_gas_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gas_bar)

	# Label
	var gas_label := Label.new()
	gas_label.text = "GAS"
	gas_label.position = Vector2(40, 998)
	gas_label.add_theme_font_size_override("font_size", 11)
	gas_label.add_theme_color_override("font_color", Color(0.5, 0.48, 0.44, 0.5))
	gas_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gas_label)


func _build_blade_counter() -> void:
	# Bottom-left, below gas gauge: small rectangles representing blade pairs.
	var blade_container := HBoxContainer.new()
	blade_container.position = Vector2(40, 1040)
	blade_container.add_theme_constant_override("separation", 6)
	blade_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(blade_container)

	# Label
	var blade_label := Label.new()
	blade_label.text = "BLADES"
	blade_label.position = Vector2(40, 1030)
	blade_label.add_theme_font_size_override("font_size", 11)
	blade_label.add_theme_color_override("font_color", Color(0.5, 0.48, 0.44, 0.5))
	blade_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(blade_label)

	_blade_icons.clear()
	for i in range(MAX_BLADE_PAIRS):
		var icon := ColorRect.new()
		icon.color = BLADE_BRIGHT
		icon.custom_minimum_size = Vector2(24, 8)
		icon.size = Vector2(24, 8)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blade_container.add_child(icon)
		_blade_icons.append(icon)


func _build_rage_meter() -> void:
	# Bottom-right: vertical bar.
	# Background
	_rage_bg = ColorRect.new()
	_rage_bg.color = RAGE_BG_COLOR
	_rage_bg.size = Vector2(8, 160)
	_rage_bg.position = Vector2(1868, 880)
	_rage_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rage_bg)

	# Fill bar (grows upward from bottom)
	_rage_bar = ColorRect.new()
	_rage_bar.color = RAGE_COLOR
	_rage_bar.size = Vector2(8, 0)
	_rage_bar.position = Vector2(1868, 1040)
	_rage_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rage_bar)

	# Label
	var rage_label := Label.new()
	rage_label.text = "RAGE"
	rage_label.position = Vector2(1850, 1044)
	rage_label.add_theme_font_size_override("font_size", 11)
	rage_label.add_theme_color_override("font_color", Color(0.5, 0.48, 0.44, 0.5))
	rage_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rage_label)


func _build_zone_indicator() -> void:
	# Top-left: zone name text, fades in on change.
	_zone_label = Label.new()
	_zone_label.text = ""
	_zone_label.position = Vector2(40, 30)
	_zone_label.add_theme_font_size_override("font_size", 20)
	_zone_label.add_theme_color_override("font_color", Color(0.7, 0.65, 0.58, 0.7))
	_zone_label.modulate.a = 0.0
	_zone_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_zone_label)


func _build_crosshair() -> void:
	# Center: small dot, with an optional ring for target lock.
	# Dot
	_crosshair = ColorRect.new()
	_crosshair.color = CROSSHAIR_NORMAL
	_crosshair.size = Vector2(4, 4)
	_crosshair.position = Vector2(958, 538)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair)

	# Ring (visible only when ODM anchor in range) — built from 4 thin rects.
	_crosshair_ring = ColorRect.new()
	_crosshair_ring.color = Color(0.0, 0.0, 0.0, 0.0)  # Transparent container
	_crosshair_ring.size = Vector2(16, 16)
	_crosshair_ring.position = Vector2(952, 532)
	_crosshair_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_ring.visible = false
	add_child(_crosshair_ring)

	# Four tick marks around the dot.
	var tick_color := CROSSHAIR_TARGET
	var ticks: Array[Dictionary] = [
		{"pos": Vector2(6, 0), "size": Vector2(4, 2)},    # top
		{"pos": Vector2(6, 14), "size": Vector2(4, 2)},   # bottom
		{"pos": Vector2(0, 6), "size": Vector2(2, 4)},    # left
		{"pos": Vector2(14, 6), "size": Vector2(2, 4)},   # right
	]
	for t in ticks:
		var tick := ColorRect.new()
		tick.color = tick_color
		tick.size = t["size"]
		tick.position = t["pos"]
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair_ring.add_child(tick)


func _build_ammo_counter() -> void:
	# Bottom-center: dots representing remaining bullets. Only visible when rifle equipped.
	_ammo_container = HBoxContainer.new()
	_ammo_container.position = Vector2(920, 1050)
	_ammo_container.add_theme_constant_override("separation", 8)
	_ammo_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_container.visible = false
	add_child(_ammo_container)

	# Label above dots.
	var ammo_label := Label.new()
	ammo_label.text = "RIFLE"
	ammo_label.position = Vector2(920, 1034)
	ammo_label.add_theme_font_size_override("font_size", 11)
	ammo_label.add_theme_color_override("font_color", Color(0.5, 0.48, 0.44, 0.5))
	ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ammo_label)

	_ammo_dots.clear()
	for i in range(MAX_AMMO):
		var dot := ColorRect.new()
		dot.color = AMMO_BRIGHT
		dot.custom_minimum_size = Vector2(6, 6)
		dot.size = Vector2(6, 6)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ammo_container.add_child(dot)
		_ammo_dots.append(dot)


# ---------------------------------------------------------------------------
# Pulse / fade effects
# ---------------------------------------------------------------------------

func _fade_zone_label_out() -> void:
	if _zone_tween and _zone_tween.is_running():
		_zone_tween.kill()
	_zone_tween = create_tween()
	_zone_tween.tween_property(_zone_label, "modulate:a", 0.0, 1.0)


func _start_gas_pulse() -> void:
	if _gas_pulse_tween and _gas_pulse_tween.is_running():
		return
	_gas_pulse_tween = create_tween().set_loops()
	_gas_pulse_tween.tween_property(_gas_bar, "modulate:a", 0.4, 0.5)
	_gas_pulse_tween.tween_property(_gas_bar, "modulate:a", 1.0, 0.5)


func _stop_gas_pulse() -> void:
	if _gas_pulse_tween and _gas_pulse_tween.is_running():
		_gas_pulse_tween.kill()
		_gas_pulse_tween = null
		_gas_bar.modulate.a = 1.0


func _start_rage_pulse() -> void:
	if _rage_pulse_tween and _rage_pulse_tween.is_running():
		return
	_rage_pulse_tween = create_tween().set_loops()
	_rage_pulse_tween.tween_property(_rage_bar, "modulate:a", 0.5, 0.6)
	_rage_pulse_tween.tween_property(_rage_bar, "modulate:a", 1.0, 0.6)


func _stop_rage_pulse() -> void:
	if _rage_pulse_tween and _rage_pulse_tween.is_running():
		_rage_pulse_tween.kill()
		_rage_pulse_tween = null
		_rage_bar.modulate.a = 1.0
