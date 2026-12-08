extends Area3D

@export var boost_accel := 30.0
@export var duration := 1.5
@export var speed_bonus_kmh := 40.0
## Optional: the MeshInstance3D using boost_pad.gdshader. It flashes when a racer hits the pad.
@export var pad_mesh: MeshInstance3D
@export var flash_time := 0.6


func _ready() -> void:
    add_to_group("boost_zone")   # tells lap_manager.gd this is not a checkpoint
    body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
    if body.has_method("apply_boost"):
        body.apply_boost(boost_accel, duration, speed_bonus_kmh)
        _flash()


func _flash() -> void:
    if pad_mesh == null:
        return
    var tween := create_tween()
    tween.tween_method(
        func(v: float) -> void: pad_mesh.set_instance_shader_parameter("flash", v),
        1.0, 0.0, flash_time
    )