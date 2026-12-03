extends HBoxContainer
## Attach to root HBoxContainer of leaderboard_row.tscn.
## Children (unique names): %Rank, %PlayerName, %Time (all Labels)

func set_data(rank: int, player_name: String, time_sec: float, highlight := false) -> void:
    %Rank.text = str(rank)
    %PlayerName.text = player_name
    %Time.text = GameData.format_time(time_sec)
    if highlight:
        modulate = Color(1.0, 0.85, 0.3)
