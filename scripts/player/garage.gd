extends Control
## Attach to root Control of garage.tscn.
## Unique-name nodes: %Grid (GridContainer, columns = 3), %BackButton, %SelectedLabel
## Cards are built in code, so no extra scenes are needed.

func _ready() -> void:
    %BackButton.pressed.connect(func():
        get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
    Profile.car_unlocked.connect(func(_id): _build())
    _build()

func _build() -> void:
    for c in %Grid.get_children():
        c.queue_free()

    for car_id in GameData.CARS:
        var car: Dictionary = GameData.CARS[car_id]
        var unlocked := Profile.is_unlocked(car_id)

        # Hide secret cars completely until unlocked
        if car.get("secret", false) and not unlocked:
            continue

        var btn := Button.new()
        btn.custom_minimum_size = Vector2(360, 220)
        btn.text = car.get("real_name", car["name"]) if unlocked else "Locked"
        btn.disabled = not unlocked
        btn.toggle_mode = true
        btn.button_pressed = (Profile.selected_car == car_id)
        btn.pressed.connect(_on_car_pressed.bind(car_id))
        %Grid.add_child(btn)

    _update_label()

func _on_car_pressed(car_id: String) -> void:
    Profile.selected_car = car_id
    Profile.save_profile()
    _build()

func _update_label() -> void:
    var car: Dictionary = GameData.CARS.get(Profile.selected_car, {})
    %SelectedLabel.text = "Selected: %s" % car.get("real_name", car.get("name", "-"))
