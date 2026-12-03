extends Node
## Autoload name: GameData  (replaces the earlier game_data.gd)

# Edit the car scene paths to match your scenes/cars folder.
const CARS := {
    "starter": {"name": "Starter", "scene": "res://scenes/cars/starter.tscn", "secret": false},
    "sport":   {"name": "Sport",   "scene": "res://scenes/cars/sport.tscn",   "secret": false},
    "secret_car": {"name": "???", "real_name": "Ghost", "scene": "res://scenes/cars/secret_car.tscn", "secret": true},
}

# The key is the leaderboard ID. Don't rename keys after release or old times are orphaned.
# "dev": true hides a track from release builds (menus + leaderboards).
const TRACKS := {
    "accel":    {"name": "Accel",    "scene": "res://scenes/tracks/accel.tscn"},
    "clover":   {"name": "Clover",   "scene": "res://scenes/tracks/clover.tscn"},
    "dropzn":   {"name": "Dropzn",   "scene": "res://scenes/tracks/dropzn.tscn"},
    "frito":    {"name": "Frito",    "scene": "res://scenes/tracks/frito.tscn"},
    "future":   {"name": "Future",   "scene": "res://scenes/tracks/future.tscn"},
    "gamblr":   {"name": "Gamblr",   "scene": "res://scenes/tracks/gamblr.tscn"},
    "indust":   {"name": "Indust",   "scene": "res://scenes/tracks/indust.tscn"},
    "neon":     {"name": "Neon",     "scene": "res://scenes/tracks/neon.tscn"},
    "planet":   {"name": "Planet",   "scene": "res://scenes/tracks/planet.tscn"},
    "ppsi2k":   {"name": "PPSI2K",   "scene": "res://scenes/tracks/ppsi2k.tscn"},
    "s711":     {"name": "S711",     "scene": "res://scenes/tracks/s711.tscn"},
    "skidpad":  {"name": "Skidpad",  "scene": "res://scenes/tracks/skidpad.tscn"},
    "test":     {"name": "Test",     "scene": "res://scenes/tracks/test.tscn", "dev": true},
}

var current_track := "accel"

## Track IDs shown to the player, in the order above.
func get_track_ids() -> Array:
    var ids: Array = []
    for id in TRACKS:
        if TRACKS[id].get("dev", false) and not OS.is_debug_build():
            continue
        ids.append(id)
    return ids

func format_time(t: float) -> String:
    var minutes := int(floor(t / 60.0))
    var seconds := fmod(t, 60.0)
    return "%d:%06.3f" % [minutes, seconds]