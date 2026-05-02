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
	add_child(BlueprintStyle.make_screen_bg())

	var center := CenterContainer.new()
	_full_rect(center)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 28)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	# Brand title in warm gold so it pops off the blueprint paper. Big outline
	# keeps it readable against the grid lines.
	var title := Label.new()
	title.text = "Archideck"
	title.add_theme_font_size_override("font_size", 96)
	title.add_theme_color_override("font_color", BlueprintStyle.ACCENT_GOLD)
	title.add_theme_color_override("font_outline_color", BlueprintStyle.OUTLINE_DARK)
	title.add_theme_constant_override("outline_size", 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var tagline := Label.new()
	tagline.text = "Deckbuilding roguelike — drafted, drawn, drilled."
	tagline.add_theme_font_size_override("font_size", 16)
	BlueprintStyle.style_label(tagline, BlueprintStyle.TEXT_MUTED)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(tagline)

	var begin_btn := Button.new()
	begin_btn.text = "Begin Run"
	begin_btn.custom_minimum_size = Vector2(280, 60)
	begin_btn.add_theme_font_size_override("font_size", 26)
	BlueprintStyle.style_button(begin_btn, BlueprintStyle.ACCENT)
	begin_btn.pressed.connect(_on_begin)
	vbox.add_child(begin_btn)


func _on_begin() -> void:
	GameState.begin_run()
