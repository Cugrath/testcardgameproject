extends Control

const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")
const CARD_SCENE := preload("res://scenes/card.tscn")

const NODE_RADIUS: float = 26.0
const NODE_HOVER_RADIUS: float = 30.0
const FLOOR_SPACING_Y: float = 88.0
const COLUMN_SPACING_X: float = 120.0
const MAP_TOP_PADDING: float = 60.0
const MAP_BOTTOM_PADDING: float = 60.0

const COLOR_FIGHT := Color(0.85, 0.30, 0.30)
const COLOR_ELITE := Color(1.00, 0.55, 0.20)
const COLOR_REST := Color(0.40, 0.85, 0.45)
const COLOR_SHOP := Color(0.95, 0.85, 0.30)
const COLOR_UPGRADE := Color(0.50, 0.75, 1.00)
const COLOR_PASSIVE := Color(0.85, 0.55, 1.00)
const COLOR_BOSS := Color(0.90, 0.20, 0.55)
const COLOR_LOCKED := Color(0.30, 0.32, 0.40, 0.85)
const COLOR_VISITED := Color(0.45, 0.50, 0.60, 0.85)
const COLOR_LINE := Color(0.45, 0.50, 0.60, 0.6)
const COLOR_LINE_REACHABLE := Color(1.0, 0.95, 0.5, 0.9)

var _map_canvas: Control
var _node_buttons: Dictionary = {}  # Vector2i -> Button
var _passives_label: Label
var _hover_tooltip: Label


func _ready() -> void:
	_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	_build_map()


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
	bg.color = Color(0.06, 0.07, 0.12, 1.0)
	_full_rect(bg)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 24)
	top_bar.anchor_left = 0.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 16.0
	top_bar.offset_top = 12.0
	top_bar.offset_right = -16.0
	top_bar.offset_bottom = 60.0
	add_child(top_bar)

	var hud := HBoxContainer.new()
	hud.set_script(PLAYER_STATS_HUD_SCRIPT)
	top_bar.add_child(hud)

	_passives_label = Label.new()
	_passives_label.add_theme_font_size_override("font_size", 14)
	_passives_label.add_theme_color_override("font_color", Color(0.85, 0.55, 1.0))
	top_bar.add_child(_passives_label)
	_refresh_passives_label()

	var view_deck_btn := Button.new()
	view_deck_btn.text = "View Deck"
	view_deck_btn.custom_minimum_size = Vector2(140, 36)
	view_deck_btn.pressed.connect(_open_deck_viewer)
	top_bar.add_child(view_deck_btn)

	# Dev: toggle free travel — every node becomes clickable regardless of the
	# normal "must be a neighbor" rule.
	var dev_btn := Button.new()
	dev_btn.toggle_mode = true
	dev_btn.button_pressed = GameState.dev_free_travel
	dev_btn.text = "Dev: Free Travel"
	dev_btn.custom_minimum_size = Vector2(160, 36)
	dev_btn.add_theme_color_override("font_color", Color(1.0, 0.55, 0.85))
	dev_btn.toggled.connect(_on_dev_free_travel_toggled)
	top_bar.add_child(dev_btn)

	var act_label := Label.new()
	act_label.text = "Act %d / %d" % [GameState.current_act, GameState.MAX_ACTS]
	act_label.add_theme_font_size_override("font_size", 18)
	act_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95))
	act_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	act_label.add_theme_constant_override("outline_size", 4)
	top_bar.add_child(act_label)

	var legend := Label.new()
	legend.text = "Red=Fight  Orange=Elite  Pink=Boss  Green=Rest  Yellow=Shop  Blue=Upgrade  Purple=Passive"
	legend.add_theme_font_size_override("font_size", 12)
	legend.add_theme_color_override("font_color", Color(0.55, 0.62, 0.74))
	legend.anchor_left = 0.0
	legend.anchor_top = 1.0
	legend.anchor_right = 1.0
	legend.anchor_bottom = 1.0
	legend.offset_left = 16.0
	legend.offset_top = -28.0
	legend.offset_right = -16.0
	legend.offset_bottom = -8.0
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(legend)


func _refresh_passives_label() -> void:
	if _passives_label == null:
		return
	if GameState.passives_owned.is_empty():
		_passives_label.text = "Passives: (none)"
	else:
		var names: Array[String] = []
		for p in GameState.passives_owned:
			names.append(p.display_name)
		_passives_label.text = "Passives: " + ", ".join(names)


func _build_map() -> void:
	if _map_canvas != null:
		_map_canvas.queue_free()
	_map_canvas = Control.new()
	_map_canvas.anchor_left = 0.0
	_map_canvas.anchor_top = 0.0
	_map_canvas.anchor_right = 1.0
	_map_canvas.anchor_bottom = 1.0
	_map_canvas.offset_top = 60.0
	_map_canvas.offset_bottom = -40.0
	_map_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	_map_canvas.draw.connect(_on_map_canvas_draw)
	add_child(_map_canvas)
	_node_buttons.clear()
	if GameState.current_map == null:
		return
	# Defer button placement until canvas has its rect.
	call_deferred("_place_node_buttons")


func _place_node_buttons() -> void:
	if _map_canvas == null:
		return
	var rect: Vector2 = _map_canvas.size
	if rect.x < 50 or rect.y < 50:
		# Layout pass not done yet — try again next frame.
		call_deferred("_place_node_buttons")
		return
	var rmap: RunMap = GameState.current_map
	if rmap == null:
		return
	var floors: int = rmap.floors
	var available_h: float = rect.y - MAP_TOP_PADDING - MAP_BOTTOM_PADDING
	var floor_h: float = available_h / max(floors - 1, 1)
	# Floor 0 sits at the BOTTOM of the canvas, boss at the top.
	for pos in rmap.nodes.keys():
		var center := _node_screen_pos(pos, rect, floor_h)
		var btn := Button.new()
		btn.toggle_mode = false
		btn.flat = true
		btn.custom_minimum_size = Vector2(NODE_RADIUS * 2 + 8, NODE_RADIUS * 2 + 8)
		btn.size = btn.custom_minimum_size
		btn.position = center - btn.size * 0.5
		btn.pressed.connect(_on_node_pressed.bind(pos))
		btn.mouse_entered.connect(_on_node_mouse_entered.bind(pos))
		btn.mouse_exited.connect(_on_node_mouse_exited)
		_style_node_button(btn, pos)
		_map_canvas.add_child(btn)
		_node_buttons[pos] = btn
	_ensure_tooltip()
	_map_canvas.queue_redraw()


func _node_screen_pos(pos: Vector2i, rect: Vector2, floor_h: float) -> Vector2:
	var center_x: float = rect.x * 0.5
	var rmap: RunMap = GameState.current_map
	var cols: int = rmap.columns if rmap != null else RunMap.ACT_BASE_COLUMNS
	var col_offset: float = (pos.x - (cols - 1) * 0.5) * COLUMN_SPACING_X
	var x: float = center_x + col_offset
	var y: float = rect.y - MAP_BOTTOM_PADDING - float(pos.y) * floor_h
	return Vector2(x, y)


func _style_node_button(btn: Button, pos: Vector2i) -> void:
	var rmap: RunMap = GameState.current_map
	var t: int = rmap.type_at(pos)
	var visited: bool = pos == GameState.current_node
	var reachable: bool = _is_reachable(pos)
	# Letter + border carry the legend color (bright); background stays a
	# dark neutral so the letter has high contrast and reads cleanly.
	var type_color: Color = _color_for_type(t)
	var letter_color: Color = type_color
	var border_color: Color = type_color
	var bg_color: Color = Color(0.10, 0.11, 0.16)
	if visited:
		bg_color = Color(0.18, 0.20, 0.26)
		letter_color = type_color.lerp(Color(0.6, 0.6, 0.7), 0.5)
		border_color = Color(1, 1, 1, 0.85)
	elif not reachable:
		bg_color = Color(0.08, 0.09, 0.13)
		# Keep most of the type color so locked nodes still read by hue.
		letter_color = type_color.lerp(Color(0.55, 0.58, 0.65), 0.20)
		border_color = type_color.darkened(0.20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.set_corner_radius_all(int(NODE_RADIUS))
	sb.set_border_width_all(3)
	sb.border_color = border_color
	btn.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate() as StyleBoxFlat
	hov.border_color = type_color.lightened(0.25)
	hov.bg_color = bg_color.lightened(0.10)
	btn.add_theme_stylebox_override("hover", hov)
	var press := sb.duplicate() as StyleBoxFlat
	press.bg_color = bg_color.darkened(0.10)
	btn.add_theme_stylebox_override("pressed", press)
	var dis := sb.duplicate() as StyleBoxFlat
	btn.add_theme_stylebox_override("disabled", dis)
	btn.text = _glyph_for_type(t)
	btn.add_theme_font_size_override("font_size", 24)
	btn.add_theme_color_override("font_color", letter_color)
	btn.add_theme_color_override("font_hover_color", letter_color.lightened(0.15))
	btn.add_theme_color_override("font_pressed_color", letter_color.darkened(0.10))
	btn.add_theme_color_override("font_disabled_color", letter_color)
	btn.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	btn.add_theme_constant_override("outline_size", 6)
	btn.disabled = not reachable


func _color_for_type(t: int) -> Color:
	match t:
		RunMap.NodeType.FIGHT: return COLOR_FIGHT
		RunMap.NodeType.ELITE: return COLOR_ELITE
		RunMap.NodeType.REST: return COLOR_REST
		RunMap.NodeType.SHOP: return COLOR_SHOP
		RunMap.NodeType.UPGRADE: return COLOR_UPGRADE
		RunMap.NodeType.PASSIVE: return COLOR_PASSIVE
		RunMap.NodeType.BOSS: return COLOR_BOSS
	return COLOR_LOCKED


func _glyph_for_type(t: int) -> String:
	match t:
		RunMap.NodeType.FIGHT: return "F"
		RunMap.NodeType.ELITE: return "E"
		RunMap.NodeType.REST: return "R"
		RunMap.NodeType.SHOP: return "$"
		RunMap.NodeType.UPGRADE: return "U"
		RunMap.NodeType.PASSIVE: return "P"
		RunMap.NodeType.BOSS: return "B"
	return "?"


func _is_reachable(pos: Vector2i) -> bool:
	if GameState.dev_free_travel:
		return true
	# Floor 0: anything is reachable when current_node is unset.
	if GameState.current_node.x < 0:
		return pos.y == 0
	var neighbors: Array = GameState.current_map.neighbors(GameState.current_node)
	return neighbors.has(pos)


func _on_node_pressed(pos: Vector2i) -> void:
	GameState.enter_map_node(pos)


func _ensure_tooltip() -> void:
	if _hover_tooltip != null and is_instance_valid(_hover_tooltip):
		return
	_hover_tooltip = Label.new()
	_hover_tooltip.add_theme_font_size_override("font_size", 16)
	_hover_tooltip.add_theme_color_override("font_color", Color(1, 1, 1))
	_hover_tooltip.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_hover_tooltip.add_theme_constant_override("outline_size", 6)
	_hover_tooltip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hover_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_tooltip.visible = false
	_hover_tooltip.z_index = 10
	_map_canvas.add_child(_hover_tooltip)


func _label_for_type(t: int) -> String:
	match t:
		RunMap.NodeType.FIGHT: return "Fight"
		RunMap.NodeType.ELITE: return "Elite Fight"
		RunMap.NodeType.REST: return "Rest Site"
		RunMap.NodeType.SHOP: return "Shop"
		RunMap.NodeType.UPGRADE: return "Card Upgrade"
		RunMap.NodeType.PASSIVE: return "Passive"
		RunMap.NodeType.BOSS: return "Boss"
	return "?"


func _on_node_mouse_entered(pos: Vector2i) -> void:
	if _hover_tooltip == null or not is_instance_valid(_hover_tooltip):
		return
	var rmap: RunMap = GameState.current_map
	if rmap == null:
		return
	_hover_tooltip.text = _label_for_type(rmap.type_at(pos))
	_hover_tooltip.visible = true
	# Position above the hovered button.
	var btn: Button = _node_buttons.get(pos)
	if btn == null:
		return
	# Force a layout pass so size is non-zero before we read it.
	_hover_tooltip.reset_size()
	var tw: float = _hover_tooltip.size.x
	var btn_center: Vector2 = btn.position + btn.size * 0.5
	_hover_tooltip.position = Vector2(btn_center.x - tw * 0.5, btn.position.y - 28.0)


func _on_node_mouse_exited() -> void:
	if _hover_tooltip != null and is_instance_valid(_hover_tooltip):
		_hover_tooltip.visible = false


func _on_dev_free_travel_toggled(pressed: bool) -> void:
	GameState.dev_free_travel = pressed
	# Re-style every node button so previously-locked nodes light up + unlock
	# (or revert when toggled off).
	for pos in _node_buttons.keys():
		var btn: Button = _node_buttons[pos]
		if btn != null and is_instance_valid(btn):
			_style_node_button(btn, pos)
	if _map_canvas != null:
		_map_canvas.queue_redraw()


func _open_deck_viewer() -> void:
	var overlay := Control.new()
	_full_rect(overlay)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var backdrop := ColorRect.new()
	_full_rect(backdrop)
	backdrop.color = Color(0, 0, 0, 0.78)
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
	var deck_size: int = GameState.full_deck().size()
	title.text = "Deck (%d cards)" % deck_size
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(120, 36)
	close_btn.pressed.connect(overlay.queue_free)
	header.add_child(close_btn)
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
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		grid.add_child(col)
		var view := CARD_SCENE.instantiate()
		col.add_child(view)
		view.set_card(card, -1)


func _on_map_canvas_draw() -> void:
	if _map_canvas == null or GameState.current_map == null:
		return
	var rect: Vector2 = _map_canvas.size
	if rect.x < 50 or rect.y < 50:
		return
	var rmap: RunMap = GameState.current_map
	var floor_h: float = (rect.y - MAP_TOP_PADDING - MAP_BOTTOM_PADDING) / max(rmap.floors - 1, 1)
	for from in rmap.edges.keys():
		var from_pos: Vector2 = _node_screen_pos(from, rect, floor_h)
		for to in (rmap.edges[from] as Array):
			var to_pos: Vector2 = _node_screen_pos(to, rect, floor_h)
			var color: Color = COLOR_LINE
			if from == GameState.current_node:
				color = COLOR_LINE_REACHABLE
			_map_canvas.draw_line(from_pos, to_pos, color, 3.0, true)
