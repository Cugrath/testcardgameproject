extends PanelContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("hand_index")


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.play_card(int(data["hand_index"]))
