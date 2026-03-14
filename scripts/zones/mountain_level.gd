extends Node3D
## MountainLevel — the main gameplay scene that ties all systems together.
##
## Instantiates the player, HUD, death screen, pause menu, weather, wind,
## and zones. Connects signals between all systems (health, combat, stamina,
## rage, checkpoints, zone transitions) so they communicate correctly.

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

const PLAYER_SPAWN_POSITION := Vector3(0.0, 1.0, 0.0)
const KILL_FLOOR_Y: float = -50.0

# ---------------------------------------------------------------------------
# Preloaded scene paths
# ---------------------------------------------------------------------------

const PLAYER_SCENE: String = "res://scenes/player/player.tscn"
const HUD_SCENE: String = "res://scenes/ui/game_hud.tscn"
const DEATH_SCREEN_SCENE: String = "res://scenes/ui/death_screen.tscn"
const PAUSE_MENU_SCENE: String = "res://scenes/ui/pause_menu.tscn"
const ZONE_1_SCENE: String = "res://scenes/zones/zone_1/zone_1.tscn"

# ---------------------------------------------------------------------------
# Node references (populated in _ready)
# ---------------------------------------------------------------------------

var _player: CharacterBody3D
var _hud: CanvasLayer
var _death_screen: CanvasLayer
var _pause_menu: CanvasLayer
var _weather_system: WeatherSystem
var _wind_system: WindSystem
var _health_system: HealthSystem
var _rage_meter: RageMeter
var _combat_system: CombatSystem
var _blade_system: BladeSystem
var _rifle_system: RifleSystem
var _zones_container: Node3D
var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _kill_floor: Area3D


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	add_to_group("mountain_level")

	# Capture mouse.
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	# Build the scene hierarchy.
	_setup_environment()
	_setup_lighting()
	_setup_weather()
	_setup_wind()
	_setup_player()
	_setup_systems()
	_setup_hud()
	_setup_death_screen()
	_setup_pause_menu()
	_setup_zones()
	_setup_kill_floor()

	# Wire signals between all systems.
	_connect_signals()

	# Register systems with autoloads.
	_register_with_autoloads()

	# Save initial checkpoint at zone 1 spawn.
	var checkpoint := _get_checkpoint_system()
	if checkpoint:
		checkpoint.save_checkpoint(1, PLAYER_SPAWN_POSITION)

	# Show zone 1 on HUD.
	if _hud and _hud.has_method("show_zone"):
		_hud.show_zone(1)


# ---------------------------------------------------------------------------
# Environment setup
# ---------------------------------------------------------------------------

func _setup_environment() -> void:
	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"

	var env := Environment.new()

	# Sky.
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.5, 0.75)
	sky_mat.sky_horizon_color = Color(0.55, 0.6, 0.7)
	sky_mat.ground_bottom_color = Color(0.2, 0.18, 0.15)
	sky_mat.ground_horizon_color = Color(0.55, 0.6, 0.7)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY

	# Ambient light.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.6, 0.7, 0.9)
	env.ambient_light_energy = 0.5

	# Fog (disabled for Zone 1, WeatherSystem will control this).
	env.fog_enabled = false
	env.fog_density = 0.0
	env.fog_light_color = Color(0.7, 0.75, 0.8)

	# Tonemap.
	env.tonemap_mode = Environment.TONE_MAP_ACES
	env.tonemap_exposure = 1.0

	# SSAO for depth.
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 1.5

	_world_env.environment = env
	add_child(_world_env)


func _setup_lighting() -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.rotation_degrees = Vector3(-45.0, 30.0, 0.0)
	_sun.light_color = Color(1.0, 0.95, 0.85)
	_sun.light_energy = 1.2
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 200.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(_sun)


# ---------------------------------------------------------------------------
# Weather & Wind
# ---------------------------------------------------------------------------

func _setup_weather() -> void:
	_weather_system = WeatherSystem.new()
	_weather_system.name = "WeatherSystem"
	add_child(_weather_system)

	# Pass references to the weather system.
	_weather_system.directional_light = _sun
	_weather_system.world_environment = _world_env


func _setup_wind() -> void:
	_wind_system = WindSystem.new()
	_wind_system.name = "WindSystem"
	add_child(_wind_system)


# ---------------------------------------------------------------------------
# Player
# ---------------------------------------------------------------------------

func _setup_player() -> void:
	var player_scene := load(PLAYER_SCENE) as PackedScene
	if not player_scene:
		push_error("MountainLevel: Failed to load player scene")
		return

	_player = player_scene.instantiate() as CharacterBody3D
	_player.name = "Player"
	_player.position = PLAYER_SPAWN_POSITION
	_player.add_to_group("player")
	add_child(_player)

	# Register player with wind system.
	_wind_system.register_player(_player)


# ---------------------------------------------------------------------------
# Sub-systems (HealthSystem, RageMeter, CombatSystem on this node)
# ---------------------------------------------------------------------------

func _setup_systems() -> void:
	# Health system.
	_health_system = HealthSystem.new()
	_health_system.name = "HealthSystem"
	add_child(_health_system)

	# Rage meter.
	_rage_meter = RageMeter.new()
	_rage_meter.name = "RageMeter"
	add_child(_rage_meter)

	# Combat system with blade and rifle sub-systems.
	_blade_system = BladeSystem.new()
	_blade_system.name = "BladeSystem"
	add_child(_blade_system)

	_rifle_system = RifleSystem.new()
	_rifle_system.name = "RifleSystem"
	add_child(_rifle_system)

	_combat_system = CombatSystem.new()
	_combat_system.name = "CombatSystem"
	_combat_system.blade_system = _blade_system
	_combat_system.rifle_system = _rifle_system
	add_child(_combat_system)


# ---------------------------------------------------------------------------
# HUD
# ---------------------------------------------------------------------------

func _setup_hud() -> void:
	var hud_scene := load(HUD_SCENE) as PackedScene
	if not hud_scene:
		push_error("MountainLevel: Failed to load HUD scene")
		return

	_hud = hud_scene.instantiate() as CanvasLayer
	_hud.name = "GameHUD"
	add_child(_hud)


# ---------------------------------------------------------------------------
# Death Screen
# ---------------------------------------------------------------------------

func _setup_death_screen() -> void:
	var ds_scene := load(DEATH_SCREEN_SCENE) as PackedScene
	if not ds_scene:
		push_error("MountainLevel: Failed to load death screen scene")
		return

	_death_screen = ds_scene.instantiate() as CanvasLayer
	_death_screen.name = "DeathScreen"
	_death_screen.add_to_group("death_screen")
	add_child(_death_screen)


# ---------------------------------------------------------------------------
# Pause Menu
# ---------------------------------------------------------------------------

func _setup_pause_menu() -> void:
	var pm_scene := load(PAUSE_MENU_SCENE) as PackedScene
	if not pm_scene:
		push_error("MountainLevel: Failed to load pause menu scene")
		return

	_pause_menu = pm_scene.instantiate() as CanvasLayer
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)


# ---------------------------------------------------------------------------
# Zones
# ---------------------------------------------------------------------------

func _setup_zones() -> void:
	_zones_container = Node3D.new()
	_zones_container.name = "Zones"
	add_child(_zones_container)

	# Load Zone 1 by default.
	var zone_1_scene := load(ZONE_1_SCENE) as PackedScene
	if zone_1_scene:
		var zone_1 := zone_1_scene.instantiate()
		zone_1.name = "Zone1"
		_zones_container.add_child(zone_1)
	else:
		push_error("MountainLevel: Failed to load Zone 1 scene")


# ---------------------------------------------------------------------------
# Kill Floor
# ---------------------------------------------------------------------------

func _setup_kill_floor() -> void:
	var kill_zones := Node3D.new()
	kill_zones.name = "KillZones"
	add_child(kill_zones)

	_kill_floor = Area3D.new()
	_kill_floor.name = "KillFloor"
	_kill_floor.collision_layer = LAYER_KILL_ZONE_VALUE
	_kill_floor.collision_mask = 1  # Player layer
	_kill_floor.monitoring = true
	_kill_floor.position.y = KILL_FLOOR_Y

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1000.0, 1.0, 1000.0)
	col.shape = box
	_kill_floor.add_child(col)

	_kill_floor.body_entered.connect(_on_kill_floor_body_entered)
	kill_zones.add_child(_kill_floor)

## Kill zone layer value (layer 7 = bit 6 = 64).
const LAYER_KILL_ZONE_VALUE: int = 64


# ---------------------------------------------------------------------------
# Signal Wiring
# ---------------------------------------------------------------------------

func _connect_signals() -> void:
	# --- Health System signals ---
	if _health_system:
		_health_system.player_died.connect(_on_player_died)
		_health_system.health_changed.connect(_on_health_changed)
		_health_system.damage_taken.connect(_on_damage_taken)

	# --- Player signals ---
	if _player:
		var controller := _player as PlayerController
		if controller:
			controller.player_died.connect(_on_player_controller_died)
			controller.health_changed.connect(_on_player_health_changed)

	# --- Rage Meter signals ---
	if _rage_meter:
		_rage_meter.rage_changed.connect(_on_rage_changed)
		_rage_meter.rage_full.connect(_on_rage_full)

	# --- ODM System signals ---
	var odm := _player.get_node_or_null("ODMSystem") as ODMSystem if _player else null
	if odm:
		odm.gas_changed.connect(_on_gas_changed)

	# --- Blade System signals ---
	if _blade_system:
		_blade_system.blade_used.connect(_on_blade_used)
		_blade_system.blade_broken.connect(_on_blade_broken)

	# --- Rifle System signals ---
	if _rifle_system:
		_rifle_system.ammo_changed.connect(_on_ammo_changed)
		_rifle_system.rifle_picked_up.connect(_on_rifle_picked_up)
		_rifle_system.rifle_empty.connect(_on_rifle_empty)

	# --- Climbing / Stamina signals ---
	var climbing := _player.get_node_or_null("ClimbingSystem") as ClimbingSystem if _player else null
	if climbing:
		climbing.stamina_changed.connect(_on_stamina_changed)

	# --- Death Screen signals ---
	if _death_screen:
		if _death_screen.has_signal("retry_pressed"):
			_death_screen.retry_pressed.connect(_on_retry_pressed)

	# --- Pause Menu signals ---
	if _pause_menu:
		if _pause_menu.has_signal("retry_pressed"):
			_pause_menu.retry_pressed.connect(_on_retry_pressed)

	# --- Zone Manager signals (autoload) ---
	var zone_mgr := _get_zone_manager()
	if zone_mgr:
		zone_mgr.zone_changed.connect(_on_zone_changed)

	# --- Checkpoint System signals (autoload) ---
	var checkpoint := _get_checkpoint_system()
	if checkpoint:
		checkpoint.respawning.connect(_on_respawning)


# ---------------------------------------------------------------------------
# Register with Autoloads
# ---------------------------------------------------------------------------

func _register_with_autoloads() -> void:
	# Zone Manager.
	var zone_mgr := _get_zone_manager()
	if zone_mgr:
		zone_mgr.register_player(_player)

	# Checkpoint System.
	var checkpoint := _get_checkpoint_system()
	if checkpoint:
		checkpoint.register_player(_player)
		checkpoint.register_health_system(_health_system)
		checkpoint.register_blade_system(_blade_system)
		var odm := _player.get_node_or_null("ODMSystem") as ODMSystem if _player else null
		if odm:
			checkpoint.register_odm_system(odm)
		checkpoint.register_rage_meter(_rage_meter)


# ---------------------------------------------------------------------------
# Signal Callbacks — Health & Death
# ---------------------------------------------------------------------------

func _on_player_died() -> void:
	_show_death_screen()


func _on_player_controller_died() -> void:
	# The PlayerController also emits player_died — trigger HealthSystem death.
	if _health_system and not _health_system.is_dead:
		_health_system.take_damage(99, HealthSystem.DamageSource.GENERIC)
	else:
		_show_death_screen()


func _on_health_changed(current: int, max_hp: int) -> void:
	# Update HUD health display if needed (HUD uses visual damage states).
	pass


func _on_player_health_changed(_current: int, _max_hp: int) -> void:
	pass


func _on_damage_taken(amount: int, source: HealthSystem.DamageSource) -> void:
	# Feed damage events to rage meter.
	if _rage_meter:
		_rage_meter.on_damage_taken()
		if _health_system and _health_system.is_near_death():
			_rage_meter.on_near_death()


func _show_death_screen() -> void:
	if _death_screen and _death_screen.has_method("show_death"):
		var zone_mgr := _get_zone_manager()
		var zone: int = zone_mgr.current_zone if zone_mgr else 1
		_death_screen.show_death(zone)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


# ---------------------------------------------------------------------------
# Signal Callbacks — Respawn
# ---------------------------------------------------------------------------

func _on_retry_pressed() -> void:
	var checkpoint := _get_checkpoint_system()
	if checkpoint and checkpoint.has_checkpoint():
		checkpoint.respawn()
	else:
		# No checkpoint — reset to spawn.
		_reset_player_to_spawn()

	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_respawning(zone_number: int) -> void:
	# Reposition player is handled by CheckpointSystem._restore_state.
	# Reset player state machine.
	if _player:
		var controller := _player as PlayerController
		if controller:
			controller.health = controller.max_health
			if controller.current_state == PlayerStates.State.DEAD:
				# Force back to grounded (bypass transition validation).
				controller.current_state = PlayerStates.State.GROUNDED

	# Update HUD.
	if _hud and _hud.has_method("show_zone"):
		_hud.show_zone(zone_number)

	# Update weather.
	if _weather_system:
		_weather_system.set_zone_weather(zone_number)


func _reset_player_to_spawn() -> void:
	if _player:
		_player.global_position = PLAYER_SPAWN_POSITION
		_player.velocity = Vector3.ZERO
		var controller := _player as PlayerController
		if controller:
			controller.health = controller.max_health
			controller.current_state = PlayerStates.State.GROUNDED
	if _health_system:
		_health_system.reset()


# ---------------------------------------------------------------------------
# Signal Callbacks — Zone
# ---------------------------------------------------------------------------

func _on_zone_changed(zone_number: int) -> void:
	if _hud and _hud.has_method("show_zone"):
		_hud.show_zone(zone_number)


# ---------------------------------------------------------------------------
# Signal Callbacks — HUD Updates
# ---------------------------------------------------------------------------

func _on_gas_changed(current: float, max_gas: float) -> void:
	if _hud and _hud.has_method("update_gas"):
		_hud.update_gas(current, max_gas)


func _on_rage_changed(current: float, max_rage: float) -> void:
	if _hud and _hud.has_method("update_rage"):
		_hud.update_rage(current, max_rage)


func _on_rage_full() -> void:
	pass  # Visual effect could trigger here.


func _on_blade_used(_remaining_strikes: int) -> void:
	_update_hud_blades()


func _on_blade_broken(_pairs_remaining: int) -> void:
	_update_hud_blades()


func _update_hud_blades() -> void:
	if _hud and _hud.has_method("update_blades") and _blade_system:
		# Count total available pairs (current + remaining).
		var total: int = _blade_system.pairs_remaining
		if _blade_system.current_pair_strikes > 0:
			total += 1
		_hud.update_blades(total)


func _on_ammo_changed(current: int) -> void:
	if _hud and _hud.has_method("update_ammo"):
		_hud.update_ammo(current, _rifle_system.has_rifle if _rifle_system else false)


func _on_rifle_picked_up() -> void:
	if _hud and _hud.has_method("update_ammo") and _rifle_system:
		_hud.update_ammo(_rifle_system.ammo, true)


func _on_rifle_empty() -> void:
	if _hud and _hud.has_method("update_ammo"):
		_hud.update_ammo(0, false)


func _on_stamina_changed(_current: float, _max_stamina: float) -> void:
	# Stamina is displayed implicitly via climbing behavior.
	# Could add a stamina bar to HUD here in the future.
	pass


# ---------------------------------------------------------------------------
# Kill Floor
# ---------------------------------------------------------------------------

func _on_kill_floor_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		if body.has_method("on_kill_zone_entered"):
			body.on_kill_zone_entered()
		elif _health_system:
			_health_system.take_damage(99, HealthSystem.DamageSource.FALL_LETHAL)


# ---------------------------------------------------------------------------
# HUD Crosshair polling (every frame)
# ---------------------------------------------------------------------------

func _process(_delta: float) -> void:
	# Update crosshair target indicator.
	if _hud and _hud.has_method("update_crosshair") and _player:
		var odm := _player.get_node_or_null("ODMSystem") as ODMSystem
		if odm:
			_hud.update_crosshair(odm.has_valid_target())


# ---------------------------------------------------------------------------
# Autoload lookups
# ---------------------------------------------------------------------------

func _get_zone_manager() -> Node:
	return get_node_or_null("/root/ZoneManager")


func _get_checkpoint_system() -> Node:
	return get_node_or_null("/root/CheckpointSystem")
