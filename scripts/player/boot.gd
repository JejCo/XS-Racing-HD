extends Node
## Attach to the root Node of boot.tscn (set as main scene).

func _ready() -> void:
    var next := "res://scenes/main_menu.tscn" if Profile.has_profile() \
        else "res://scenes/profile_create.tscn"
    get_tree().change_scene_to_file.call_deferred(next)
