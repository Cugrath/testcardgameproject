extends Control

# Post-fight reward screen. Shows 3 randomized cards at randomly-rolled
# discounts (25 / 33 / 50 / 75% off), a discounted Remove-a-Card service, a
# button to enter the 3D shop, and a Continue-to-Map button. Multiple cards
# can be bought in one visit if the player can afford them. Going to the shop
# from this screen routes back through complete_reward_phase on shop exit
# (handled in GameState.complete_side_phase via pending_reward_completion).

const CARD_SCENE := preload("res://scenes/card.tscn")
const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")
# Blueprint price palette: faded blue strikethrough for original, mint
# discount with a brighter accent for the % suffix.
const ORIGINAL_PRICE_COLOR := "#7e95b5"
const DISCOUNT_PRICE_COLOR := "#a6ffd6"

var _options: Array[CardData] = []
var _buy_buttons: Array[Button] = []  # parallel to _options
var _remove_btn: Button
var _remove_overlay: Control
var _remove_grid: GridContainer
var _gold_label: Label
var _resolved: bool = false


func _ready() -> void:
	_make_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# current_reward_options + current_reward_discounts are populated by
	# GameState.start_reward_phase. Bail out cleanly if somehow empty.
	_options = GameState.current_reward_options.duplicate()
	if _options.is_empty():
		_options = GameState.roll_reward_options(GameState.REWARD_OPTION_COUNT)
		# Manual fallback: roll discounts here so the UI doesn't crash.
		GameState.current_reward_options = _options
		GameState.current_reward_discounts.clear()
		GameState.current_reward_sold.clear()
		for _c in _options:
			GameState.current_reward_discounts.append(GameState.REWARD_DISCOUNT_RATES[randi() % GameState.REWARD_DISCOUNT_RATES.size()])
			GameState.current_reward_sold.append(false)
	_build_main_ui()
	_build_remove_overlay()
	_build_player_stats_hud()
	if not GameState.gold_changed.is_connected(_refresh_buttons):
		GameState.gold_changed.connect(_refresh_buttons)
	_refresh_buttons()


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
	add_child(BlueprintStyle.make_screen_bg())

	# Gold readout in the top-right so the player can track spending without
	# rotating the HUD.
	_gold_label = Label.new()
	_gold_label.add_theme_font_size_override("font_size", 26)
	BlueprintStyle.style_label(_gold_label, BlueprintStyle.ACCENT_GOLD, true)
	_gold_label.anchor_left = 1.0
	_gold_label.anchor_top = 0.0
	_gold_label.anchor_right = 1.0
	_gold_label.anchor_bottom = 0.0
	_gold_label.offset_left = -260.0
	_gold_label.offset_top = 16.0
	_gold_label.offset_right = -16.0
	_gold_label.offset_bottom = 56.0
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_gold_label)

	var panel := PanelContainer.new()
	_center_pin(panel)
	panel.custom_minimum_size = Vector2(1100, 620)
	BlueprintStyle.style_panel(panel)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Battle Spoils — Discounted Cards"
	title.add_theme_font_size_override("font_size", 32)
	BlueprintStyle.style_label(title, BlueprintStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Buy any cards you can afford, remove a card from your deck, visit the shop, or continue."
	subtitle.add_theme_font_size_override("font_size", 14)
	BlueprintStyle.style_label(subtitle, BlueprintStyle.TEXT_MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(subtitle)

	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 32)
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(cards_row)

	_buy_buttons.clear()
	for i in _options.size():
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		cards_row.add_child(col)

		var card_view := CARD_SCENE.instantiate()
		col.add_child(card_view)
		card_view.set_card(_options[i], -1)

		# Price line: original strikethrough grey, discounted bright green +
		# discount % suffix so the player can see "wow that's 75% off". Use a
		# RichTextLabel because Godot Labels don't support strikethrough.
		var base_price: int = GameState.reward_card_base_price(i)
		var price: int = GameState.reward_card_price(i)
		var pct: int = int(round(GameState.reward_card_discount(i) * 100.0))
		var price_text := RichTextLabel.new()
		price_text.bbcode_enabled = true
		price_text.fit_content = true
		price_text.scroll_active = false
		price_text.autowrap_mode = TextServer.AUTOWRAP_OFF
		price_text.custom_minimum_size = Vector2(180, 28)
		price_text.add_theme_font_size_override("normal_font_size", 18)
		price_text.text = "[center][color=%s][s]$%d[/s][/color]  [color=%s]$%d[/color]  [color=%s](%d%% off)[/color][/center]" % [
			ORIGINAL_PRICE_COLOR, base_price,
			DISCOUNT_PRICE_COLOR, price,
			DISCOUNT_PRICE_COLOR, pct,
		]
		col.add_child(price_text)

		var add_btn := Button.new()
		add_btn.text = "Buy ($%d)" % price
		add_btn.custom_minimum_size = Vector2(180, 44)
		BlueprintStyle.style_button(add_btn, BlueprintStyle.SUCCESS)
		add_btn.pressed.connect(_on_buy_card.bind(i))
		col.add_child(add_btn)
		_buy_buttons.append(add_btn)

	var buttons_row := HBoxContainer.new()
	buttons_row.add_theme_constant_override("separation", 18)
	buttons_row.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(buttons_row)

	_remove_btn = Button.new()
	_remove_btn.text = "Remove a Card ($%d)" % GameState.REWARD_REMOVE_PRICE
	_remove_btn.custom_minimum_size = Vector2(220, 48)
	BlueprintStyle.style_button(_remove_btn, BlueprintStyle.DANGER)
	_remove_btn.pressed.connect(_open_remove_overlay)
	buttons_row.add_child(_remove_btn)

	var shop_btn := Button.new()
	shop_btn.text = "Go to Shop"
	shop_btn.custom_minimum_size = Vector2(180, 48)
	BlueprintStyle.style_button(shop_btn, BlueprintStyle.ACCENT_GOLD)
	shop_btn.pressed.connect(_on_go_to_shop)
	buttons_row.add_child(shop_btn)

	var continue_btn := Button.new()
	continue_btn.text = "Continue to Map"
	continue_btn.custom_minimum_size = Vector2(220, 48)
	BlueprintStyle.style_button(continue_btn, BlueprintStyle.ACCENT)
	continue_btn.pressed.connect(_on_continue)
	buttons_row.add_child(continue_btn)


func _build_remove_overlay() -> void:
	_remove_overlay = Control.new()
	_make_full_rect(_remove_overlay)
	_remove_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_remove_overlay.visible = false
	add_child(_remove_overlay)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.08, 0.20, 0.85)
	_make_full_rect(backdrop)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_remove_overlay.add_child(backdrop)

	var panel := PanelContainer.new()
	_center_pin(panel)
	panel.custom_minimum_size = Vector2(960, 640)
	BlueprintStyle.style_panel(panel)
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
	title.text = "Click Remove on the card you want to delete ($%d)" % GameState.REWARD_REMOVE_PRICE
	title.add_theme_font_size_override("font_size", 22)
	BlueprintStyle.style_label(title, BlueprintStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(120, 36)
	BlueprintStyle.style_button(cancel_btn)
	cancel_btn.pressed.connect(_close_remove_overlay)
	header.add_child(cancel_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_remove_grid = GridContainer.new()
	_remove_grid.columns = 4
	_remove_grid.add_theme_constant_override("h_separation", 12)
	_remove_grid.add_theme_constant_override("v_separation", 12)
	_remove_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_remove_grid)


func _open_remove_overlay() -> void:
	if GameState.gold < GameState.REWARD_REMOVE_PRICE:
		return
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
		BlueprintStyle.style_button(btn, BlueprintStyle.DANGER)
		btn.pressed.connect(_on_confirm_remove.bind(card))
		col.add_child(btn)
	_remove_overlay.visible = true


func _close_remove_overlay() -> void:
	_remove_overlay.visible = false


func _on_buy_card(idx: int) -> void:
	if _resolved:
		return
	if idx < 0 or idx >= _options.size():
		return
	var card: CardData = _options[idx]
	# Paint cards must have a color set before joining the deck. The .tres
	# itself stays UNSET (the resource is shared) — we duplicate it first,
	# stamp the picked color on the copy, and slot the duplicate into the
	# reward options before committing the buy.
	if card != null and card.is_paint_card() and card.paint_color == CardData.PaintColor.UNSET:
		var picker := PaintColorPicker.open(self, card)
		picker.picked.connect(_on_paint_color_picked.bind(idx))
		return
	if not GameState.buy_reward_card(idx):
		return
	_refresh_buy_button(idx)
	_refresh_buttons()


# Continuation of _on_buy_card after the paint color picker resolves. We
# duplicate the source card so two players running through the same path
# don't share state, then commit the buy with the duplicate substituted.
func _on_paint_color_picked(color: int, idx: int) -> void:
	if _resolved or idx < 0 or idx >= _options.size():
		return
	var orig: CardData = _options[idx]
	var painted: CardData = orig.duplicate(true) as CardData
	painted.paint_color = color
	# Slot the painted copy back into both UI + GameState option lists so the
	# normal buy flow picks it up (including the strikethrough price logic).
	_options[idx] = painted
	GameState.current_reward_options[idx] = painted
	if not GameState.buy_reward_card(idx):
		return
	_refresh_buy_button(idx)
	_refresh_buttons()


func _on_confirm_remove(card: CardData) -> void:
	if _resolved:
		return
	if GameState.gold < GameState.REWARD_REMOVE_PRICE:
		return
	if not GameState.spend_gold(GameState.REWARD_REMOVE_PRICE):
		return
	GameState.remove_card(card)
	_remove_overlay.visible = false
	# Once-per-reward service. Disable the button so the player can't loop
	# through the deck removing card after card from a single fight.
	if _remove_btn != null:
		_remove_btn.disabled = true
		_remove_btn.text = "Removed"


func _on_go_to_shop() -> void:
	if _resolved:
		return
	_resolved = true
	GameState.enter_shop_from_reward()


func _on_continue() -> void:
	if _resolved:
		return
	_resolved = true
	GameState.complete_reward_phase()


func _refresh_buy_button(idx: int) -> void:
	if idx < 0 or idx >= _buy_buttons.size():
		return
	var btn: Button = _buy_buttons[idx]
	if GameState.reward_card_sold(idx):
		btn.text = "Sold"
		btn.disabled = true
		return
	var price: int = GameState.reward_card_price(idx)
	btn.text = "Buy ($%d)" % price
	btn.disabled = GameState.gold < price


func _refresh_buttons() -> void:
	if _gold_label != null:
		_gold_label.text = "Gold: %d" % GameState.gold
	for i in _buy_buttons.size():
		_refresh_buy_button(i)
	if _remove_btn != null and not _remove_btn.disabled:
		# Only re-gate on gold if the player hasn't already used the service.
		_remove_btn.disabled = GameState.gold < GameState.REWARD_REMOVE_PRICE
