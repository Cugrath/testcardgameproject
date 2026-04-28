extends Control

const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

const RARITY_COLORS: Array[Color] = [
	Color(0.78, 0.82, 0.92),  # NORMAL
	Color(0.55, 0.95, 0.55),  # UNCOMMON
	Color(0.45, 0.70, 1.00),  # RARE
	Color(0.95, 0.55, 1.00),  # ULTRA_RARE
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
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.06, 0.14, 1.0)
	_full_rect(bg)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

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
	title.add_theme_color_override("font_color", Color(0.85, 0.55, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Permanent for the rest of this run."
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.78, 0.82, 0.92))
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
		row.add_child(empty)

	for p in _options:
		row.add_child(_make_passive_card(p))

	var skip_btn := Button.new()
	skip_btn.text = "Skip"
	skip_btn.custom_minimum_size = Vector2(180, 44)
	skip_btn.pressed.connect(_on_skip)
	vbox.add_child(skip_btn)


func _make_passive_card(p: PassiveData) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(220, 280)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.10, 0.18, 1)
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(2)
	sb.border_color = RARITY_COLORS[clampi(p.rarity, 0, RARITY_COLORS.size() - 1)]
	panel.add_theme_stylebox_override("panel", sb)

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
	name_lbl.add_theme_color_override("font_color", RARITY_COLORS[clampi(p.rarity, 0, RARITY_COLORS.size() - 1)])
	col.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = p.description
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 14)
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(desc_lbl)

	var btn := Button.new()
	btn.text = "Take"
	btn.custom_minimum_size = Vector2(180, 36)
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
