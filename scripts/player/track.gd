class_name Track
extends Node3D
## Attach to the ROOT node (Node3D) of every track scene, e.g. scripts/env/track.gd
##
## Each track scene needs these children (exact names):
##   SpawnPoint   (Marker3D)  where the car starts; point its -Z axis the way the car should face
##   FinishLine   (Area3D)    with a CollisionShape3D spanning the road
##   Checkpoints  (Node, optional) containing Area3D children, in the ORDER they should be driven
##
## Set laps and min_valid_time in the Inspector per track.

signal finish_crossed
signal checkpoint_reached(index: int)

@export var laps := 1
@export var min_valid_time := 5.0   ## any run faster than this is rejected as impossible

@onready var spawn_point: Marker3D = $SpawnPoint
@onready var finish_line: Area3D = $FinishLine

var checkpoint_count := 0

func _ready() -> void:
    finish_line.body_entered.connect(_on_finish_body)

    var root := get_node_or_null("Checkpoints")
    if root:
        var i := 0
        for cp in root.get_children():
            if cp is Area3D:
                cp.body_entered.connect(_on_checkpoint_body.bind(i))
                i += 1
        checkpoint_count = i

func _on_finish_body(body: Node) -> void:
    if body.is_in_group("player_car"):
        finish_crossed.emit()

func _on_checkpoint_body(body: Node, index: int) -> void:
    if body.is_in_group("player_car"):
        checkpoint_reached.emit(index)
