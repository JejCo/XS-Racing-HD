extends Control
## Attach to root Control of track_select.tscn.
## Unique-name nodes: %Grid (GridContainer, columns = 3), %BackButton (Button)
## Buttons are built in code from GameData.TRACKS, so adding a track needs no scene edits.

func _ready() -> void:
    %BackButton.pressed.connect(func():
        get_tree().change_scene_to_file("res://scenes/player/main_menu.tscn"))

    for id in GameData.get_track_ids():
        var btn := Button.new()
        btn.custom_minimum_size = Vector2(380, 160)

        var best := Leaderboard.get_my_best(id)
        var best_text := "No time yet" if best < 0.0 else "Best: " + GameData.format_time(best)
        btn.text = "%s\n%s" % [GameData.TRACKS[id]["name"], best_text]

        btn.pressed.connect(_on_track_pressed.bind(id))
        %Grid.add_child(btn)

func _on_track_pressed(id: String) -> void:
    GameData.current_track = id
    get_tree().change_scene_to_file("res://scenes/player/race.tscn")
