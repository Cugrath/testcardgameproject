extends Control


func _ready() -> void:
	_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()


func _full_rect(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


func _build_ui() -> void:
	var won: bool = GameState.run_complete
	add_child(BlueprintStyle.make_screen_bg())

	var center := CenterContainer.new()
	_full_rect(center)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 28)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	# Win/loss color is the only place we deviate from the blueprint palette —
	# success-mint vs danger-coral keeps the result readable at a glance.
	var title := Label.new()
	title.text = "RUN COMPLETE" if won else "RUN FAILED"
	title.add_theme_font_size_override("font_size", 96)
	title.add_theme_color_override("font_color", BlueprintStyle.SUCCESS if won else BlueprintStyle.DANGER)
	title.add_theme_color_override("font_outline_color", BlueprintStyle.OUTLINE_DARK)
	title.add_theme_constant_override("outline_size", 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var summary := Label.new()
	var passive_count: int = GameState.passives_owned.size()
	var deck_count: int = GameState.full_deck().size()
	summary.text = "Passives: %d   Deck size: %d   Gold: %d" % [passive_count, deck_count, GameState.gold]
	summary.add_theme_font_size_override("font_size", 20)
	BlueprintStyle.style_label(summary, BlueprintStyle.TEXT_MUTED)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(summary)

	var btn := Button.new()
	btn.text = "Return to Title"
	btn.custom_minimum_size = Vector2(280, 56)
	btn.add_theme_font_size_override("font_size", 22)
	BlueprintStyle.style_button(btn, BlueprintStyle.ACCENT)
	btn.pressed.connect(_on_return)
	vbox.add_child(btn)


func _on_return() -> void:
	GameState.start_intro_phase()
