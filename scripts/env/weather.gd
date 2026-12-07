extends Node
## Drives sky cloud/storm parameters, fog, snowfall, rain, lightning, and lighting
## in coordination with day_night.gd and day_night.gdshader.

signal weather_changed(new_weather: WeatherType)
signal snow_updated(intensity: float, wind: Vector3)
signal rain_updated(intensity: float, wind: Vector3)
signal lightning_struck(strength: float)

enum WeatherType {
    CLEAR,
    PARTLY_CLOUDY,
    FOG,
    OVERCAST,
    RAIN,
    SNOW,
    STORM,
    CUSTOM,
}

@export var world_environment: WorldEnvironment
@export var day_night: DirectionalLight3D
## Optional: assign your own GPUParticles3D for snow. If left empty, one is created automatically when snowing.
@export var snow_particles: GPUParticles3D
## Optional: assign your own GPUParticles3D for rain. If left empty, one is created automatically when raining.
@export var rain_particles: GPUParticles3D
## Optional: assign a Light3D for localized lightning flashes; otherwise day_night/environment flashes are used.
@export var lightning_light: Light3D

@export_group("Weather State")
@export var current_weather: WeatherType = WeatherType.PARTLY_CLOUDY
## Seconds taken to blend when changing weather presets.
@export_range(0.1, 60.0, 0.1) var transition_duration := 6.0
@export var auto_cycle := false
@export_range(10.0, 600.0, 1.0) var auto_cycle_interval := 90.0

@export_group("Wind")
@export var base_wind := Vector2(0.008, 0.003)
@export_range(0.0, 3.0, 0.05) var wind_gust_strength := 0.25

@export_group("Fog & Precipitation")
## Automatically enables Environment.fog_enabled when fog density rises above 0.
@export var auto_enable_env_fog := true
@export var fog_day_color := Color(0.76, 0.82, 0.88)
@export var fog_night_color := Color(0.08, 0.12, 0.20)
@export_range(200, 12000, 50) var snow_max_particles := 2500
@export var snow_box_extents := Vector3(36.0, 22.0, 36.0)
@export_range(500, 20000, 100) var rain_max_particles := 6000
@export var rain_box_extents := Vector3(34.0, 20.0, 34.0)

@export_group("Lightning")
@export var lightning_enabled := true
## Minimum storm intensity before lightning flashes can occur.
@export_range(0.1, 1.0, 0.05) var lightning_storm_threshold := 0.75
@export_range(0.5, 30.0, 0.25) var lightning_min_interval := 3.5
@export_range(1.0, 45.0, 0.25) var lightning_max_interval := 11.0
@export_range(0.1, 10.0, 0.1) var lightning_flash_energy := 4.5

## Current effective 2D wind velocity (useful for foliage or sky drift).
var wind_vector := Vector2(0.008, 0.003)
## Current 3D wind velocity in world units/sec (useful for snow/rain/particles).
var wind_velocity_3d := Vector3(1.2, 0.0, 0.5)
## Current light multiplier read by day_night.gd.
var light_mult := 1.0
## Current ambient boost from lightning (read by day_night.gd if supported).
var ambient_flash_boost := 0.0
## Current snow intensity from 0.0 (none) to 1.0 (heavy snow).
var snow_intensity := 0.0
## Current rain intensity from 0.0 (none) to 1.0 (heavy downpour).
var rain_intensity := 0.0
## Current fog density applied to Environment fog.
var fog_density := 0.0
## Current active lightning flash strength (0.0 when idle).
var lightning_flash := 0.0

var _sky_mat: ShaderMaterial
var _env: Environment
var _cycle_timer := 0.0
var _lightning_timer := 5.0
var _flash_remaining := 0.0
var _flash_duration := 0.18
var _flash_peak := 0.0
var _rng := RandomNumberGenerator.new()

# Current interpolated values
var _cloud_coverage := 0.35
var _cloud_softness := 0.15
var _cloud_scale := 0.25
var _storm := 0.0
var _wind_mult := 1.0
var _haze_mult := 1.0
var _cirrus_mult := 1.0
var _contrail_mult := 1.0
var _meteor_mult := 1.0
var _custom_targets := {}


func _ready() -> void:
    add_to_group("weather")
    _rng.randomize()
    _lightning_timer = _rng.randf_range(lightning_min_interval, lightning_max_interval)

    if day_night == null:
        day_night = get_tree().get_first_node_in_group("day_night") as DirectionalLight3D

    if world_environment == null and day_night:
        world_environment = day_night.world_environment
    if world_environment == null:
        world_environment = get_parent() as WorldEnvironment

    if world_environment and world_environment.environment:
        _env = world_environment.environment
        if _env.sky:
            _sky_mat = _env.sky.sky_material as ShaderMaterial

    if _sky_mat == null:
        push_warning("Weather: no ShaderMaterial found on sky; only lighting/fog/weather effects will update.")

    _setup_snow_particles()
    _setup_rain_particles()
    _setup_lightning_light()
    _custom_targets = _get_preset_targets(WeatherType.PARTLY_CLOUDY)
    set_weather(current_weather, true)


func _process(delta: float) -> void:
    if auto_cycle and current_weather != WeatherType.CUSTOM:
        _cycle_timer += delta
        if _cycle_timer >= auto_cycle_interval:
            _cycle_timer = 0.0
            # Cycle through standard presets (exclude CUSTOM at the end)
            var preset_count := WeatherType.size() - 1
            var next_idx := (int(current_weather) + 1) % preset_count
            set_weather(next_idx as WeatherType, false)

    var target := _get_preset_targets(current_weather)
    var blend := 1.0 if transition_duration <= 0.01 else 1.0 - exp(-delta * (4.0 / transition_duration))

    _cloud_coverage = lerpf(_cloud_coverage, target.coverage, blend)
    _cloud_softness = lerpf(_cloud_softness, target.softness, blend)
    _cloud_scale = lerpf(_cloud_scale, target.scale, blend)
    _storm = lerpf(_storm, target.storm, blend)
    light_mult = lerpf(light_mult, target.light_mult, blend)
    _wind_mult = lerpf(_wind_mult, target.wind_mult, blend)
    _haze_mult = lerpf(_haze_mult, target.haze_mult, blend)
    _cirrus_mult = lerpf(_cirrus_mult, target.cirrus_mult, blend)
    _contrail_mult = lerpf(_contrail_mult, target.contrail_mult, blend)
    _meteor_mult = lerpf(_meteor_mult, target.meteor_mult, blend)
    fog_density = lerpf(fog_density, target.fog_density, blend)
    snow_intensity = lerpf(snow_intensity, target.snow, blend)
    rain_intensity = lerpf(rain_intensity, target.rain, blend)

    var t_sec := Time.get_ticks_msec() * 0.001
    var gust := 1.0 + sin(t_sec * 0.65) * 0.5 * wind_gust_strength + cos(t_sec * 1.37) * 0.5 * wind_gust_strength
    wind_vector = base_wind * _wind_mult * maxf(gust, 0.1)
    wind_velocity_3d = Vector3(wind_vector.x * 160.0, 0.0, wind_vector.y * 160.0)

    _update_lightning(delta)
    _apply_to_world()
    _update_snow_particles()
    _update_rain_particles()


func set_weather(new_weather: WeatherType, instant := false) -> void:
    var changed := current_weather != new_weather
    current_weather = new_weather
    _cycle_timer = 0.0

    if new_weather != WeatherType.CUSTOM:
        _custom_targets = _get_preset_targets(new_weather).duplicate()

    if instant:
        var target := _get_preset_targets(current_weather)
        _cloud_coverage = target.coverage
        _cloud_softness = target.softness
        _cloud_scale = target.scale
        _storm = target.storm
        light_mult = target.light_mult
        _wind_mult = target.wind_mult
        _haze_mult = target.haze_mult
        _cirrus_mult = target.cirrus_mult
        _contrail_mult = target.contrail_mult
        _meteor_mult = target.meteor_mult
        fog_density = target.fog_density
        snow_intensity = target.snow
        rain_intensity = target.rain
        wind_vector = base_wind * _wind_mult
        wind_velocity_3d = Vector3(wind_vector.x * 160.0, 0.0, wind_vector.y * 160.0)
        _apply_to_world()
        _update_snow_particles()
        _update_rain_particles()

    if changed:
        weather_changed.emit(current_weather)


## Allows console commands or gameplay scripts to override a parameter without presets fighting it.
func set_custom_override(key: String, value: float, instant := true) -> void:
    if current_weather != WeatherType.CUSTOM:
        _custom_targets = _get_current_state_dict()
        current_weather = WeatherType.CUSTOM
        weather_changed.emit(current_weather)
    _custom_targets[key] = value
    if instant:
        match key:
            "snow":
                snow_intensity = value
                _update_snow_particles()
            "rain":
                rain_intensity = value
                _update_rain_particles()
            "fog_density":
                fog_density = value
                _apply_to_world()
            "storm":
                _storm = value
                _apply_to_world()


func trigger_lightning(strength := 1.0) -> void:
    _flash_peak = clampf(strength, 0.2, 2.0)
    _flash_duration = _rng.randf_range(0.12, 0.26)
    _flash_remaining = _flash_duration
    lightning_flash = _flash_peak
    lightning_struck.emit(_flash_peak)


func get_weather_name() -> String:
    match current_weather:
        WeatherType.CLEAR:
            return "Clear"
        WeatherType.PARTLY_CLOUDY:
            return "Partly Cloudy"
        WeatherType.FOG:
            return "Fog"
        WeatherType.OVERCAST:
            return "Overcast"
        WeatherType.RAIN:
            return "Rain"
        WeatherType.SNOW:
            return "Snow"
        WeatherType.STORM:
            return "Storm"
        WeatherType.CUSTOM:
            return "Custom"
        _:
            return "Unknown"


func _get_current_state_dict() -> Dictionary:
    return {
        "coverage": _cloud_coverage,
        "softness": _cloud_softness,
        "scale": _cloud_scale,
        "storm": _storm,
        "light_mult": light_mult,
        "wind_mult": _wind_mult,
        "haze_mult": _haze_mult,
        "cirrus_mult": _cirrus_mult,
        "contrail_mult": _contrail_mult,
        "meteor_mult": _meteor_mult,
        "fog_density": fog_density,
        "snow": snow_intensity,
        "rain": rain_intensity,
    }


func _get_preset_targets(w: WeatherType) -> Dictionary:
    if w == WeatherType.CUSTOM and not _custom_targets.is_empty():
        return _custom_targets

    match w:
        WeatherType.CLEAR:
            return {
                "coverage": 0.10,
                "softness": 0.12,
                "scale": 0.22,
                "storm": 0.0,
                "light_mult": 1.05,
                "wind_mult": 0.7,
                "haze_mult": 0.85,
                "cirrus_mult": 0.8,
                "contrail_mult": 1.2,
                "meteor_mult": 1.25,
                "fog_density": 0.0005,
                "snow": 0.0,
                "rain": 0.0,
            }
        WeatherType.PARTLY_CLOUDY:
            return {
                "coverage": 0.35,
                "softness": 0.15,
                "scale": 0.25,
                "storm": 0.0,
                "light_mult": 1.0,
                "wind_mult": 1.0,
                "haze_mult": 1.0,
                "cirrus_mult": 1.0,
                "contrail_mult": 1.0,
                "meteor_mult": 1.0,
                "fog_density": 0.001,
                "snow": 0.0,
                "rain": 0.0,
            }
        WeatherType.FOG:
            return {
                "coverage": 0.48,
                "softness": 0.28,
                "scale": 0.24,
                "storm": 0.1,
                "light_mult": 0.72,
                "wind_mult": 0.35,
                "haze_mult": 2.4,
                "cirrus_mult": 0.1,
                "contrail_mult": 0.0,
                "meteor_mult": 0.1,
                "fog_density": 0.032,
                "snow": 0.0,
                "rain": 0.0,
            }
        WeatherType.OVERCAST:
            return {
                "coverage": 0.78,
                "softness": 0.24,
                "scale": 0.30,
                "storm": 0.35,
                "light_mult": 0.65,
                "wind_mult": 1.25,
                "haze_mult": 1.25,
                "cirrus_mult": 0.25,
                "contrail_mult": 0.15,
                "meteor_mult": 0.2,
                "fog_density": 0.004,
                "snow": 0.0,
                "rain": 0.0,
            }
        WeatherType.RAIN:
            return {
                "coverage": 0.88,
                "softness": 0.28,
                "scale": 0.34,
                "storm": 0.65,
                "light_mult": 0.45,
                "wind_mult": 1.65,
                "haze_mult": 1.4,
                "cirrus_mult": 0.0,
                "contrail_mult": 0.0,
                "meteor_mult": 0.05,
                "fog_density": 0.011,
                "snow": 0.0,
                "rain": 0.75,
            }
        WeatherType.SNOW:
            return {
                "coverage": 0.82,
                "softness": 0.26,
                "scale": 0.28,
                "storm": 0.25,
                "light_mult": 0.78,
                "wind_mult": 1.15,
                "haze_mult": 1.65,
                "cirrus_mult": 0.15,
                "contrail_mult": 0.0,
                "meteor_mult": 0.15,
                "fog_density": 0.016,
                "snow": 1.0,
                "rain": 0.0,
            }
        WeatherType.STORM:
            return {
                "coverage": 0.96,
                "softness": 0.32,
                "scale": 0.38,
                "storm": 1.0,
                "light_mult": 0.25,
                "wind_mult": 2.3,
                "haze_mult": 1.5,
                "cirrus_mult": 0.0,
                "contrail_mult": 0.0,
                "meteor_mult": 0.0,
                "fog_density": 0.019,
                "snow": 0.0,
                "rain": 1.0,
            }
        _:
            return _get_preset_targets(WeatherType.PARTLY_CLOUDY)


func _update_lightning(delta: float) -> void:
    if _flash_remaining > 0.0:
        _flash_remaining = maxf(_flash_remaining - delta, 0.0)
        var norm := _flash_remaining / maxf(_flash_duration, 0.01)
        var flicker := 0.55 + 0.45 * absf(sin(norm * PI * 3.0))
        lightning_flash = _flash_peak * norm * flicker
    else:
        lightning_flash = 0.0

    if not lightning_enabled or _storm < lightning_storm_threshold:
        return

    _lightning_timer -= delta
    if _lightning_timer <= 0.0:
        var min_i := minf(lightning_min_interval, lightning_max_interval)
        var max_i := maxf(lightning_min_interval, lightning_max_interval)
        _lightning_timer = _rng.randf_range(min_i, max_i)
        trigger_lightning(_rng.randf_range(0.65, 1.25))


func _setup_lightning_light() -> void:
    if lightning_light == null:
        var l := OmniLight3D.new()
        l.name = "LightningFlashLight"
        l.light_color = Color(0.78, 0.86, 1.0)
        l.light_energy = 0.0
        l.omni_range = 120.0
        l.position = Vector3(0.0, 35.0, 0.0)
        add_child(l)
        lightning_light = l


func _set_sky_param(param_name: StringName, value: Variant) -> void:
    if _sky_mat:
        _sky_mat.set_shader_parameter(param_name, value)


func _apply_to_world() -> void:
    var flash_boost := lightning_flash * lightning_flash_energy
    ambient_flash_boost = flash_boost * 0.45

    if day_night:
        day_night.weather_light_mult = light_mult + flash_boost * 0.65
        if "weather_ambient_boost" in day_night:
            day_night.weather_ambient_boost = ambient_flash_boost

    if lightning_light:
        lightning_light.light_energy = flash_boost * 18.0
        var cam := get_viewport().get_camera_3d() if get_viewport() else null
        if cam and lightning_flash > 0.01:
            lightning_light.global_position = cam.global_position + Vector3(0.0, 28.0, 0.0)

    var day_factor := 0.65
    if day_night:
        var sun_dir: Vector3 = day_night.get_sun_dir(day_night.time_of_day)
        day_factor = smoothstep(-0.15, 0.2, sun_dir.y)

    var active_fog_color := fog_night_color.lerp(fog_day_color, day_factor)
    if lightning_flash > 0.01:
        active_fog_color = active_fog_color.lerp(Color(0.75, 0.84, 1.0), clampf(lightning_flash * 0.5, 0.0, 0.75))

    if _sky_mat:
        _set_sky_param(&"cloud_coverage", _cloud_coverage)
        _set_sky_param(&"cloud_softness", _cloud_softness)
        _set_sky_param(&"cloud_scale", _cloud_scale)
        _set_sky_param(&"cloud_wind", wind_vector)
        _set_sky_param(&"storm", clampf(_storm - lightning_flash * 0.45, 0.0, 1.0))

        var base_haze := float(day_night.base_day_haze) if day_night else 0.35
        var base_cir := float(day_night.base_cirrus) if day_night else 0.35
        var base_con := float(day_night.base_contrails) if day_night else 0.25
        var base_met := float(day_night.base_meteor_freq) if day_night else 0.25

        _set_sky_param(&"day_haze_strength", base_haze * _haze_mult)
        _set_sky_param(&"cirrus_strength", base_cir * _cirrus_mult)
        _set_sky_param(&"contrail_strength", base_con * _contrail_mult)
        _set_sky_param(&"meteor_frequency", clampf(base_met * _meteor_mult, 0.0, 1.0))

    if _env:
        if auto_enable_env_fog and fog_density > 0.0008 and not _env.fog_enabled:
            _env.fog_enabled = true
        if _env.fog_enabled:
            _env.fog_density = fog_density
            _env.fog_light_color = active_fog_color
        if _env.volumetric_fog_enabled:
            _env.volumetric_fog_density = fog_density * 2.5
            _env.volumetric_fog_albedo = active_fog_color
        if lightning_flash > 0.01 and (day_night == null or not ("weather_ambient_boost" in day_night)):
            _env.ambient_light_energy += ambient_flash_boost


func _setup_snow_particles() -> void:
    if snow_particles != null:
        return

    var p := GPUParticles3D.new()
    p.name = "SnowParticles"
    p.amount = snow_max_particles
    p.lifetime = 4.5
    p.preprocess = 1.5
    p.visibility_aabb = AABB(
        Vector3(-snow_box_extents.x, -snow_box_extents.y, -snow_box_extents.z),
        snow_box_extents * 2.0
    )

    var mat := ParticleProcessMaterial.new()
    mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
    mat.emission_box_extents = Vector3(snow_box_extents.x * 0.5, 1.0, snow_box_extents.z * 0.5)
    mat.direction = Vector3(0.0, -1.0, 0.0)
    mat.spread = 18.0
    mat.initial_velocity_min = 1.8
    mat.initial_velocity_max = 3.2
    mat.gravity = Vector3(0.0, -1.4, 0.0)
    mat.turbulence_enabled = true
    mat.turbulence_noise_strength = 0.8
    mat.turbulence_noise_scale = 3.0
    p.process_material = mat

    var mesh := QuadMesh.new()
    mesh.size = Vector2(0.08, 0.08)

    var draw_mat := StandardMaterial3D.new()
    draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    draw_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.85)
    mesh.material = draw_mat
    p.draw_pass_1 = mesh

    p.emitting = false
    add_child(p)
    snow_particles = p


func _update_snow_particles() -> void:
    if snow_particles == null:
        return

    var active := snow_intensity > 0.02
    snow_particles.emitting = active

    var cam := get_viewport().get_camera_3d() if get_viewport() else null
    if cam and active:
        snow_particles.global_position = cam.global_position + Vector3(0.0, snow_box_extents.y * 0.35, 0.0)

    var desired_amount := maxi(1, int(round(float(snow_max_particles) * clampf(snow_intensity, 0.0, 1.0))))
    if snow_particles.amount != desired_amount:
        snow_particles.amount = desired_amount

    var proc_mat := snow_particles.process_material as ParticleProcessMaterial
    if proc_mat:
        proc_mat.gravity = Vector3(wind_velocity_3d.x, -1.4 - snow_intensity * 0.9, wind_velocity_3d.z)

    snow_updated.emit(snow_intensity, wind_velocity_3d)


func _setup_rain_particles() -> void:
    if rain_particles != null:
        return

    var p := GPUParticles3D.new()
    p.name = "RainParticles"
    p.amount = rain_max_particles
    p.lifetime = 1.25
    p.preprocess = 0.8
    p.visibility_aabb = AABB(
        Vector3(-rain_box_extents.x, -rain_box_extents.y, -rain_box_extents.z),
        rain_box_extents * 2.0
    )

    var mat := ParticleProcessMaterial.new()
    mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
    mat.emission_box_extents = Vector3(rain_box_extents.x * 0.5, 1.0, rain_box_extents.z * 0.5)
    mat.direction = Vector3(0.0, -1.0, 0.0)
    mat.spread = 4.0
    mat.initial_velocity_min = 18.0
    mat.initial_velocity_max = 24.0
    mat.gravity = Vector3(0.0, -28.0, 0.0)
    p.process_material = mat

    var mesh := QuadMesh.new()
    mesh.size = Vector2(0.025, 0.45)

    var draw_mat := StandardMaterial3D.new()
    draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    draw_mat.albedo_color = Color(0.75, 0.84, 0.96, 0.42)
    mesh.material = draw_mat
    p.draw_pass_1 = mesh

    p.emitting = false
    add_child(p)
    rain_particles = p


func _update_rain_particles() -> void:
    if rain_particles == null:
        return

    var active := rain_intensity > 0.02
    rain_particles.emitting = active

    var cam := get_viewport().get_camera_3d() if get_viewport() else null
    if cam and active:
        rain_particles.global_position = cam.global_position + Vector3(0.0, rain_box_extents.y * 0.35, 0.0)

    var desired_amount := maxi(1, int(round(float(rain_max_particles) * clampf(rain_intensity, 0.0, 1.0))))
    if rain_particles.amount != desired_amount:
        rain_particles.amount = desired_amount

    var proc_mat := rain_particles.process_material as ParticleProcessMaterial
    if proc_mat:
        proc_mat.gravity = Vector3(wind_velocity_3d.x * 1.6, -28.0 - rain_intensity * 10.0, wind_velocity_3d.z * 1.6)

    rain_updated.emit(rain_intensity, wind_velocity_3d)
