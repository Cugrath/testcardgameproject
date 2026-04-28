extends Control

const CARD_SCENE := preload("res://scenes/card.tscn")
const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

const RARITY_COLORS: Array[Color] = [
	Color(0.78, 0.82, 0.92),
	Color(0.55, 0.95, 0.55),
	Color(0.45, 0.70, 1.00),
	Color(0.95, 0.55, 1.00),
]

var _card_offers: Array[CardData] = []
var _passive_offers: Array[PassiveData] = []
var _gold_label: Label
var _entries: Array = []  # [{type, ref, btn, price, sold}] for each row


func _ready() -> void:
	_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_roll_offers()
	_build_ui()
	if not GameState.gold_changed.is_connected(_refresh_buttons):
		GameState.gold_changed.connect(_refresh_buttons)


func _full_rect(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


func _roll_offers() -> void:
	_card_offers = GameState.roll_reward_options(3)
	_passive_offers = GameState.roll_passive_options(2)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.10, 0.05, 1.0)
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

	_gold_label = Label.new()
	_gold_label.add_theme_font_size_override("font_size", 22)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.30))
	_gold_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_gold_label.add_theme_constant_override("outline_size", 4)
	_gold_label.anchor_left = 1.0
	_gold_label.anchor_top = 0.0
	_gold_label.anchor_right = 1.0
	_gold_label.anchor_bottom = 0.0
	_gold_label.offset_left = -240.0
	_gold_label.offset_top = 16.0
	_gold_label.offset_right = -16.0
	_gold_label.offset_bottom = 50.0
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_gold_label)
	_refresh_gold_label()

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(1100, 720)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Shop"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.30))
	vbox.add_child(title)

	# Cards row
	var cards_label := Label.new()
	cards_label.text = "Cards"
	cards_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(cards_label)

	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 16)
	vbox.add_child(cards_row)
	for card in _card_offers:
		cards_row.add_child(_make_card_offer(card))

	# Passives row
	var pass_label := Label.new()
	pass_label.text = "Passives"
	pass_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(pass_label)

	var pass_row := HBoxContainer.new()
	pass_row.add_theme_constant_override("separation", 16)
	vbox.add_child(pass_row)
	for p in _passive_offers:
		pass_row.add_child(_make_passive_offer(p))

	# Services row
	var svc_label := Label.new()
	svc_label.text = "Services"
	svc_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(svc_label)

	var svc_row := HBoxContainer.new()
	svc_row.add_theme_constant_override("separation", 16)
	vbox.add_child(svc_row)

	svc_row.add_child(_make_service("Heal +%d HP" % GameState.SHOP_HEAL_AMOUNT, GameState.SHOP_HEAL_PRICE, _on_buy_heal))
	svc_row.add_child(_make_service("Remove a Card", GameState.REMOVE_CARD_PRICE, _on_buy_remove))

	var leave_btn := Button.new()
	leave_btn.text = "Leave Shop"
	leave_btn.custom_minimum_size = Vector2(220, 40)
	leave_btn.pressed.connect(_on_leave)
	vbox.add_child(leave_btn)


func _make_card_offer(card: CardData) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var view := CARD_SCENE.instantiate()
	col.add_child(view)
	view.set_card(card, -1)
	var price: int = GameState.CARD_PRICES[clampi(card.rarity, 0, GameState.CARD_PRICES.size() - 1)]
	var btn := Button.new()
	btn.text = "Buy (%d g)" % price
	btn.custom_minimum_size = Vector2(160, 36)
	btn.pressed.connect(_on_buy_card.bind(card, btn))
	col.add_child(btn)
	_entries.append({"kind": "card", "btn": btn, "price": price, "sold": false})
	_update_button(btn, price)
	return col


func _make_passive_offer(p: PassiveData) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(220, 220)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.10, 0.18, 1)
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(2)
	sb.border_color = RARITY_COLORS[clampi(p.rarity, 0, RARITY_COLORS.size() - 1)]
	panel.add_theme_stylebox_override("panel", sb)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)
	var name_lbl := Label.new()
	name_lbl.text = p.display_name
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.add_theme_color_override("font_color", RARITY_COLORS[clampi(p.rarity, 0, RARITY_COLORS.size() - 1)])
	col.add_child(name_lbl)
	var desc_lbl := Label.new()
	desc_lbl.text = p.description
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 13)
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(desc_lbl)
	var price: int = GameState.PASSIVE_PRICES[clampi(p.rarity, 0, GameState.PASSIVE_PRICES.size() - 1)]
	var btn := Button.new()
	btn.text = "Buy (%d g)" % price
	btn.custom_minimum_size = Vector2(180, 36)
	btn.pressed.connect(_on_buy_passive.bind(p, btn))
	col.add_child(btn)
	_entries.append({"kind": "passive", "btn": btn, "price": price, "sold": false})
	_update_button(btn, price)
	return panel


func _make_service(label: String, price: int, cb: Callable) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(260, 110)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)
	var name_lbl := Label.new()
	name_lbl.text = label
	name_lbl.add_theme_font_size_override("font_size", 18)
	col.add_child(name_lbl)
	var btn := Button.new()
	btn.text = "Buy (%d g)" % price
	btn.custom_minimum_size = Vector2(220, 36)
	btn.pressed.connect(cb.bind(btn))
	col.add_child(btn)
	_entries.append({"kind": "service", "btn": btn, "price": price, "sold": false})
	_update_button(btn, price)
	return panel


func _update_button(btn: Button, price: int) -> void:
	btn.disabled = GameState.gold < price


func _refresh_gold_label() -> void:
	if _gold_label != null:
		_gold_label.text = "Gold: %d" % GameState.gold


func _refresh_buttons() -> void:
	_refresh_gold_label()
	for e in _entries:
		if e.sold:
			continue
		_update_button(e.btn, e.price)


func _mark_sold(btn: Button) -> void:
	for e in _entries:
		if e.btn == btn:
			e.sold = true
			break
	btn.text = "Sold"
	btn.disabled = true


func _on_buy_card(card: CardData, btn: Button) -> void:
	var price: int = GameState.CARD_PRICES[clampi(card.rarity, 0, GameState.CARD_PRICES.size() - 1)]
	if not GameState.spend_gold(price):
		return
	GameState.add_card(card)
	_mark_sold(btn)


func _on_buy_passive(p: PassiveData, btn: Button) -> void:
	var price: int = GameState.PASSIVE_PRICES[clampi(p.rarity, 0, GameState.PASSIVE_PRICES.size() - 1)]
	if not GameState.spend_gold(price):
		return
	GameState.acquire_passive(p)
	_mark_sold(btn)


func _on_buy_heal(btn: Button) -> void:
	if not GameState.spend_gold(GameState.SHOP_HEAL_PRICE):
		return
	GameState.player_hp = mini(GameState.player_hp + GameState.SHOP_HEAL_AMOUNT, GameState.player_max_hp)
	GameState.player_stats_changed.emit()
	_mark_sold(btn)


func _on_buy_remove(btn: Button) -> void:
	# Open a deck-wide remove overlay.
	_open_remove_overlay(btn)


func _open_remove_overlay(svc_btn: Button) -> void:
	var overlay := Control.new()
	_full_rect(overlay)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var backdrop := ColorRect.new()
	_full_rect(backdrop)
	backdrop.color = Color(0, 0, 0, 0.75)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(backdrop)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(960, 640)
	overlay.add_child(panel)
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
	title.text = "Click Remove on the card you want to delete (%d gold)" % GameState.REMOVE_CARD_PRICE
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(120, 36)
	cancel_btn.pressed.connect(overlay.queue_free)
	header.add_child(cancel_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	var cards: Array[CardData] = GameState.full_deck()
	cards.sort_custom(func(a: CardData, b: CardData) -> bool: return a.display_name < b.display_name)
	for card in cards:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		grid.add_child(col)
		var view := CARD_SCENE.instantiate()
		col.add_child(view)
		view.set_card(card, -1)
		var btn := Button.new()
		btn.text = "Remove"
		btn.custom_minimum_size = Vector2(140, 32)
		btn.pressed.connect(_on_confirm_remove.bind(card, overlay, svc_btn))
		col.add_child(btn)


func _on_confirm_remove(card: CardData, overlay: Control, svc_btn: Button) -> void:
	if not GameState.spend_gold(GameState.REMOVE_CARD_PRICE):
		overlay.queue_free()
		return
	GameState.remove_card(card)
	_mark_sold(svc_btn)
	overlay.queue_free()


func _on_leave() -> void:
	GameState.complete_side_phase()
