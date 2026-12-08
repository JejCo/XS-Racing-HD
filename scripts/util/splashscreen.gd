extends Control 

@export_file("*.tscn") var next_scene: String = "res://assets/scenes/ui/main.tscn"

@onready var video: VideoStreamPlayer = $VideoStreamPlayer 

func _ready() -> void: 
    video.finished.connect(_go_to_title)

func _unhandled_input(event: InputEvent) -> void: 
    if event.is_pressed() and not event.is_echo():
        _go_to_title()

func _go_to_title() -> void: 
    if video.finished.is_connected(_go_to_title):
        video.finished.disconnect(_go_to_title)
    get_tree().change_scene_to_file(next_scene)