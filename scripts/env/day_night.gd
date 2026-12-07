extends DirectionalLight3D
## Drives the sun light and the sky shader from one clock, in hours (0-24).
## 0 = midnight, 6 = sunrise (east), 12 = noon, 18 = sunset (west).

@export var world_environment: WorldEnvironment

@export_group("Time")
@export_range(0.0, 24.0) var time_of_day := 7.0
@export var paused := false
## Real seconds for one full 24 hour day when time_scale is 1.
@export var day_length_seconds := 240.0
## Speed of the day cycle. 1 = normal, 2 = twice as fast, 0 = frozen, negative = backwards.
@export_range(-50.0, 100.0, 0.1, "or_greater", "or_less") var time_scale := 1.0
## Extra multiplier while it is night, e.g. 3 = nights pass three times faster.
@export_range(0.1, 20.0, 0.1) var night_time_scale := 1.0
## If on, Engine.time_scale (the console's env_timescale) does not slow the day cycle.
@export var ignore_engine_time_scale := false

@export_group("Sun path")
## Tilts the sun's path toward one side so noon isn't straight overhead.
@export_range(-60.0, 60.0) var path_tilt_degrees := 20.0
## Rotates the compass. 0 = sunrise on +X.
@export_range(-180.0, 180.0) var compass_offset_degrees := 0.0

@export_group("Lighting")
@export var day_energy := 1.2
@export var day_color := Color(1.0, 0.96, 0.88)
@export var twilight_color := Color(1.0, 0.55, 0.30)
@export var ambient_day := 1.0
@export var ambient_night := 0.15

@export_group("Sky Details")
@export_range(-90.0, 90.0) var milky_way_base_tilt_deg := 32.0
## How many degrees the Milky Way band tilts per full 24h day.
@export_range(-45.0, 45.0) var celestial_drift_deg_per_day := 1.5
@export_range(0.0, 2.0) var base_sun_rays := 0.35
@export_range(0.0, 1.5) var base_day_haze := 0.35
@export_range(0.0, 1.5) var base_cirrus := 0.35
@export_range(0.0, 1.5) var base_contrails := 0.25
@export_range(0.0, 1.0) var base_meteor_freq := 0.25

## Set by weather.gd (1 = clear, lower = darker).
var weather_light_mult := 1.0
## Set by weather.gd during lightning flashes.
var weather_ambient_boost := 0.0

var _sky_mat: ShaderMaterial
var _env: Environment
var _celestial_drift_accum := 0.0


func _ready() -> void:
	add_to_group("day_night")
	if world_environment == null:
		world_environment = get_parent() as WorldEnvironment
	if world_environment and world_environment.environment:
		_env = world_environment.environment
		if _env.sky:
			_sky_mat = _env.sky.sky_material as ShaderMaterial
	if _sky_mat == null:
		push_warning("Day/night: no ShaderMaterial on the sky, only the light will change.")
	_apply()


func _process(delta: float) -> void:
	if not paused:
		var d := delta
		if ignore_engine_time_scale and Engine.time_scale > 0.0:
			d /= Engine.time_scale

		# Blend toward night_time_scale around sunset/sunrise so the speed doesn't jump
		var night_blend := 1.0 - smoothstep(-0.1, 0.1, get_sun_dir(time_of_day).y)
		var speed := time_scale * lerpf(1.0, night_time_scale, night_blend)
		var day_delta := d * speed * 24.0 / maxf(day_length_seconds, 0.1)

		time_of_day = fposmod(time_of_day + day_delta, 24.0)
		_celestial_drift_accum = wrapf(_celestial_drift_accum + (day_delta / 24.0) * celestial_drift_deg_per_day, -90.0, 90.0)
	_apply()


## Direction TOWARD the sun. Must stay identical to get_sun_dir() in the sky shader.
func get_sun_dir(t: float) -> Vector3:
	var e := ((t - 6.0) / 24.0) * TAU
	var d := Vector3(cos(e), sin(e), 0.0)
	d = d.rotated(Vector3.RIGHT, deg_to_rad(path_tilt_degrees))
	d = d.rotated(Vector3.UP, deg_to_rad(compass_offset_degrees))
	return d.normalized()


func get_sun_height() -> float:
	return get_sun_dir(time_of_day).y


func is_daytime() -> bool:
	return get_sun_height() > 0.0


func set_time(hours: float) -> void:
	time_of_day = fposmod(hours, 24.0)
	_apply()


## "HH:MM", handy for a HUD clock.
func get_clock_text() -> String:
	return "%02d:%02d" % [int(time_of_day) % 24, int(fmod(time_of_day, 1.0) * 60.0)]


func _set_sky_param(param_name: StringName, value: Variant) -> void:
	if _sky_mat:
		_sky_mat.set_shader_parameter(param_name, value)


func _apply() -> void:
	var dir := get_sun_dir(time_of_day)

	# The light shines along its -Z axis, so aim it away from the sun
	global_basis = Basis.looking_at(-dir, Vector3.BACK)

	var sun_h := dir.y
	var day := smoothstep(-0.1, 0.2, sun_h)
	var twilight := smoothstep(-0.25, 0.0, sun_h) * (1.0 - smoothstep(0.0, 0.35, sun_h))
	var clear_amt := clampf(weather_light_mult, 0.0, 1.0)

	light_energy = day_energy * smoothstep(-0.02, 0.15, sun_h) * weather_light_mult
	light_color = day_color.lerp(twilight_color, twilight)

	if _env:
		_env.ambient_light_energy = lerpf(ambient_night, ambient_day, day) * lerpf(1.0, weather_light_mult, 0.5) + weather_ambient_boost

	if _sky_mat:
		_set_sky_param(&"time_of_day", time_of_day)
		_set_sky_param(&"path_tilt_degrees", path_tilt_degrees)
		_set_sky_param(&"compass_offset_degrees", compass_offset_degrees)

		# Night sky & celestial drift
		var mw_tilt := clampf(milky_way_base_tilt_deg + _celestial_drift_accum, -90.0, 90.0)
		_set_sky_param(&"milky_way_tilt_deg", mw_tilt)
		_set_sky_param(&"meteor_frequency", base_meteor_freq * clear_amt)

		# Daytime atmospheric & upper-sky details
		var low_sun_boost := 1.0 + twilight * 0.65
		_set_sky_param(&"sun_rays", base_sun_rays * low_sun_boost * clear_amt)
		_set_sky_param(&"day_haze_strength", base_day_haze * (1.0 + twilight * 0.4) * lerpf(0.6, 1.2, clear_amt))
		_set_sky_param(&"cirrus_strength", base_cirrus * clear_amt)
		_set_sky_param(&"contrail_strength", base_contrails * smoothstep(0.35, 0.85, clear_amt))