extends Button

@export_group("Motion & Response")
@export var anim_speed: float = 14.0
@export var flash_decay_speed: float = 8.0
@export var hover_glitch_burst: float = 0.12
@export var press_glitch_burst: float = 0.35

@export_group("Reveal & Bounds")
@export var sync_bounds_on_resize: bool = true
@export var auto_reveal_on_ready: bool = false
@export var reveal_duration: float = 0.65

var _target_hover: float = 0.0
var _target_press: float = 0.0
var _hover: float = 0.0
var _press: float = 0.0
var _press_flash: float = 0.0
var _glitch: float = 0.0


func _ready() -> void:
	flat = true

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_on_mouse_entered)
	focus_exited.connect(_on_mouse_exited)
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)

	if sync_bounds_on_resize:
		resized.connect(_sync_shader_bounds)
		_sync_shader_bounds()

	var mat := _get_shader_material()
	if mat:
		mat.set_shader_parameter("hover_amount", 0.0)
		mat.set_shader_parameter("press_amount", 0.0)
		mat.set_shader_parameter("press_flash", 0.0)
		mat.set_shader_parameter("glitch_amount", 0.0)

	if auto_reveal_on_ready:
		play_reveal(reveal_duration)


func _process(delta: float) -> void:
	var blend := clampf(delta * anim_speed, 0.0, 1.0)
	_hover = lerpf(_hover, _target_hover, blend)
	_press = lerpf(_press, _target_press, blend)

	_press_flash = maxf(0.0, _press_flash - delta * flash_decay_speed)
	var base_glitch := _hover * hover_glitch_burst + _press * press_glitch_burst
	_glitch = lerpf(_glitch, base_glitch, clampf(delta * 10.0, 0.0, 1.0))

	var mat := _get_shader_material()
	if mat:
		mat.set_shader_parameter("hover_amount", _hover)
		mat.set_shader_parameter("press_amount", _press)
		mat.set_shader_parameter("press_flash", _press_flash)
		mat.set_shader_parameter("glitch_amount", _glitch)


func play_reveal(duration: float = 0.65) -> void:
	var mat := _get_shader_material()
	if not mat:
		return

	mat.set_shader_parameter("scan_wipe", 0.0)
	var tween := create_tween()
	tween.tween_property(mat, "shader_parameter/scan_wipe", 1.0, duration)\
		.set_trans(Tween.TRANS_CUBIC)\
		.set_ease(Tween.EASE_OUT)


func trigger_glitch(intensity: float = 0.75, duration: float = 0.25) -> void:
	var mat := _get_shader_material()
	if not mat:
		return

	var tween := create_tween()
	tween.tween_method(
		func(val: float) -> void:
			_glitch = maxf(_glitch, val)
			mat.set_shader_parameter("glitch_amount", _glitch),
		intensity,
		0.0,
		duration
	).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func _on_mouse_entered() -> void:
	_target_hover = 1.0


func _on_mouse_exited() -> void:
	_target_hover = 0.0
	_target_press = 0.0


func _on_button_down() -> void:
	_target_press = 1.0
	_press_flash = 1.0


func _on_button_up() -> void:
	_target_press = 0.0


func _sync_shader_bounds() -> void:
	var mat := _get_shader_material()
	if mat and mat.shader and _has_uniform(mat, "text_bounds_px"):
		mat.set_shader_parameter("text_bounds_px", size)


func _get_shader_material() -> ShaderMaterial:
	return material as ShaderMaterial


func _has_uniform(mat: ShaderMaterial, uniform_name: StringName) -> bool:
	for param in mat.shader.get_shader_uniform_list():
		if param.get("name") == uniform_name:
			return true
	return false