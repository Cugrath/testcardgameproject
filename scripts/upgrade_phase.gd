extends Control

const CARD_SCENE := preload("res://scenes/card.tscn")
const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

var _resolved: bool = false
var _grid: GridContainer


func _ready() -> void:
	_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	_populate()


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

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(1100, 700)
	BlueprintStyle.style_panel(panel, BlueprintStyle.PANEL, BlueprintStyle.NODE_UPGRADE)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "Choose a card to UPGRADE"
	title.add_theme_font_size_override("font_size", 26)
	BlueprintStyle.style_label(title, BlueprintStyle.NODE_UPGRADE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var skip_btn := Button.new()
	skip_btn.text = "Skip"
	skip_btn.custom_minimum_size = Vector2(120, 36)
	BlueprintStyle.style_button(skip_btn)
	skip_btn.pressed.connect(_on_skip)
	header.add_child(skip_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_grid)


func _populate() -> void:
	var cards: Array[CardData] = GameState.full_deck()
	cards.sort_custom(func(a: CardData, b: CardData) -> bool: return a.display_name < b.display_name)
	for card in cards:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		_grid.add_child(col)
		var view := CARD_SCENE.instantiate()
		col.add_child(view)
		view.set_card(card, -1)
		var btn := Button.new()
		var has_path: bool = not card.upgraded_path.is_empty()
		var upgradable: bool = not card.is_upgraded and has_path
		if upgradable:
			btn.text = "Upgrade"
		elif card.is_upgraded:
			btn.text = "Already Upgraded"
		else:
			btn.text = "No Upgrade"
		btn.disabled = not upgradable
		btn.custom_minimum_size = Vector2(140, 32)
		BlueprintStyle.style_button(btn, BlueprintStyle.NODE_UPGRADE)
		btn.pressed.connect(_on_upgrade.bind(card))
		col.add_child(btn)


func _on_upgrade(card: CardData) -> void:
	if _resolved:
		return
	# Open a preview modal showing base vs upgraded so the player can confirm.
	var upgraded_res := load(card.upgraded_path)
	if not (upgraded_res is CardData):
		return
	_open_preview(card, upgraded_res as CardData)


func _open_preview(base: CardData, upgraded: CardData) -> void:
	var overlay := Control.new()
	_full_rect(overlay)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var backdrop := ColorRect.new()
	_full_rect(backdrop)
	backdrop.color = Color(0.02, 0.08, 0.20, 0.85)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(backdrop)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(720, 480)
	BlueprintStyle.style_panel(panel, BlueprintStyle.PANEL, BlueprintStyle.NODE_UPGRADE)
	overlay.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	margin.add_child(vbox)
	var title := Label.new()
	title.text = "Confirm Upgrade?"
	title.add_theme_font_size_override("font_size", 28)
	BlueprintStyle.style_label(title, BlueprintStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var compare_row := HBoxContainer.new()
	compare_row.add_theme_constant_override("separation", 36)
	compare_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(compare_row)
	compare_row.add_child(_make_preview_column("Current", base))

	var arrow := Label.new()
	arrow.text = "→"
	arrow.add_theme_font_size_override("font_size", 48)
	BlueprintStyle.style_label(arrow, BlueprintStyle.NODE_UPGRADE)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	compare_row.add_child(arrow)

	compare_row.add_child(_make_preview_column("Upgraded", upgraded))

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 24)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_row)
	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(180, 44)
	BlueprintStyle.style_button(cancel_btn)
	cancel_btn.pressed.connect(overlay.queue_free)
	btn_row.add_child(cancel_btn)
	var confirm_btn := Button.new()
	confirm_btn.text = "Confirm Upgrade"
	confirm_btn.custom_minimum_size = Vector2(220, 44)
	BlueprintStyle.style_button(confirm_btn, BlueprintStyle.SUCCESS)
	confirm_btn.pressed.connect(_confirm_upgrade.bind(base, overlay))
	btn_row.add_child(confirm_btn)


func _make_preview_column(label_text: String, card: CardData) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var heading := Label.new()
	heading.text = label_text
	heading.add_theme_font_size_override("font_size", 16)
	BlueprintStyle.style_label(heading, BlueprintStyle.TEXT_MUTED)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(heading)
	var view := CARD_SCENE.instantiate()
	col.add_child(view)
	view.set_card(card, -1)
	return col


func _confirm_upgrade(base: CardData, overlay: Control) -> void:
	if _resolved:
		overlay.queue_free()
		return
	if not GameState.upgrade_card(base):
		overlay.queue_free()
		return
	_resolved = true
	overlay.queue_free()
	GameState.complete_side_phase()


func _on_skip() -> void:
	if _resolved:
		return
	_resolved = true
	GameState.complete_side_phase()
