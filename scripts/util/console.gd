extends CanvasLayer
## Developer console. Add as an Autoload named "Console".
## Toggle with the ` key (physical key, so it works on any keyboard layout).
##
## Prefix conventions:
##   sha_  shaders / rendering debug views
##   pla_  player
##   env_  environment / engine
##   aud_  audio
##   ai_   AI
##
## Other scripts register their own commands, for example:
##   Console.register_toggle("ai_stop", func(on): ai_paused = on, "Pause AI movement")
##   Console.register_number("ai_speed", func(v): ai_speed = v / 100.0, 0, 100, "AI speed")
##   Console.register_watch("pla_draw_pos", func(): return "Pos: %s" % global_position, "Show position")

signal command_executed(cmd: String, args: Array)

const TOGGLE_KEY := KEY_QUOTELEFT
const MAX_LOG_LINES := 500
const DEBUG_VIEWS := ["sha_wireframe", "sha_unshaded", "sha_overdraw", "sha_normals"]
const DAY_NIGHT_GROUP := "day_night"  # add your day/night light to this group
const WEATHER_GROUP := "weather"      # weather.gd adds itself to this group

var commands := {}          # name -> {callable: Callable, help: String}
var watches := {}           # name -> {getter: Callable, enabled: bool}
var toggle_states := {}     # name -> bool (lets "cmd" with no argument flip the value)
var history: Array[String] = []
var history_idx := 0
var is_open := false        # check this to block player input while typing
var pause_on_open := false  # set true if you want the game paused while the console is open

var panel: PanelContainer
var log_label: RichTextLabel
var input: LineEdit
var overlay: Label

var _prev_mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	# Debug builds only. Remove this check to ship the console in release builds.
	if not OS.is_debug_build():
		queue_free()
		return

	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	panel.hide()
	set_process(false)
	_register_builtins()
	print_line("[color=gray]Developer console ready. Type 'help'.[/color]")


func _build_ui() -> void:
	overlay = Label.new()
	overlay.position = Vector2(10, 10)
	overlay.add_theme_color_override("font_color", Color.WHITE)
	overlay.add_theme_color_override("font_outline_color", Color.BLACK)
	overlay.add_theme_constant_override("outline_size", 4)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)

	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.custom_minimum_size.y = 320
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.08, 0.88)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var vbox := VBoxContainer.new()
	panel.add_child(vbox)

	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.selection_enabled = true
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(log_label)

	input = LineEdit.new()
	input.placeholder_text = "Type a command (try 'help')"
	input.text_submitted.connect(_on_submit)
	vbox.add_child(input)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	if event.physical_keycode == TOGGLE_KEY:
		toggle()
		get_viewport().set_input_as_handled()
		return

	if not is_open:
		return

	match event.keycode:
		KEY_UP:
			_history_step(-1)
			get_viewport().set_input_as_handled()
		KEY_DOWN:
			_history_step(1)
			get_viewport().set_input_as_handled()
		KEY_TAB:
			_autocomplete()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> void:
	is_open = true
	panel.show()
	input.clear()
	input.grab_focus()
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_on_open:
		get_tree().paused = true


func close() -> void:
	is_open = false
	panel.hide()
	input.release_focus()
	Input.mouse_mode = _prev_mouse_mode
	if pause_on_open:
		get_tree().paused = false


func register(cmd_name: String, callable: Callable, help := "") -> void:
	commands[cmd_name] = {"callable": callable, "help": help}


func register_toggle(cmd_name: String, setter: Callable, help := "") -> void:
	toggle_states[cmd_name] = false
	register(cmd_name, func(args: Array):
		var current: bool = toggle_states[cmd_name]
		var on := current
		if args.is_empty():
			on = not current
		else:
			var parsed = _parse_bool(args[0])
			if parsed == null:
				return "Usage: %s <0|1>" % cmd_name
			on = parsed
		toggle_states[cmd_name] = on
		setter.call(on)
		return "%s = %d" % [cmd_name, int(on)]
	, help if help != "" else "%s <0|1>" % cmd_name)


func register_number(cmd_name: String, setter: Callable, min_v: float, max_v: float, help := "") -> void:
	register(cmd_name, func(args: Array):
		if args.is_empty() or not args[0].is_valid_float():
			return "Usage: %s <%s-%s>" % [cmd_name, min_v, max_v]
		var v := clampf(float(args[0]), min_v, max_v)
		setter.call(v)
		return "%s = %s" % [cmd_name, v]
	, help if help != "" else "%s <%s-%s>" % [cmd_name, min_v, max_v])


func register_watch(cmd_name: String, getter: Callable, help := "") -> void:
	watches[cmd_name] = {"getter": getter, "enabled": false}
	register_toggle(cmd_name, func(on):
		watches[cmd_name].enabled = on
		_refresh_overlay_state()
	, help if help != "" else "%s <0|1> (on-screen readout)" % cmd_name)


func print_line(text: String) -> void:
	if log_label == null:
		return
	log_label.append_text(text + "\n")
	while log_label.get_paragraph_count() > MAX_LOG_LINES:
		log_label.remove_paragraph(0)


func print_error(text: String) -> void:
	print_line("[color=red]%s[/color]" % text)


func print_warning(text: String) -> void:
	print_line("[color=yellow]%s[/color]" % text)


func _on_submit(text: String) -> void:
	input.clear()
	text = text.strip_edges()
	if text.is_empty():
		return
	history.append(text)
	history_idx = history.size()
	execute(text)
	input.grab_focus()


func execute(text: String) -> void:
	print_line("[color=gray]> %s[/color]" % text.replace("[", "[lb]"))

	var parts := text.split(" ", false)
	if parts.is_empty():
		return
	var cmd := parts[0].to_lower()
	var args: Array = Array(parts.slice(1))

	if not commands.has(cmd):
		print_error("Unknown command: %s (try 'help' or 'find %s')" % [cmd, cmd])
		return

	var callable: Callable = commands[cmd].callable
	if not callable.is_valid():
		print_error("%s is no longer available (its owner was freed)." % cmd)
		commands.erase(cmd)
		return

	var result = callable.call(args)
	if result != null:
		print_line(str(result))
	command_executed.emit(cmd, args)


func _history_step(dir: int) -> void:
	if history.is_empty():
		return
	history_idx = clampi(history_idx + dir, 0, history.size())
	input.text = "" if history_idx == history.size() else history[history_idx]
	input.caret_column = input.text.length()


func _autocomplete() -> void:
	var typed := input.text.strip_edges().to_lower()
	if typed.is_empty() or typed.contains(" "):
		return

	var matches: Array[String] = []
	for c in commands.keys():
		if c.begins_with(typed):
			matches.append(c)
	matches.sort()

	if matches.is_empty():
		return
	if matches.size() == 1:
		input.text = matches[0] + " "
	else:
		var prefix: String = matches[0]
		for m in matches:
			while not m.begins_with(prefix):
				prefix = prefix.left(prefix.length() - 1)
		input.text = prefix
		print_line("[color=gray]%s[/color]" % "  ".join(matches))
	input.caret_column = input.text.length()


func _refresh_overlay_state() -> void:
	var any := false
	for w in watches.values():
		if w.enabled:
			any = true
			break
	set_process(any)
	overlay.visible = any
	if not any:
		overlay.text = ""


func _process(_delta: float) -> void:
	var lines: Array[String] = []
	for w in watches.values():
		if w.enabled and w.getter.is_valid():
			lines.append(str(w.getter.call()))
	overlay.text = "\n".join(lines)


func _parse_bool(s: String):
	match s.to_lower():
		"1", "true", "on", "yes":
			return true
		"0", "false", "off", "no":
			return false
	return null


func _set_debug_draw(cmd_name: String, mode: int, on: bool) -> void:
	# Only one debug view can be active, so switching one on resets the others' stored state.
	if on:
		for other in DEBUG_VIEWS:
			if other != cmd_name:
				toggle_states[other] = false
	get_viewport().debug_draw = mode if on else Viewport.DEBUG_DRAW_DISABLED


func _get_day_night() -> Node:
	return get_tree().get_first_node_in_group(DAY_NIGHT_GROUP)


func _get_weather() -> Node:
	return get_tree().get_first_node_in_group(WEATHER_GROUP)


func _get_sky_material() -> ShaderMaterial:
	var dn := _get_day_night()
	if dn and "world_environment" in dn and dn.world_environment and dn.world_environment.environment:
		var env: Environment = dn.world_environment.environment
		if env.sky and env.sky.sky_material is ShaderMaterial:
			return env.sky.sky_material as ShaderMaterial
	var w := _get_weather()
	if w and "world_environment" in w and w.world_environment and w.world_environment.environment:
		var env: Environment = w.world_environment.environment
		if env.sky and env.sky.sky_material is ShaderMaterial:
			return env.sky.sky_material as ShaderMaterial
	return null


func _parse_weather_type(name_str: String) -> int:
	match name_str.to_lower().replace(" ", "_").replace("-", "_"):
		"clear":
			return 0
		"partly_cloudy", "partlycloudy", "cloudy":
			return 1
		"fog", "foggy", "mist":
			return 2
		"overcast":
			return 3
		"rain", "rainy":
			return 4
		"snow", "snowy":
			return 5
		"storm", "thunder", "thunderstorm":
			return 6
		_:
			return -1


## Accepts "6", "6.5" or "6:30" and returns hours (0-24), or -1.0 if invalid.
func _parse_hours(s: String) -> float:
	if s.contains(":"):
		var p := s.split(":")
		if p.size() != 2 or not p[0].is_valid_int() or not p[1].is_valid_int():
			return -1.0
		return float(p[0]) + float(p[1]) / 60.0
	if s.is_valid_float():
		return float(s)
	return -1.0


func _set_bus_percent(bus_name: String, percent: float) -> String:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return "Audio bus '%s' does not exist." % bus_name
	AudioServer.set_bus_volume_db(idx, linear_to_db(percent / 100.0))
	return "%s volume = %d%%" % [bus_name, int(percent)]


func _register_builtins() -> void:
	register("help", func(args: Array):
		if not args.is_empty():
			var c: String = args[0].to_lower()
			if commands.has(c):
				return "%s - %s" % [c, commands[c].help]
			return "Unknown command: %s" % c
		var names := commands.keys()
		names.sort()
		for n in names:
			print_line("[color=cyan]%s[/color]  %s" % [n, commands[n].help])
		return null
	, "help [command] - list commands or show usage")

	register("find", func(args: Array):
		if args.is_empty():
			return "Usage: find <text>"
		var q: String = args[0].to_lower()
		var found := 0
		for n in commands.keys():
			if n.contains(q) or commands[n].help.to_lower().contains(q):
				print_line("[color=cyan]%s[/color]  %s" % [n, commands[n].help])
				found += 1
		return "%d match(es)" % found
	, "find <text> - search commands")

	register("clear", func(_a): log_label.clear(), "Clear the console")
	register("quit", func(_a): get_tree().quit(), "Exit the game")

	register_watch("env_draw_fps", func():
		return "FPS: %d" % Engine.get_frames_per_second(),
		"env_draw_fps <0|1> - show frames per second")

	register_watch("env_draw_weather", func():
		var parts: Array[String] = ["FPS: %d" % Engine.get_frames_per_second()]
		var dn := _get_day_night()
		if dn and "time_of_day" in dn:
			var h: float = dn.time_of_day
			parts.append("Time: %02d:%02d" % [int(h) % 24, int(fmod(h, 1.0) * 60.0)])
		var w := _get_weather()
		if w:
			var w_name: String = w.get_weather_name() if w.has_method("get_weather_name") else str(w.current_weather)
			parts.append("Weather: %s" % w_name)
			if "fog_density" in w:
				parts.append("Fog: %.4f" % float(w.fog_density))
			if "rain_intensity" in w and float(w.rain_intensity) > 0.01:
				parts.append("Rain: %.0f%%" % [float(w.rain_intensity) * 100.0])
			if "snow_intensity" in w and float(w.snow_intensity) > 0.01:
				parts.append("Snow: %.0f%%" % [float(w.snow_intensity) * 100.0])
		return " | ".join(parts)
	, "env_draw_weather <0|1> - show time, weather, fog, rain, snow, and FPS")

	register_toggle("env_draw_hitbox", func(on):
		get_tree().debug_collisions_hint = on
		print_warning("Collision shapes only update for nodes created afterwards. Run 'env_reload' to apply to the current scene.")
	, "env_draw_hitbox <0|1> - colored overlay for all hitboxes")

	register_number("env_timescale", func(v): Engine.time_scale = v, 0.0, 10.0,
		"env_timescale <0-10> - game speed (1 = normal)")

	register_toggle("env_vsync", func(on):
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)
	, "env_vsync <0|1>")

	register_number("env_maxfps", func(v): Engine.max_fps = int(v), 0, 1000,
		"env_maxfps <0-1000> - frame cap (0 = uncapped)")

	register("env_reload", func(_a):
		get_tree().paused = false
		get_tree().reload_current_scene()
		return "Scene reloaded"
	, "Reload the current scene")

	# --- Day / night ---
	register("env_time", func(args: Array):
		var dn = _get_day_night()
		if dn == null:
			return "No day/night node found (add it to the '%s' group)." % DAY_NIGHT_GROUP
		if args.is_empty():
			var h: float = dn.time_of_day
			return "Time: %02d:%02d  (usage: env_time <0-24 | HH:MM>)" % [int(h) % 24, int(fmod(h, 1.0) * 60.0)]
		var hours := _parse_hours(args[0])
		if hours < 0.0 or hours > 24.0:
			return "Usage: env_time <0-24 | HH:MM>  (6 = sunrise, 12 = noon, 18 = sunset)"
		dn.time_of_day = fposmod(hours, 24.0)
		return "Time set to %02d:%02d" % [int(hours) % 24, int(fmod(hours, 1.0) * 60.0)]
	, "env_time [0-24 | HH:MM] - show or set the time of day (6 = sunrise, 18 = sunset)")

	register_number("env_daylength", func(v):
		var dn = _get_day_night()
		if dn == null:
			print_warning("No day/night node found.")
			return
		dn.day_length_seconds = v
	, 1.0, 3600.0, "env_daylength <1-3600> - seconds for a full day/night cycle")

	register_number("env_dayspeed", func(v):
		var dn = _get_day_night()
		if dn == null:
			print_warning("No day/night node found.")
			return
		dn.time_scale = v
	, -50.0, 100.0, "env_dayspeed <-50-100> - day cycle speed (1 = normal, negative = backwards). env_timescale slows the whole game")

	register_number("env_nightspeed", func(v):
		var dn = _get_day_night()
		if dn == null:
			print_warning("No day/night node found.")
			return
		dn.night_time_scale = v
	, 0.1, 20.0, "env_nightspeed <0.1-20> - extra speed multiplier while it is night")

	register_toggle("env_daypause", func(on):
		var dn = _get_day_night()
		if dn == null:
			print_warning("No day/night node found.")
			return
		dn.paused = on
	, "env_daypause <0|1> - freeze the time of day")

	# --- Weather, fog, snow & lightning ---
	register("env_weather", func(args: Array):
		var w := _get_weather()
		if w == null:
			return "No weather node found (add it to the '%s' group)." % WEATHER_GROUP
		if args.is_empty():
			var w_name: String = w.get_weather_name() if w.has_method("get_weather_name") else str(w.current_weather)
			return "Weather: %s  (presets: clear, partly_cloudy, fog, overcast, rain, snow, storm)" % w_name
		var preset := _parse_weather_type(args[0])
		if preset == -1:
			return "Unknown weather '%s'. Use: clear, partly_cloudy, fog, overcast, rain, snow, storm" % args[0]
		var instant := false
		if args.size() >= 2:
			var parsed = _parse_bool(args[1])
			if parsed != null:
				instant = parsed
		w.set_weather(preset, instant)
		return "Weather set to %s%s" % [args[0].to_lower(), " (instant)" if instant else ""]
	, "env_weather [preset] [instant 0|1] - show or set weather preset")

	register_toggle("env_weather_cycle", func(on):
		var w := _get_weather()
		if w == null:
			print_warning("No weather node found.")
			return
		w.auto_cycle = on
	, "env_weather_cycle <0|1> - automatically cycle weather presets")

	register_number("env_snow", func(v):
		var w := _get_weather()
		if w == null:
			print_warning("No weather node found.")
			return
		w.snow_intensity = v
		if w.has_method("_update_snow_particles"):
			w._update_snow_particles()
	, 0.0, 1.0, "env_snow <0-1> - set live snowfall intensity")

	register_number("env_fog", func(v):
		var w := _get_weather()
		if w == null:
			print_warning("No weather node found.")
			return
		w.fog_density = v
		if w.has_method("_apply_to_world"):
			w._apply_to_world()
	, 0.0, 0.1, "env_fog <0-0.1> - set live fog density")

	register("env_lightning", func(args: Array):
		var w := _get_weather()
		if w == null or not w.has_method("trigger_lightning"):
			return "No weather node with trigger_lightning() found."
		var strength := 1.0
		if not args.is_empty() and args[0].is_valid_float():
			strength = clampf(float(args[0]), 0.2, 2.0)
		w.trigger_lightning(strength)
		return "Lightning triggered (strength=%.2f)" % strength
	, "env_lightning [0.2-2.0] - trigger a lightning flash")

	# --- Sky shader details ---
	register_number("env_milkyway", func(v):
		var mat := _get_sky_material()
		if mat == null:
			print_warning("No sky ShaderMaterial found.")
			return
		mat.set_shader_parameter(&"milky_way_intensity", v)
	, 0.0, 3.0, "env_milkyway <0-3> - Milky Way band intensity")

	register_number("env_cirrus", func(v):
		var dn := _get_day_night()
		if dn and "base_cirrus" in dn:
			dn.base_cirrus = v
		var mat := _get_sky_material()
		if mat:
			mat.set_shader_parameter(&"cirrus_strength", v)
	, 0.0, 1.5, "env_cirrus <0-1.5> - daytime cirrus cloud strength")

	register_number("env_contrails", func(v):
		var dn := _get_day_night()
		if dn and "base_contrails" in dn:
			dn.base_contrails = v
		var mat := _get_sky_material()
		if mat:
			mat.set_shader_parameter(&"contrail_strength", v)
	, 0.0, 1.5, "env_contrails <0-1.5> - daytime contrail strength")

	register_number("env_sunrays", func(v):
		var dn := _get_day_night()
		if dn and "base_sun_rays" in dn:
			dn.base_sun_rays = v
		var mat := _get_sky_material()
		if mat:
			mat.set_shader_parameter(&"sun_rays", v)
	, 0.0, 2.0, "env_sunrays <0-2> - daytime radial sun ray strength")

	register_toggle("sha_wireframe", func(on): _set_debug_draw("sha_wireframe", Viewport.DEBUG_DRAW_WIREFRAME, on),
		"sha_wireframe <0|1>")
	register_toggle("sha_unshaded", func(on): _set_debug_draw("sha_unshaded", Viewport.DEBUG_DRAW_UNSHADED, on),
		"sha_unshaded <0|1> - flat colors, no lighting")
	register_toggle("sha_overdraw", func(on): _set_debug_draw("sha_overdraw", Viewport.DEBUG_DRAW_OVERDRAW, on),
		"sha_overdraw <0|1>")
	register_toggle("sha_normals", func(on): _set_debug_draw("sha_normals", Viewport.DEBUG_DRAW_NORMAL_BUFFER, on),
		"sha_normals <0|1>")

	register_number("aud_volume", func(v): print_line(_set_bus_percent("Master", v)), 0, 100,
		"aud_volume <0-100> - master volume")
	register_number("aud_music", func(v): print_line(_set_bus_percent("Music", v)), 0, 100,
		"aud_music <0-100> - needs a bus named 'Music'")
	register_number("aud_sfx", func(v): print_line(_set_bus_percent("SFX", v)), 0, 100,
		"aud_sfx <0-100> - needs a bus named 'SFX'")
	register_toggle("aud_mute", func(on): AudioServer.set_bus_mute(0, on), "aud_mute <0|1>")