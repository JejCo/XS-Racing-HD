extends Node

const SAVE_PATH := "user://leaderboard.json"

# track_id -> { player_id: { "name": String, "time": float } }
var boards := {}

func _ready() -> void:
    if FileAccess.file_exists(SAVE_PATH):
        var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
        if data is Dictionary:
            boards = data

func submit_time(track_id: String, time_sec: float) -> bool:
    var board: Dictionary = boards.get(track_id, {})
    var existing = board.get(Profile.player_id)
    var is_best: bool = existing == null or time_sec < existing["time"]
    if is_best:
        board[Profile.player_id] = {"name": Profile.display_name, "time": time_sec}
        boards[track_id] = board
        _save()
    return is_best

func get_top(track_id: String, count := 10) -> Array:
    var board: Dictionary = boards.get(track_id, {})
    var entries: Array = []
    for pid in board:
        var e: Dictionary = board[pid].duplicate()
        e["player_id"] = pid
        entries.append(e)
    entries.sort_custom(func(a, b): return a["time"] < b["time"])
    return entries.slice(0, count)

func get_my_rank(track_id: String) -> int:
    var all := get_top(track_id, 100000)
    for i in all.size():
        if all[i]["player_id"] == Profile.player_id:
            return i + 1
    return -1

func get_my_best(track_id: String) -> float:
    var e = boards.get(track_id, {}).get(Profile.player_id)
    return e["time"] if e != null else -1.0

func _save() -> void:
    var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if f:
        f.store_string(JSON.stringify(boards))
