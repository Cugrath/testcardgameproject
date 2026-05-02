extends Control

const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

const RARITY_COLORS: Array[Color] = [
	BlueprintStyle.RARITY_NORMAL,
	BlueprintStyle.RARITY_UNCOMMON,
	BlueprintStyle.RARITY_RARE,
	BlueprintStyle.RARITY_ULTRA,
]

var _options: Array[PassiveData] = []
var _resolved: bool = false


func _ready() -> void:
	_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_options = GameState.roll_passive_options(GameState.PASSIVE_OPTION_COUNT)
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

	var hud := HBoxContainer.new()
	hud.set_script(PLAYER_STATS_HUD_SCRIPT)
	hud.anchor_left = 0.0
	hud.anchor_top = 0.0
	hud.offset_left = 16.0
	hud.offset_top = 16.0
	add_child(hud)

	var center := CenterContainer.new()
	_full_rect(center)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 26)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	var title := Label.new()
	title.text = "Choose a Passive"
	title.add_theme_font_size_override("font_size", 36)
	BlueprintStyle.style_label(title, BlueprintStyle.NODE_PASSIVE, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Permanent for the rest of this run."
	subtitle.add_theme_font_size_override("font_size", 14)
	BlueprintStyle.style_label(subtitle, BlueprintStyle.TEXT_MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(subtitle)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(row)

	if _options.is_empty():
		var empty := Label.new()
		empty.text = "No passives available."
		empty.add_theme_font_size_override("font_size", 18)
		BlueprintStyle.style_label(empty, BlueprintStyle.TEXT_MUTED)
		row.add_child(empty)

	for p in _options:
		row.add_child(_make_passive_card(p))

	var skip_btn := Button.new()
	skip_btn.text = "Skip"
	skip_btn.custom_minimum_size = Vector2(180, 44)
	BlueprintStyle.style_button(skip_btn)
	skip_btn.pressed.connect(_on_skip)
	vbox.add_child(skip_btn)


func _make_passive_card(p: PassiveData) -> Control:
	var rarity_color: Color = RARITY_COLORS[clampi(p.rarity, 0, RARITY_COLORS.size() - 1)]
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(220, 280)
	BlueprintStyle.style_panel(panel, BlueprintStyle.PANEL, rarity_color)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var name_lbl := Label.new()
	name_lbl.text = p.display_name
	name_lbl.add_theme_font_size_override("font_size", 18)
	BlueprintStyle.style_label(name_lbl, rarity_color)
	col.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = p.description
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 14)
	BlueprintStyle.style_label(desc_lbl, BlueprintStyle.TEXT_MUTED)
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(desc_lbl)

	var btn := Button.new()
	btn.text = "Take"
	btn.custom_minimum_size = Vector2(180, 36)
	BlueprintStyle.style_button(btn, rarity_color)
	btn.pressed.connect(_on_take.bind(p))
	col.add_child(btn)

	return panel


func _on_take(p: PassiveData) -> void:
	if _resolved:
		return
	_resolved = true
	GameState.acquire_passive(p)
	GameState.complete_side_phase()


func _on_skip() -> void:
	if _resolved:
		return
	_resolved = true
	GameState.complete_side_phase()
