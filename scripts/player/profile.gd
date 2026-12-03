extends Node

const SAVE_PATH := "user://profile.json"

const SECRET_HASHES := {
    "PASTE_HASH_HERE": "secret_car",
}

signal car_unlocked(car_id: String)

var player_id := ""
var display_name := ""
var unlocked_cars: Array = ["starter"]
var selected_car := "starter"

func _ready() -> void:
    load_profile()

func has_profile() -> bool:
    return display_name != ""

func create_profile(new_name: String) -> void:
    player_id = Crypto.new().generate_random_bytes(16).hex_encode()
    display_name = new_name.strip_edges()
    check_secret(display_name)
    save_profile()

func rename(new_name: String) -> void:
    display_name = new_name.strip_edges()
    check_secret(display_name)
    save_profile()

func check_secret(name_to_check: String) -> void:
    var hashed := name_to_check.strip_edges().to_lower().sha256_text()
    if SECRET_HASHES.has(hashed):
        unlock_car(SECRET_HASHES[hashed])

func unlock_car(car_id: String) -> void:
    if not unlocked_cars.has(car_id):
        unlocked_cars.append(car_id)
        car_unlocked.emit(car_id)

func is_unlocked(car_id: String) -> bool:
    return unlocked_cars.has(car_id)

func save_profile() -> void:
    var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if f == null:
        push_error("Could not save profile")
        return
    f.store_string(JSON.stringify({
        "player_id": player_id,
        "display_name": display_name,
        "unlocked_cars": unlocked_cars,
        "selected_car": selected_car,
    }))

func load_profile() -> void:
    if not FileAccess.file_exists(SAVE_PATH):
        return
    var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
    if data is Dictionary:
        player_id = data.get("player_id", "")
        display_name = data.get("display_name", "")
        unlocked_cars = data.get("unlocked_cars", ["starter"])
        selected_car = data.get("selected_car", "starter")
