class_name WeatherSystem
extends Node3D
## Per-zone weather controller added to the MountainLevel scene.
##
## Manages directional light, fog, ambient light, and particle effects that
## change smoothly when the player crosses a zone boundary. Also exposes
## get_surface_type() so StaminaManager can query ice/rock conditions.
##
## Expected scene layout — the exported nodes must be siblings or children
## of this node in the MountainLevel scene:
##   - DirectionalLight3D (sun)
##   - WorldEnvironment   (holds the Environment resource)

# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal weather_changed(zone_number: int)

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

## Duration of the crossfade between zone weathers (seconds).
const TRANSITION_DURATION: float = 3.0

## Surface type constants matching StaminaManager.SurfaceType.
const SURFACE_ROCK: int = 0  # StaminaManager.SurfaceType.ROCK
const SURFACE_ICE: int = 2   # StaminaManager.SurfaceType.ICE

# ---------------------------------------------------------------------------
# Zone weather presets
# ---------------------------------------------------------------------------

## Each preset is a Dictionary with the visual parameters for one zone.
## Fields:
##   sun_angle      — X rotation of the DirectionalLight3D (degrees)
##   sun_color      — Color of the DirectionalLight3D
##   sun_energy     — Energy of the DirectionalLight3D
##   ambient_color  — Ambient light color on the Environment
##   ambient_energy — Ambient light energy
##   fog_enabled    — Whether volumetric/distance fog is on
##   fog_density    — Fog density value
##   fog_color      — Fog color
##   surface_type   — int matching StaminaManager.SurfaceType

const ZONE_PRESETS: Dictionary = {
	1: {
		"sun_angle": -45.0,
		"sun_color": Color(1.0, 0.95, 0.85),
		"sun_energy": 1.2,
		"ambient_color": Color(0.6, 0.7, 0.9),
		"ambient_energy": 0.5,
		"fog_enabled": false,
		"fog_density": 0.0,
		"fog_color": Color(0.7, 0.75, 0.8),
		"surface_type": SURFACE_ROCK,
	},
	2: {
		"sun_angle": -40.0,
		"sun_color": Color(0.85, 0.85, 0.9),
		"sun_energy": 0.8,
		"ambient_color": Color(0.55, 0.6, 0.7),
		"ambient_energy": 0.4,
		"fog_enabled": true,
		"fog_density": 0.02,
		"fog_color": Color(0.7, 0.75, 0.8),
		"surface_type": SURFACE_ROCK,
	},
	3: {
		"sun_angle": -35.0,
		"sun_color": Color(0.8, 0.85, 0.95),
		"sun_energy": 0.6,
		"ambient_color": Color(0.5, 0.55, 0.7),
		"ambient_energy": 0.35,
		"fog_enabled": true,
		"fog_density": 0.04,
		"fog_color": Color(0.75, 0.8, 0.85),
		"surface_type": SURFACE_ICE,
	},
	4: {
		"sun_angle": -30.0,
		"sun_color": Color(0.6, 0.65, 0.75),
		"sun_energy": 0.3,
		"ambient_color": Color(0.35, 0.4, 0.5),
		"ambient_energy": 0.2,
		"fog_enabled": true,
		"fog_density": 0.08,
		"fog_color": Color(0.6, 0.65, 0.7),
		"surface_type": SURFACE_ICE,
	},
	5: {
		"sun_angle": -50.0,
		"sun_color": Color(1.0, 0.6, 0.3),
		"sun_energy": 1.0,
		"ambient_color": Color(0.8, 0.4, 0.2),
		"ambient_energy": 0.6,
		"fog_enabled": true,
		"fog_density": 0.03,
		"fog_color": Color(0.9, 0.5, 0.3),
		"surface_type": SURFACE_ROCK,
	},
}

# ---------------------------------------------------------------------------
# Exports
# ---------------------------------------------------------------------------

@export var directional_light: DirectionalLight3D
@export var world_environment: WorldEnvironment

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

## Current zone whose weather is fully applied (or being transitioned to).
var _current_zone: int = 1

## Transition interpolation progress (0.0 = old preset, 1.0 = new preset).
var _transition_t: float = 1.0

## Preset we are transitioning FROM.
var _from_preset: Dictionary = {}

## Preset we are transitioning TO.
var _to_preset: Dictionary = {}

## Whether a transition is currently in progress.
var _transitioning: bool = false

## Particle nodes created at runtime.
var _snow_particles: GPUParticles3D = null
var _heavy_snow_particles: GPUParticles3D = null
var _steam_particles: GPUParticles3D = null


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _ready() -> void:
	# Apply zone 1 weather immediately.
	_from_preset = ZONE_PRESETS[1]
	_to_preset = ZONE_PRESETS[1]
	_current_zone = 1
	_transition_t = 1.0
	_apply_preset(ZONE_PRESETS[1])

	_create_particle_systems()

	# Connect to ZoneManager once the tree is ready.
	call_deferred("_connect_zone_manager")


func _process(delta: float) -> void:
	if not _transitioning:
		return

	_transition_t += delta / TRANSITION_DURATION
	if _transition_t >= 1.0:
		_transition_t = 1.0
		_transitioning = false

	_interpolate_presets(_from_preset, _to_preset, _transition_t)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

## Returns the surface type for the current zone.
## 0 = ROCK (zones 1, 2, 5), 2 = ICE (zones 3, 4).
func get_surface_type() -> int:
	var preset: Dictionary = ZONE_PRESETS.get(_current_zone, ZONE_PRESETS[1])
	return preset.get("surface_type", SURFACE_ROCK)


## Manually trigger a weather transition to a specific zone (used by
## checkpoint respawn or testing).
func set_zone_weather(zone_number: int) -> void:
	if not ZONE_PRESETS.has(zone_number):
		return
	_start_transition(zone_number)


# ---------------------------------------------------------------------------
# Signal connections
# ---------------------------------------------------------------------------

func _connect_zone_manager() -> void:
	var zone_mgr := get_node_or_null("/root/ZoneManager")
	if zone_mgr:
		zone_mgr.zone_changed.connect(_on_zone_changed)


func _on_zone_changed(zone_number: int) -> void:
	_start_transition(zone_number)


# ---------------------------------------------------------------------------
# Transition logic
# ---------------------------------------------------------------------------

func _start_transition(zone_number: int) -> void:
	if not ZONE_PRESETS.has(zone_number):
		return

	_from_preset = ZONE_PRESETS.get(_current_zone, ZONE_PRESETS[1])
	_to_preset = ZONE_PRESETS[zone_number]
	_current_zone = zone_number
	_transition_t = 0.0
	_transitioning = true

	_update_particles(zone_number)
	weather_changed.emit(zone_number)


# ---------------------------------------------------------------------------
# Preset application
# ---------------------------------------------------------------------------

## Apply a preset instantly (no interpolation).
func _apply_preset(preset: Dictionary) -> void:
	_apply_sun(preset)
	_apply_fog(preset)
	_apply_ambient(preset)


## Interpolate between two presets at time t (0.0–1.0).
func _interpolate_presets(from: Dictionary, to: Dictionary, t: float) -> void:
	if directional_light:
		var from_angle: float = from.get("sun_angle", -45.0)
		var to_angle: float = to.get("sun_angle", -45.0)
		directional_light.rotation_degrees.x = lerpf(from_angle, to_angle, t)

		var from_color: Color = from.get("sun_color", Color.WHITE)
		var to_color: Color = to.get("sun_color", Color.WHITE)
		directional_light.light_color = from_color.lerp(to_color, t)

		var from_energy: float = from.get("sun_energy", 1.0)
		var to_energy: float = to.get("sun_energy", 1.0)
		directional_light.light_energy = lerpf(from_energy, to_energy, t)

	if world_environment and world_environment.environment:
		var env: Environment = world_environment.environment

		# Fog
		var to_fog_enabled: bool = to.get("fog_enabled", false)
		var from_density: float = from.get("fog_density", 0.0)
		var to_density: float = to.get("fog_density", 0.0)
		var current_density: float = lerpf(from_density, to_density, t)

		env.fog_enabled = current_density > 0.001 or to_fog_enabled
		env.fog_density = current_density

		var from_fog_color: Color = from.get("fog_color", Color(0.7, 0.75, 0.8))
		var to_fog_color: Color = to.get("fog_color", Color(0.7, 0.75, 0.8))
		env.fog_light_color = from_fog_color.lerp(to_fog_color, t)

		# Ambient light
		var from_ambient: Color = from.get("ambient_color", Color(0.6, 0.7, 0.9))
		var to_ambient: Color = to.get("ambient_color", Color(0.6, 0.7, 0.9))
		env.ambient_light_color = from_ambient.lerp(to_ambient, t)

		var from_amb_energy: float = from.get("ambient_energy", 0.5)
		var to_amb_energy: float = to.get("ambient_energy", 0.5)
		env.ambient_light_energy = lerpf(from_amb_energy, to_amb_energy, t)


func _apply_sun(preset: Dictionary) -> void:
	if not directional_light:
		return
	directional_light.rotation_degrees.x = preset.get("sun_angle", -45.0)
	directional_light.light_color = preset.get("sun_color", Color.WHITE)
	directional_light.light_energy = preset.get("sun_energy", 1.0)


func _apply_fog(preset: Dictionary) -> void:
	if not world_environment or not world_environment.environment:
		return
	var env: Environment = world_environment.environment
	env.fog_enabled = preset.get("fog_enabled", false)
	env.fog_density = preset.get("fog_density", 0.0)
	env.fog_light_color = preset.get("fog_color", Color(0.7, 0.75, 0.8))


func _apply_ambient(preset: Dictionary) -> void:
	if not world_environment or not world_environment.environment:
		return
	var env: Environment = world_environment.environment
	env.ambient_light_color = preset.get("ambient_color", Color(0.6, 0.7, 0.9))
	env.ambient_light_energy = preset.get("ambient_energy", 0.5)


# ---------------------------------------------------------------------------
# Particle systems
# ---------------------------------------------------------------------------

func _create_particle_systems() -> void:
	# Snow (Zone 3) — moderate snowfall.
	_snow_particles = GPUParticles3D.new()
	_snow_particles.name = "SnowParticles"
	_snow_particles.emitting = false
	_snow_particles.amount = 500
	_snow_particles.lifetime = 6.0
	_snow_particles.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	_snow_particles.process_material = _create_snow_material(false)
	add_child(_snow_particles)

	# Heavy snow (Zone 4) — blizzard.
	_heavy_snow_particles = GPUParticles3D.new()
	_heavy_snow_particles.name = "HeavySnowParticles"
	_heavy_snow_particles.emitting = false
	_heavy_snow_particles.amount = 2000
	_heavy_snow_particles.lifetime = 4.0
	_heavy_snow_particles.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	_heavy_snow_particles.process_material = _create_snow_material(true)
	add_child(_heavy_snow_particles)

	# Steam (Zone 5) — volcanic vents.
	_steam_particles = GPUParticles3D.new()
	_steam_particles.name = "SteamParticles"
	_steam_particles.emitting = false
	_steam_particles.amount = 300
	_steam_particles.lifetime = 5.0
	_steam_particles.visibility_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 30, 60))
	_steam_particles.process_material = _create_steam_material()
	add_child(_steam_particles)


func _create_snow_material(heavy: bool) -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, -1, 0)
	mat.spread = 20.0 if not heavy else 45.0
	mat.initial_velocity_min = 2.0 if not heavy else 4.0
	mat.initial_velocity_max = 4.0 if not heavy else 8.0
	mat.gravity = Vector3(0, -2.0, 0) if not heavy else Vector3(-3.0, -3.0, 0)
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(30.0, 0.5, 30.0)
	mat.scale_min = 0.02 if not heavy else 0.03
	mat.scale_max = 0.05 if not heavy else 0.08
	mat.color = Color(0.9, 0.92, 1.0, 0.8)
	return mat


func _create_steam_material() -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 30.0
	mat.initial_velocity_min = 1.0
	mat.initial_velocity_max = 3.0
	mat.gravity = Vector3(0, 0.5, 0)
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(20.0, 0.5, 20.0)
	mat.scale_min = 0.3
	mat.scale_max = 0.8
	mat.color = Color(0.9, 0.85, 0.7, 0.4)
	return mat


## Enable/disable the appropriate particle systems for a given zone.
func _update_particles(zone_number: int) -> void:
	_snow_particles.emitting = (zone_number == 3)
	_heavy_snow_particles.emitting = (zone_number == 4)
	_steam_particles.emitting = (zone_number == 5)
