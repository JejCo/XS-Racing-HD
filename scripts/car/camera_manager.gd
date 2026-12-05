extends Node3D

@export var car: Node3D
@export var action_next: StringName = &"CameraNext"

var cameras: Array[Camera3D] = []
var index := 0

func _ready() -> void:
    cameras.assign(car.find_children("*", "Camera3D", true, false))
    cameras.sort_custom(func(a, b): return a.name < b.name)
    if cameras.is_empty():
        push_warning("No cameras found under car.")
        return
    _activate(0)

func _unhandled_input(event: InputEvent) -> void:
    if cameras.is_empty():
        return
    if event.is_action_pressed(action_next):
        _activate((index + 1) % cameras.size())

func _activate(i: int) -> void:
    index = i
    cameras[index].make_current()
