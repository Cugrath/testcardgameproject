extends Control

const CARD_SCENE := preload("res://scenes/card.tscn")
const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

# Visual dim applied to deck cards that can't be upgraded (already_upgraded
# or no upgrade paths). Cards stay visible so the player can audit their
# deck, but they're not clickable.
const DIM_MODULATE := Color(1, 1, 1, 0.45)

var _resolved: bool = false
var _grid: GridContainer
# Active overlays — tracked so the Esc key + backdrop click can close the
# topmost one without us needing a separate per-modal closer.
var _tree_overlay: Control = null
var _preview_overlay: Control = null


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


func _input(event: InputEvent) -> void:
	# Esc closes the topmost open overlay only — preview wins over tree if
	# both are showing, so the player can back up one layer at a time.
	if not event.is_action_pressed("ui_cancel"):
		return
	if _preview_overlay != null and is_instance_valid(_preview_overlay):
		_preview_overlay.queue_free()
		_preview_overlay = null
		get_viewport().set_input_as_handled()
	elif _tree_overlay != null and is_instance_valid(_tree_overlay):
		_tree_overlay.queue_free()
		_tree_overlay = null
		get_viewport().set_input_as_handled()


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
	title.text = "Click a card to UPGRADE"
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
		var view := CARD_SCENE.instantiate()
		_grid.add_child(view)
		view.set_card(card, -1)
		# Dim + ignore unupgradable cards (already upgraded OR no upgrade paths).
		# Other cards become click-to-open-tree triggers via gui_input.
		if card.is_upgraded or not card.has_upgrades():
			view.modulate = DIM_MODULATE
			view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			view.gui_input.connect(_on_card_clicked.bind(card))


# Click handler bound to each upgradable deck card. Filters for left-mouse
# press; opens the tree overlay for the picked card.
func _on_card_clicked(event: InputEvent, card: CardData) -> void:
	if _resolved:
		return
	if _tree_overlay != null and is_instance_valid(_tree_overlay):
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_open_upgrade_tree(card)


# Tree overlay: the picked base card on top, an arrow row, then every
# available upgrade card in a row below. Backdrop click closes; clicking an
# upgrade opens the side-by-side confirm preview on top of the tree.
func _open_upgrade_tree(base: CardData) -> void:
	var overlay := Control.new()
	_full_rect(overlay)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_tree_overlay = overlay

	var backdrop := ColorRect.new()
	_full_rect(backdrop)
	backdrop.color = Color(0.02, 0.08, 0.20, 0.85)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_tree_backdrop_input)
	overlay.add_child(backdrop)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(1180, 720)
	BlueprintStyle.style_panel(panel, BlueprintStyle.PANEL, BlueprintStyle.NODE_UPGRADE)
	overlay.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Pick an upgrade for %s" % base.display_name
	title.add_theme_font_size_override("font_size", 24)
	BlueprintStyle.style_label(title, BlueprintStyle.NODE_UPGRADE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	# Base card — single CardView centered.
	var base_row := HBoxContainer.new()
	base_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(base_row)
	var base_view := CARD_SCENE.instantiate()
	base_row.add_child(base_view)
	base_view.set_card(base, -1)

	# Down arrow connecting base → upgrades. Visual cue this is a tree.
	var arrow := Label.new()
	arrow.text = "↓"
	arrow.add_theme_font_size_override("font_size", 36)
	BlueprintStyle.style_label(arrow, BlueprintStyle.NODE_UPGRADE)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(arrow)

	# Upgrade row — one CardView per available school upgrade. Each card is
	# its own click target via gui_input.
	var up_row := HBoxContainer.new()
	up_row.add_theme_constant_override("separation", 18)
	up_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(up_row)
	var schools: Array = base.upgraded_paths.keys()
	schools.sort()
	for s in schools:
		var path: String = base.upgraded_paths[s]
		if not (path is String) or path.is_empty():
			continue
		var up_res := load(path)
		if not (up_res is CardData):
			continue
		var up_view := CARD_SCENE.instantiate()
		up_row.add_child(up_view)
		up_view.set_card(up_res, -1)
		up_view.gui_input.connect(_on_upgrade_card_clicked.bind(base, s))

	# Cancel — extra exit option alongside Esc + backdrop click.
	var cancel_row := HBoxContainer.new()
	cancel_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(cancel_row)
	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(180, 40)
	BlueprintStyle.style_button(cancel_btn)
	cancel_btn.pressed.connect(_close_tree_overlay)
	cancel_row.add_child(cancel_btn)


func _on_tree_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_close_tree_overlay()


func _close_tree_overlay() -> void:
	if _tree_overlay != null and is_instance_valid(_tree_overlay):
		_tree_overlay.queue_free()
	_tree_overlay = null


# Click handler bound to each upgrade card in the tree. Opens the existing
# side-by-side confirm preview on top of the tree (per design — keep the
# confirm step). Tree stays alive under the preview; cancelling the preview
# returns the player to the tree.
func _on_upgrade_card_clicked(event: InputEvent, base: CardData, target_school: int) -> void:
	if _resolved:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var path: String = base.upgrade_path_for(target_school)
	if path.is_empty():
		return
	var upgraded_res := load(path)
	if not (upgraded_res is CardData):
		return
	_open_preview(base, upgraded_res as CardData, target_school)


func _open_preview(base: CardData, upgraded: CardData, target_school: int) -> void:
	var overlay := Control.new()
	_full_rect(overlay)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_preview_overlay = overlay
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
	title.text = "Confirm Upgrade — %s %s?" % [
		BlueprintStyle.glyph_for_school(target_school),
		CardData.school_name(target_school),
	]
	title.add_theme_font_size_override("font_size", 28)
	BlueprintStyle.style_label(title, BlueprintStyle.color_for_school(target_school))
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
	BlueprintStyle.style_label(arrow, BlueprintStyle.color_for_school(target_school))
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
	cancel_btn.pressed.connect(_close_preview_overlay)
	btn_row.add_child(cancel_btn)
	var confirm_btn := Button.new()
	confirm_btn.text = "Confirm Upgrade"
	confirm_btn.custom_minimum_size = Vector2(220, 44)
	BlueprintStyle.style_button(confirm_btn, BlueprintStyle.color_for_school(target_school))
	confirm_btn.pressed.connect(_confirm_upgrade.bind(base, target_school))
	btn_row.add_child(confirm_btn)


func _close_preview_overlay() -> void:
	if _preview_overlay != null and is_instance_valid(_preview_overlay):
		_preview_overlay.queue_free()
	_preview_overlay = null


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


func _confirm_upgrade(base: CardData, target_school: int) -> void:
	if _resolved:
		_close_preview_overlay()
		return
	# Paint upgrades take a detour through the color picker. Re-load the
	# target resource here (cheap — cached) so we know whether to fork.
	var path: String = base.upgrade_path_for(target_school)
	var upgraded_res := load(path)
	if upgraded_res is CardData:
		var up := upgraded_res as CardData
		if up.is_paint_card() and up.paint_color == CardData.PaintColor.UNSET:
			# Tear down the preview so the picker isn't stacked on top of two
			# modals — keeps focus + escape semantics clean.
			_close_preview_overlay()
			var picker := PaintColorPicker.open(self, up)
			picker.picked.connect(_on_paint_upgrade_color_picked.bind(base, up))
			return
	if not GameState.upgrade_card(base, target_school):
		_close_preview_overlay()
		return
	_resolved = true
	_close_preview_overlay()
	GameState.complete_side_phase()


# Continuation of the paint-card upgrade path — duplicates the upgrade
# resource so the chosen color stamps on a per-instance copy (vs. mutating
# the shared .tres), then commits the swap and exits the side phase.
func _on_paint_upgrade_color_picked(color: int, base: CardData, upgraded: CardData) -> void:
	if _resolved:
		return
	var painted: CardData = upgraded.duplicate(true) as CardData
	painted.paint_color = color
	if not GameState.upgrade_card_with(base, painted):
		return
	_resolved = true
	GameState.complete_side_phase()


func _on_skip() -> void:
	if _resolved:
		return
	_resolved = true
	GameState.complete_side_phase()
