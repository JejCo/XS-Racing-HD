extends Control
## Attach to root Control of profile_create.tscn.
## Needs unique-name nodes: %NameEdit (LineEdit), %Message (Label), %ConfirmButton (Button)

@onready var name_edit: LineEdit = %NameEdit
@onready var message: Label = %Message

func _ready() -> void:
    name_edit.max_length = 16
    %ConfirmButton.pressed.connect(_on_confirm)
    name_edit.text_submitted.connect(func(_t): _on_confirm())
    name_edit.grab_focus()

func _on_confirm() -> void:
    var n := name_edit.text.strip_edges()
    if n.length() < 3:
        message.text = "Name must be at least 3 characters."
        return
    Profile.create_profile(n)
    get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
