extends Control
## Attach to root Control of leaderboard.tscn.
## Unique-name nodes: %TrackPicker (OptionButton), %Rows (VBoxContainer in a ScrollContainer),
## %MyRankLabel (Label), %BackButton (Button)

const ROW := preload("res://scenes/leaderboard_row.tscn")

var _track_ids: Array = []

func _ready() -> void:
    for id in GameData.TRACKS:
        _track_ids.append(id)
        %TrackPicker.add_item(GameData.TRACKS[id]["name"])

    %TrackPicker.item_selected.connect(func(i): show_track(_track_ids[i]))
    %BackButton.pressed.connect(func():
        get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))

    var start := _track_ids.find(GameData.current_track)
    %TrackPicker.select(max(start, 0))
    show_track(_track_ids[max(start, 0)])

func show_track(track_id: String) -> void:
    for c in %Rows.get_children():
        c.queue_free()

    var entries := Leaderboard.get_top(track_id, 50)
    if entries.is_empty():
        var l := Label.new()
        l.text = "No times yet. Be the first!"
        %Rows.add_child(l)

    var rank := 1
    for e in entries:
        var row := ROW.instantiate()
        %Rows.add_child(row)
        row.set_data(rank, e["name"], e["time"], e["player_id"] == Profile.player_id)
        rank += 1

    var my_rank := Leaderboard.get_my_rank(track_id)
    if my_rank == -1:
        %MyRankLabel.text = "You haven't set a time on this track."
    else:
        %MyRankLabel.text = "Your rank: #%d  (%s)" % [
            my_rank, GameData.format_time(Leaderboard.get_my_best(track_id))]
