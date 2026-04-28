extends Control

const CARD_SCENE := preload("res://scenes/card.tscn")
const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

var _options: Array[CardData] = []
var _remove_overlay: Control
var _remove_grid: GridContainer
var _resolved: bool = false


func _ready() -> void:
	_make_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_options = GameState.current_reward_options.duplicate()
	if _options.is_empty():
		_options = GameState.roll_reward_options(GameState.REWARD_OPTION_COUNT)
	_build_main_ui()
	_build_remove_overlay()
	_build_player_stats_hud()


func _build_player_stats_hud() -> void:
	var hud := HBoxContainer.new()
	hud.set_script(PLAYER_STATS_HUD_SCRIPT)
	hud.name = "PlayerStatsHUD"
	hud.anchor_left = 0.0
	hud.anchor_top = 0.0
	hud.anchor_right = 0.0
	hud.anchor_bottom = 0.0
	hud.offset_left = 16.0
	hud.offset_top = 16.0
	add_child(hud)


func _make_full_rect(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH


func _center_pin(c: Control) -> void:
	c.anchor_left = 0.5
	c.anchor_top = 0.5
	c.anchor_right = 0.5
	c.anchor_bottom = 0.5
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH


func _build_main_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.08, 0.12, 1)
	_make_full_rect(bg)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var panel := PanelContainer.new()
	_center_pin(panel)
	panel.custom_minimum_size = Vector2(900, 540)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Choose a Reward"
	title.add_theme_font_size_override("font_size", 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Add one of these cards, remove a card from your deck, or skip."
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.modulate = Color(0.75, 0.78, 0.85, 1)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(subtitle)

	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 32)
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(cards_row)

	for card in _options:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 10)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		cards_row.add_child(col)

		var card_view := CARD_SCENE.instantiate()
		col.add_child(card_view)
		card_view.set_card(card, -1)

		var add_btn := Button.new()
		add_btn.text = "Add to Deck"
		add_btn.custom_minimum_size = Vector2(140, 44)
		add_btn.pressed.connect(_on_add_card.bind(card))
		col.add_child(add_btn)

	var buttons_row := HBoxContainer.new()
	buttons_row.add_theme_constant_override("separation", 24)
	buttons_row.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(buttons_row)

	var remove_btn := Button.new()
	remove_btn.text = "Remove a Card"
	remove_btn.custom_minimum_size = Vector2(180, 48)
	remove_btn.pressed.connect(_open_remove_overlay)
	buttons_row.add_child(remove_btn)

	var skip_btn := Button.new()
	skip_btn.text = "Skip Rewards"
	skip_btn.custom_minimum_size = Vector2(180, 48)
	skip_btn.pressed.connect(_on_skip)
	buttons_row.add_child(skip_btn)


func _build_remove_overlay() -> void:
	_remove_overlay = Control.new()
	_make_full_rect(_remove_overlay)
	_remove_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_remove_overlay.visible = false
	add_child(_remove_overlay)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.75)
	_make_full_rect(backdrop)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_remove_overlay.add_child(backdrop)

	var panel := PanelContainer.new()
	_center_pin(panel)
	panel.custom_minimum_size = Vector2(960, 640)
	_remove_overlay.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "Click Remove on the card you want to delete"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(120, 36)
	cancel_btn.pressed.connect(_close_remove_overlay)
	header.add_child(cancel_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_remove_grid = GridContainer.new()
	_remove_grid.columns = 5
	_remove_grid.add_theme_constant_override("h_separation", 12)
	_remove_grid.add_theme_constant_override("v_separation", 12)
	_remove_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_remove_grid)


func _open_remove_overlay() -> void:
	for child in _remove_grid.get_children():
		child.queue_free()
	var cards: Array[CardData] = GameState.full_deck()
	cards.sort_custom(func(a: CardData, b: CardData) -> bool: return a.display_name < b.display_name)
	for card in cards:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		_remove_grid.add_child(col)
		var view := CARD_SCENE.instantiate()
		col.add_child(view)
		view.set_card(card, -1)
		var btn := Button.new()
		btn.text = "Remove"
		btn.custom_minimum_size = Vector2(140, 32)
		btn.pressed.connect(_on_remove_card.bind(card))
		col.add_child(btn)
	_remove_overlay.visible = true


func _close_remove_overlay() -> void:
	_remove_overlay.visible = false


func _on_add_card(card: CardData) -> void:
	if _resolved:
		return
	_resolved = true
	GameState.add_card(card)
	GameState.complete_reward_phase()


func _on_remove_card(card: CardData) -> void:
	if _resolved:
		return
	_resolved = true
	GameState.remove_card(card)
	GameState.complete_reward_phase()


func _on_skip() -> void:
	if _resolved:
		return
	_resolved = true
	GameState.complete_reward_phase()
