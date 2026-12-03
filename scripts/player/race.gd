extends Node
## Attach to the root Node of race.tscn (replaces the earlier race.gd).
## This one scene is used for EVERY track: it loads GameData.current_track at runtime.
##
## Unique-name nodes (UI inside a CanvasLayer):
##   %TimerLabel, %CountdownLabel, %LapLabel (optional)
##   %ResultsPanel (hidden) containing %ResultLabel, %RetryButton, %LeaderboardButton, %MenuButton

@export var countdown_seconds := 3

var track: Track
var car: Node3D
var track_id := ""
var racing := false
var elapsed := 0.0
var lap := 0
var _checkpoints_hit: Dictionary = {}

func _ready() -> void:
    track_id = GameData.current_track
    %ResultsPanel.hide()
    %RetryButton.pressed.connect(func(): get_tree().reload_current_scene())
    %LeaderboardButton.pressed.connect(func():
        get_tree().change_scene_to_file("res://scenes/player/leaderboard.tscn"))
    %MenuButton.pressed.connect(func():
        get_tree().change_scene_to_file("res://scenes/player/main_menu.tscn"))

    _load_track()
    _spawn_car()
    _set_car_enabled(false)
    _update_lap_label()
    _run_countdown()

func _load_track() -> void:
    var packed: PackedScene = load(GameData.TRACKS[track_id]["scene"])
    track = packed.instantiate() as Track
    if track == null:
        push_error("Track root for '%s' needs the Track script attached." % track_id)
        return
    add_child(track)
    move_child(track, 0)
    track.finish_crossed.connect(_on_finish_crossed)
    track.checkpoint_reached.connect(func(i): if racing: _checkpoints_hit[i] = true)

func _spawn_car() -> void:
    var car_id := Profile.selected_car
    if not Profile.is_unlocked(car_id):
        car_id = "starter"
    var packed: PackedScene = load(GameData.CARS[car_id]["scene"])
    car = packed.instantiate()
    car.add_to_group("player_car")      # the finish line and checkpoints look for this group
    track.add_child(car)
    car.global_transform = track.spawn_point.global_transform

## If your car script has set_controls_enabled(bool), that is used. Otherwise a
## RigidBody3D/VehicleBody3D is frozen, or physics processing is switched off.
func _set_car_enabled(enabled: bool) -> void:
    if car == null:
        return
    if car.has_method("set_controls_enabled"):
        car.set_controls_enabled(enabled)
    elif car is RigidBody3D:
        car.freeze = not enabled
    else:
        car.set_physics_process(enabled)

func _run_countdown() -> void:
    for i in range(countdown_seconds, 0, -1):
        %CountdownLabel.text = str(i)
        await get_tree().create_timer(1.0).timeout
    %CountdownLabel.text = "GO!"
    _start_race()
    await get_tree().create_timer(0.8).timeout
    %CountdownLabel.text = ""

func _start_race() -> void:
    elapsed = 0.0
    lap = 0
    _checkpoints_hit.clear()
    racing = true
    _set_car_enabled(true)

func _process(delta: float) -> void:
    if racing:
        elapsed += delta
        %TimerLabel.text = GameData.format_time(elapsed)

func _on_finish_crossed() -> void:
    if not racing or elapsed < 2.0:     # ignore the spawn overlapping the line
        return
    if _checkpoints_hit.size() < track.checkpoint_count:
        return                          # missed a checkpoint: lap doesn't count
    lap += 1
    _checkpoints_hit.clear()
    _update_lap_label()
    if lap >= track.laps:
        racing = false
        _set_car_enabled(false)
        _show_results()

func _update_lap_label() -> void:
    if has_node("%LapLabel"):
        %LapLabel.text = "Lap %d / %d" % [min(lap + 1, track.laps), track.laps]

func _show_results() -> void:
    var text := "%s\nTime: %s" % [GameData.TRACKS[track_id]["name"], GameData.format_time(elapsed)]
    if elapsed < track.min_valid_time:
        text += "\nTime rejected (too fast)."
    else:
        if Leaderboard.submit_time(track_id, elapsed):
            text += "\nNew personal best!"
        var rank := Leaderboard.get_my_rank(track_id)
        if rank != -1:
            text += "\nRank: #%d" % rank
    %ResultLabel.text = text
    %ResultsPanel.show()