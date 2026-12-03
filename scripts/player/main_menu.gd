extends Control
## Attach to root Control of main_menu.tscn.
## Unique-name nodes: %WelcomeLabel, %RaceButton, %GarageButton, %LeaderboardButton,
## %ChangeNameButton (optional), %QuitButton

func _ready() -> void:
    %WelcomeLabel.text = "Welcome, %s" % Profile.display_name
    %RaceButton.pressed.connect(func():
        get_tree().change_scene_to_file(GameData.TRACKS[GameData.current_track]["scene"]))
    %GarageButton.pressed.connect(func():
        get_tree().change_scene_to_file("res://scenes/garage.tscn"))
    %LeaderboardButton.pressed.connect(func():
        get_tree().change_scene_to_file("res://scenes/leaderboard.tscn"))
    %QuitButton.pressed.connect(func(): get_tree().quit())

    # Optional rename flow (also re-checks the secret name)
    if has_node("%ChangeNameButton"):
        %ChangeNameButton.pressed.connect(func():
            get_tree().change_scene_to_file("res://scenes/profile_create.tscn"))
