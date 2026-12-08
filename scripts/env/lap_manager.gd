extends Node
## Put this on the "Triggers" node (works on a plain Node or a Node3D).
## The FIRST Area3D child is the start/finish line. The other Area3D children are the
## checkpoints, and must be passed in the order they appear in the Scene dock.

signal lap_started
## delta = seconds ahead (-) or behind (+) your best lap at this checkpoint. NAN if there is no best lap yet.
signal checkpoint_reached(index: int, time: float, delta: float)
## delta = seconds versus the previous best lap. NAN on the first lap.
signal lap_completed(lap: int, time: float, is_best: bool, delta: float)
signal race_finished(total_time: float)
## Emitted whenever the running order changes. Array of racer nodes, 1st place first.
signal positions_changed(order: Array)

## Bodies in this group trigger the line and checkpoints (add the player to it in player.tscn)
@export var player_group := "player"
## Laps in the race. 0 = endless laps.
@export var total_laps := 3
## Ignore finish-line hits sooner than this after the lap began (stops accidental double triggers)
@export var min_lap_time := 2.0
## Optional Input Map action that sends the player back to the last checkpoint
@export var respawn_action := "respawn"
@export var respawn_height := 1.0

var start_finish: Area3D
var checkpoints: Array[Area3D] = []

var running := false
var laps_completed := 0
var current_time := 0.0
var last_lap_time := 0.0
var best_time := INF
var split_times: Array[float] = []   # this lap, time at each checkpoint passed so far
var best_splits: Array[float] = []   # same, for your best lap
var lap_times: Array[float] = []     # every completed lap in the current race

# --- Race positions (all racers, AI + player) ---
var progress := {}          # racer node -> {"laps": int, "cp": int, "finished": bool, "finish_order": int}
var order: Array = []       # racers sorted 1st..last
var _finish_count := 0

var _next_checkpoint := 0
var _respawn_transform := Transform3D.IDENTITY


func _ready() -> void:
    add_to_group("lap_manager")   # lets the HUD and race manager find this node

    for child in get_children():
        if child is Area3D and not child.is_in_group("boost_zone"):
            if start_finish == null:
                start_finish = child
            else:
                checkpoints.append(child)

    if start_finish == null:
        push_warning("LapManager: no Area3D children found under %s" % name)
        return

    start_finish.body_entered.connect(_on_start_finish_entered)
    for i in checkpoints.size():
        checkpoints[i].body_entered.connect(_on_checkpoint_entered.bind(i))

    _respawn_transform = _spawn_transform(start_finish)


func _process(delta: float) -> void:
    if running:
        current_time += delta
    _update_positions()
    if InputMap.has_action(respawn_action) and Input.is_action_just_pressed(respawn_action):
        respawn()


func _on_start_finish_entered(body: Node3D) -> void:
    _racer_start_finish(body)   # runs for every registered racer
    if not body.is_in_group(player_group):
        return
    if not running:
        _begin_race()
        return
    if current_time < min_lap_time:
        return
    if _next_checkpoint < checkpoints.size():
        return   # checkpoints were missed, so this lap doesn't count
    _finish_lap()


func _on_checkpoint_entered(body: Node3D, index: int) -> void:
    _racer_checkpoint(body, index)   # runs for every registered racer
    if not body.is_in_group(player_group) or not running:
        return
    if index != _next_checkpoint:
        return   # wrong order, or one already passed
    _next_checkpoint += 1
    split_times.append(current_time)
    _respawn_transform = _spawn_transform(checkpoints[index])

    var delta := NAN
    if index < best_splits.size():
        delta = current_time - best_splits[index]
    checkpoint_reached.emit(index, current_time, delta)


func _begin_race() -> void:
    # Crossing the line again after a finished race starts a fresh one
    if total_laps > 0 and laps_completed >= total_laps:
        laps_completed = 0
        lap_times.clear()
    _start_lap()


func _start_lap() -> void:
    running = true
    current_time = 0.0
    _next_checkpoint = 0
    split_times.clear()
    _respawn_transform = _spawn_transform(start_finish)
    lap_started.emit()


func _finish_lap() -> void:
    last_lap_time = current_time
    laps_completed += 1
    lap_times.append(last_lap_time)

    var delta := NAN
    if best_time != INF:
        delta = last_lap_time - best_time
    var is_best := last_lap_time < best_time
    if is_best:
        best_time = last_lap_time
        best_splits.assign(split_times)
    lap_completed.emit(laps_completed, last_lap_time, is_best, delta)

    if total_laps > 0 and laps_completed >= total_laps:
        running = false
        var total := 0.0
        for t in lap_times:
            total += t
        race_finished.emit(total)
        return

    _start_lap()   # laps run back to back


## Puts the player back at the last checkpoint they passed (or the start line).
func respawn() -> void:
    var player := get_tree().get_first_node_in_group(player_group) as Node3D
    if player == null:
        return
    player.global_transform = _respawn_transform
    if "velocity" in player:
        player.velocity = Vector3.ZERO


## Stops the timer and clears the current race (keeps your best lap and splits).
## Racers must be registered again afterwards.
func reset_run() -> void:
    running = false
    current_time = 0.0
    laps_completed = 0
    lap_times.clear()
    _next_checkpoint = 0
    split_times.clear()
    clear_racers()
    if start_finish:
        _respawn_transform = _spawn_transform(start_finish)


## Like reset_run(), and also forgets your best lap and splits.
func reset_all() -> void:
    reset_run()
    last_lap_time = 0.0
    best_time = INF
    best_splits.clear()


# ----------------------------------------------------------------------------
# Race positions
# ----------------------------------------------------------------------------

func register_racer(racer: Node3D) -> void:
    progress[racer] = {"laps": 0, "cp": 0, "finished": false, "finish_order": 0}


func clear_racers() -> void:
    progress.clear()
    order.clear()
    _finish_count = 0


## 1 = first place. Returns 0 if the racer isn't registered.
func get_race_position(racer: Node3D) -> int:
    return order.find(racer) + 1


func _racer_start_finish(body: Node3D) -> void:
    if not progress.has(body) or progress[body].finished:
        return
    var p = progress[body]
    if p.cp < checkpoints.size():
        return   # missed a checkpoint, lap doesn't count
    p.laps += 1
    p.cp = 0
    if total_laps > 0 and p.laps >= total_laps:
        p.finished = true
        _finish_count += 1
        p.finish_order = _finish_count


func _racer_checkpoint(body: Node3D, index: int) -> void:
    if not progress.has(body) or progress[body].finished:
        return
    if index == progress[body].cp:
        progress[body].cp += 1


func _racer_score(racer: Node3D) -> float:
    var p = progress[racer]
    if p.finished:
        return 1.0e9 - p.finish_order   # finished racers keep their finishing order
    var target: Area3D = checkpoints[p.cp] if p.cp < checkpoints.size() else start_finish
    var dist := racer.global_position.distance_to(target.global_position)
    # laps matter most, then checkpoints passed, then how close you are to the next one
    return p.laps * 1.0e6 + p.cp * 1.0e4 - dist


func _update_positions() -> void:
    if progress.is_empty():
        return
    # drop racers that have been freed
    for r in progress.keys():
        if not is_instance_valid(r):
            progress.erase(r)
    if progress.is_empty():
        return
    var new_order: Array = progress.keys()
    new_order.sort_custom(func(a, b): return _racer_score(a) > _racer_score(b))
    if new_order != order:
        order = new_order
        positions_changed.emit(order)


# ----------------------------------------------------------------------------

func _spawn_transform(area: Area3D) -> Transform3D:
    # Faces the same way as the trigger's rotation around Y, so rotate your triggers
    # so their -Z points in the direction of travel.
    var basis := Basis(Vector3.UP, area.global_rotation.y)
    return Transform3D(basis, area.global_position + Vector3.UP * respawn_height)


static func format_time(t: float) -> String:
    if t == INF:
        return "--:--.---"
    var minutes := int(t) / 60
    var seconds := fmod(t, 60.0)
    return "%d:%06.3f" % [minutes, seconds]
