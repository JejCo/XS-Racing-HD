extends RigidBody3D

@export var bounce_up_force := 6.5
@export var push_force := 4.0
@export var player_group := "player"

@onready var mesh: MeshInstance3D = $MeshInstance3D

var _squash_tween: Tween

func _ready() -> void:
    contact_monitor = true
    max_contacts_reported = max(max_contacts_reported, 4)
    body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node) -> void:
    if not body.is_in_group(player_group):
        return

    var other := body as Node3D
    if other == null:
        return

    # Push away from player horizontal direction + apply upward bounce
    var push_dir: Vector3 = global_position - other.global_position
    push_dir.y = 0.0
    if push_dir.length_squared() > 0.0001:
        push_dir = push_dir.normalized()

    var impulse: Vector3 = push_dir * push_force + Vector3.UP * bounce_up_force
    apply_central_impulse(impulse)
    _trigger_squash()

func _trigger_squash() -> void:
    var mat := mesh.material_override as ShaderMaterial
    if mat == null and mesh.mesh != null:
        mat = mesh.mesh.surface_get_material(0) as ShaderMaterial
    if mat == null:
        return

    if _squash_tween and _squash_tween.is_running():
        _squash_tween.kill()

    mat.set_shader_parameter("hit_squash", 0.25)
    _squash_tween = create_tween()
    _squash_tween.tween_property(mat, "shader_parameter/hit_squash", 0.0, 0.22).set_ease(Tween.EASE_OUT)
