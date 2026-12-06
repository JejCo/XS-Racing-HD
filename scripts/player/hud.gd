extends CanvasLayer
## Player HUD: laps, lap time, splits and speed. Builds its own labels in code.
## It finds everything by group, so it works in any level:
##   "player"      the CharacterBody3D with on_foot.gd
##   "lap_manager" the Triggers node running lap_manager.gd
##   "day_night"   (optional) the node running day_night.gd, only used for the clock
## Anything that's missing is left blank.
##
## Layout:
##   top left      split list for the current lap, with +/- against your best lap
##   top centre    lap time, and a pop-up under it when you hit a checkpoint or finish a lap
##   top right     lap counter, best lap, last lap
##   bottom right  speed

@export var player_group := "player"
@export var lap_group := "lap_manager"
@export var day_night_group := "day_night"

@export_group("Show")
@export var show_splits := true
@export var show_speed := true
@export var show_clock := false
@export var show_crosshair := false

@export_group("Look")
@export var font: Font
@export var font_size := 26
@export var big_font_size := 54
@export var margin := 28
@export var text_color := Color(1, 1, 1, 0.95)
@export var accent_color := Color(1.0, 0.85, 0.3)
@export var faster_color := Color(0.36, 1.0, 0.49)
@export var slower_color := Color(1.0, 0.38, 0.38)
@export var crosshair_color := Color(1, 1, 1, 0.7)

@export_group("Behaviour")
## One world unit is treated as one metre.
@export var speed_in_kmh := true
@export var popup_hold_seconds := 2.0
## Shows "NO PLAYER" / "NO LAP MANAGER" in place of blank labels when something can't be found
@export var show_debug_hints := true
## Optional Input Map action that shows or hides the HUD (e.g. F1)
@export var toggle_action := "toggle_hud"

var _root: Control
var _timer_label: Label
var _popup_label: Label
var _lap_label: Label
var _speed_label: Label
var _clock_label: Label
var _splits_label: RichTextLabel

var _player: CharacterBody3D
var _laps = null
var _day = null
var _laps_connected := false

var _split_lines: Array[String] = []
var _clear_splits_on_next := false
var _popup_tween: Tween


func _ready() -> void:
	layer = 5
	_build_ui()


func _build_ui() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_timer_label = _make_label(HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_TOP, big_font_size)
	_popup_label = _make_label(HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_TOP, font_size)
	_lap_label = _make_label(HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_TOP, font_size)
	_speed_label = _make_label(HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_BOTTOM, big_font_size)
	_clock_label = _make_label(HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_BOTTOM, font_size)

	# The pop-up sits just under the main timer and starts hidden
	_popup_label.offset_top += big_font_size * 1.6
	_popup_label.modulate.a = 0.0

	_splits_label = _make_rich_label(font_size)
	_splits_label.visible = show_splits
	_speed_label.visible = show_speed
	_clock_label.visible = show_clock

	if show_crosshair:
		var dot := ColorRect.new()
		dot.color = crosshair_color
		dot.custom_minimum_size = Vector2(4, 4)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(dot)
		dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)


func _style(c: Control, size: int, size_key: String, color_key: String, font_key: String) -> void:
	c.add_theme_font_size_override(size_key, size)
	c.add_theme_color_override(color_key, text_color)
	c.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	c.add_theme_constant_override("outline_size", maxi(4, size / 8))
	if font:
		c.add_theme_font_override(font_key, font)


func _make_label(h_align: HorizontalAlignment, v_align: VerticalAlignment, size: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = h_align
	l.vertical_alignment = v_align
	_style(l, size, "font_size", "font_color", "font")
	_root.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, margin)
	return l


func _make_rich_label(size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	_style(r, size, "normal_font_size", "default_color", "normal_font")
	_root.add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, margin)
	return r


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action(toggle_action) and event.is_action_pressed(toggle_action):
		_root.visible = not _root.visible


func _process(_delta: float) -> void:
	# Drop references to nodes that were freed (e.g. after a scene reload)
	if not is_instance_valid(_player):
		_player = null
	if not is_instance_valid(_day):
		_day = null
	if not is_instance_valid(_laps):
		_laps = null
		_laps_connected = false

	# Look for anything missing a couple of times a second, not every frame
	if (_player == null or _laps == null or _day == null) and Engine.get_process_frames() % 30 == 0:
		_find_nodes()

	_update_speed()
	_update_laps()
	if show_clock:
		_clock_label.text = _day.get_clock_text() if _day else ""


func _find_nodes() -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group(player_group) as CharacterBody3D
	if _laps == null:
		_laps = get_tree().get_first_node_in_group(lap_group)
	if _day == null and show_clock:
		_day = get_tree().get_first_node_in_group(day_night_group)

	if _laps != null and not _laps_connected:
		_laps.lap_started.connect(_on_lap_started)
		_laps.checkpoint_reached.connect(_on_checkpoint_reached)
		_laps.lap_completed.connect(_on_lap_completed)
		_laps.race_finished.connect(_on_race_finished)
		_laps_connected = true


func _update_speed() -> void:
	if not show_speed:
		return
	if _player == null:
		_speed_label.text = "NO PLAYER" if show_debug_hints else ""
		return
	var v := Vector3(_player.velocity.x, 0.0, _player.velocity.z).length()
	var shown := v * 3.6 if speed_in_kmh else v
	_speed_label.text = "%d %s" % [roundi(shown), "km/h" if speed_in_kmh else "m/s"]


func _update_laps() -> void:
	if _laps == null:
		_timer_label.text = "NO LAP MANAGER" if show_debug_hints else ""
		_lap_label.text = ""
		return
	if _laps.start_finish == null:
		_timer_label.text = "NO Area3D TRIGGERS" if show_debug_hints else ""
		_lap_label.text = ""
		return

	_timer_label.text = _fmt(_laps.current_time)

	var total: int = _laps.total_laps
	var lap_line: String
	if total > 0 and _laps.laps_completed >= total:
		lap_line = "FINISHED"
	elif not _laps.running:
		lap_line = "LAP -- / %d" % total if total > 0 else "LAP --"
	else:
		var lap_no: int = _laps.laps_completed + 1
		lap_line = "LAP %d / %d" % [lap_no, total] if total > 0 else "LAP %d" % lap_no

	var lines := PackedStringArray([lap_line, "BEST  " + _fmt(_laps.best_time)])
	if _laps.last_lap_time > 0.0:
		lines.append("LAST  " + _fmt(_laps.last_lap_time))
	_lap_label.text = "\n".join(lines)


# ---------- lap manager signals ----------

func _on_lap_started() -> void:
	# Keep showing last lap's splits until the first checkpoint of this lap
	_clear_splits_on_next = true


func _on_checkpoint_reached(index: int, time: float, delta: float) -> void:
	if _clear_splits_on_next:
		_split_lines.clear()
		_clear_splits_on_next = false

	var line := "CP%d   %s" % [index + 1, _fmt(time)]
	var d := _delta_bbcode(delta)
	if d != "":
		line += "   " + d
	_split_lines.append(line)
	_splits_label.text = "\n".join(_split_lines)

	var msg := "CHECKPOINT %d   %s" % [index + 1, _fmt(time)]
	if not is_nan(delta):
		msg += "   %+.3f" % delta
	_show_popup(msg, _delta_color(delta), popup_hold_seconds)


func _on_lap_completed(lap: int, time: float, is_best: bool, delta: float) -> void:
	var msg := "LAP %d   %s" % [lap, _fmt(time)]
	if not is_nan(delta):
		msg += "   %+.3f" % delta
	if is_best:
		msg += "   NEW BEST!"
	_show_popup(msg, accent_color if is_best else _delta_color(delta), popup_hold_seconds)


func _on_race_finished(total_time: float) -> void:
	_show_popup("FINISHED   %s" % _fmt(total_time), accent_color, popup_hold_seconds * 2.5)


# ---------- helpers ----------

func _show_popup(msg: String, color: Color, hold: float) -> void:
	_popup_label.text = msg
	_popup_label.add_theme_color_override("font_color", color)
	if _popup_tween:
		_popup_tween.kill()
	_popup_label.modulate.a = 1.0
	_popup_tween = create_tween()
	_popup_tween.tween_interval(hold)
	_popup_tween.tween_property(_popup_label, "modulate:a", 0.0, 0.6)


func _delta_color(delta: float) -> Color:
	if is_nan(delta):
		return text_color
	return faster_color if delta <= 0.0 else slower_color


func _delta_bbcode(delta: float) -> String:
	if is_nan(delta):
		return ""
	return "[color=#%s]%+.3f[/color]" % [_delta_color(delta).to_html(false), delta]


func _fmt(t: float) -> String:
	if t == INF or t < 0.0:
		return "-:--.---"
	return "%d:%06.3f" % [int(t / 60.0), fmod(t, 60.0)]