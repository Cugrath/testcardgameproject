extends Control

const CARD_SCENE := preload("res://scenes/card.tscn")
const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

@onready var energy_label: Label = $Layout/TopBar/EnergyLabel
@onready var deck_label: Label = $Layout/TopBar/DeckLabel
@onready var discard_label: Label = $Layout/TopBar/DiscardLabel
@onready var queue_label: Label = $Layout/TopBar/QueueLabel
@onready var preview_aspect: AspectRatioContainer = $Layout/PlayZone/Inner/PreviewAspect
@onready var grid: GridContainer = $Layout/PlayZone/Inner/PreviewAspect/PreviewPanel/GridMargin/Grid
@onready var hand_container: HBoxContainer = $Layout/HandPanel/HandContainer
@onready var bottom_bar: HBoxContainer = $Layout/BottomBar
@onready var start_fight_button: Button = $Layout/BottomBar/StartFightButton
@onready var room_label: Label = $Layout/PlayZone/Inner/Label

var _grid_cells: Array[GridCell] = []
var _grid_by_pos: Dictionary = {}
var _deck_viewer: Control
var _deck_grid: GridContainer
var _deck_title: Label
var _view_deck_button: Button
var _drag_card_data: CardData = null
var _drag_direction: int = 0
var _hovered_cell: Vector2i = Vector2i(-1, -1)
var _drag_aoe_radius: float = 0.0
var _drag_aoe_color: Color = Color(0, 0, 0, 0)
const _PREVIEW_CELL_SIZE: float = 2.0  # matches fight_phase.CELL_SIZE
var _dev_button: Button
var _dev_panel: Control
var _dev_grid: GridContainer
var _undo_button: Button
var _wave_tabs: HBoxContainer
var _wave_tab_buttons: Array[Button] = []
# Modal weapon-slot picker — shown when the player drops a weapon card onto
# the grid. Two buttons (rifle slot vs shotgun slot), backdrop swallows clicks.
var _weapon_picker: Control
var _weapon_picker_card_index: int = -1


func _ready() -> void:
	GameState.hand_changed.connect(_refresh_hand)
	# Card phase now spends gold instead of energy.
	GameState.gold_changed.connect(_refresh_status)
	GameState.queue_changed.connect(_refresh_queue_view)
	GameState.room_changed.connect(_on_room_changed)
	GameState.selected_wave_changed.connect(_on_wave_changed)
	# hand_changed fires after every play AND every undo, so it's the cheapest
	# trigger for refreshing the Undo button's enabled state.
	GameState.hand_changed.connect(_refresh_undo_button)
	start_fight_button.pressed.connect(_on_start_fight_pressed)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_apply_blueprint_chrome()
	_build_player_stats_hud()
	_build_view_deck_button()
	_build_deck_viewer()
	_build_dev_button()
	_build_dev_panel()
	_build_undo_button()
	_build_wave_tabs()
	_apply_room(GameState.current_room)
	_refresh_wave_tabs()
	_refresh_hand()
	_refresh_status()
	_refresh_queue_view()
	_refresh_undo_button()


func _apply_blueprint_chrome() -> void:
	# Swap the scene's flat background for a grid-shaded blueprint, restyle
	# the top-bar labels, hand panel, play zone, and start-fight button so the
	# whole card-phase canvas reads as one blueprint.
	var existing_bg := get_node_or_null("Background")
	if existing_bg is ColorRect:
		var shader := load(BlueprintStyle.GRID_SHADER_PATH) as Shader
		if shader != null:
			var mat := ShaderMaterial.new()
			mat.shader = shader
			(existing_bg as ColorRect).material = mat
	BlueprintStyle.style_label(energy_label, BlueprintStyle.ACCENT_GOLD, true)
	BlueprintStyle.style_label(deck_label, BlueprintStyle.TEXT, true)
	BlueprintStyle.style_label(discard_label, BlueprintStyle.TEXT_MUTED, true)
	BlueprintStyle.style_label(queue_label, BlueprintStyle.ACCENT, true)
	if room_label != null:
		BlueprintStyle.style_label(room_label, BlueprintStyle.TEXT_MUTED)
	var play_zone := get_node_or_null("Layout/PlayZone")
	if play_zone is PanelContainer:
		BlueprintStyle.style_panel(play_zone, BlueprintStyle.PANEL_LOW, BlueprintStyle.BORDER_DIM)
	var preview_panel := get_node_or_null("Layout/PlayZone/Inner/PreviewAspect/PreviewPanel")
	if preview_panel is PanelContainer:
		BlueprintStyle.style_panel(preview_panel, BlueprintStyle.BG_DEEP, BlueprintStyle.BORDER_DIM)
	var hand_panel := get_node_or_null("Layout/HandPanel")
	if hand_panel is PanelContainer:
		BlueprintStyle.style_panel(hand_panel, BlueprintStyle.PANEL_LOW, BlueprintStyle.BORDER_DIM)
	if start_fight_button != null:
		BlueprintStyle.style_button(start_fight_button, BlueprintStyle.ACCENT)


func _build_player_stats_hud() -> void:
	var hud := HBoxContainer.new()
	hud.set_script(PLAYER_STATS_HUD_SCRIPT)
	hud.name = "PlayerStatsHUD"
	hud.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var layout: VBoxContainer = $Layout
	layout.add_child(hud)
	layout.move_child(hud, 0)


func _rebuild_grid_for(room: RoomShape) -> void:
	for child in grid.get_children():
		child.queue_free()
	_grid_cells.clear()
	_grid_by_pos.clear()
	var w: int = room.width() if room != null else 15
	var h: int = room.height() if room != null else 15
	if w <= 0:
		w = 1
	if h <= 0:
		h = 1
	grid.columns = w
	if preview_aspect != null:
		preview_aspect.ratio = float(w) / float(h)
	for y in h:
		for x in w:
			var cell := GridCell.new()
			cell.cell_pos = Vector2i(x, y)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
			cell.custom_minimum_size = Vector2(12, 12)
			var label := Label.new()
			label.name = "Marker"
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.anchor_right = 1.0
			label.anchor_bottom = 1.0
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_font_size_override("font_size", _marker_font_size_for(maxi(w, h)))
			cell.add_child(label)
			cell.cell_drop_requested.connect(_on_cell_drop)
			cell.cell_hover_changed.connect(_on_cell_hover_changed)
			grid.add_child(cell)
			_grid_cells.append(cell)
			_grid_by_pos[cell.cell_pos] = cell


func _marker_font_size_for(max_dim: int) -> int:
	if max_dim <= 16:
		return 18
	if max_dim <= 22:
		return 14
	if max_dim <= 32:
		return 10
	return 8


func _apply_room(room: RoomShape) -> void:
	_rebuild_grid_for(room)
	var has_room := room != null
	var enemy_set: Dictionary = {}
	for c in GameState.current_enemy_spawns:
		enemy_set[c] = true
	var bat_set: Dictionary = {}
	for c in GameState.current_bat_spawns:
		bat_set[c] = true
	var crawler_set: Dictionary = {}
	for c in GameState.current_crawler_spawns:
		crawler_set[c] = true
	var player_cell: Vector2i = room.player_spawn_cell if has_room else Vector2i(-1, -1)
	for cell in _grid_cells:
		var v := has_room and not room.is_valid(cell.cell_pos)
		cell.set_void(v)
		cell.set_player_spawn(not v and has_room and cell.cell_pos == player_cell)
		cell.set_bat_spawn(not v and bat_set.has(cell.cell_pos))
		cell.set_crawler_spawn(not v and crawler_set.has(cell.cell_pos))
		cell.set_enemy_spawn(not v and enemy_set.has(cell.cell_pos))
		if not v and has_room:
			var ch: int = room.cell_height(cell.cell_pos)
			cell.set_height(ch)
			var room_kind: int = room.cell_kind(cell.cell_pos)
			var tkind: int = GridCell.TerrainKind.FLAT
			if room_kind == RoomShape.CellKind.SLOPE:
				tkind = GridCell.TerrainKind.SLOPE
			elif room_kind == RoomShape.CellKind.STAIR:
				tkind = GridCell.TerrainKind.STAIR
			elif ch < 0:
				tkind = GridCell.TerrainKind.PIT
			cell.set_terrain(tkind, room.cell_slope_dir(cell.cell_pos))
		else:
			cell.set_height(0)
			cell.set_terrain(GridCell.TerrainKind.FLAT)
	if room_label != null:
		room_label.text = "Room: %s — drop cards on cells" % (room.display_name if has_room else "?")


func _on_room_changed(room: RoomShape) -> void:
	_apply_room(room)
	_refresh_wave_tabs()
	_refresh_queue_view()


func _refresh_hand() -> void:
	for child in hand_container.get_children():
		child.queue_free()
	for i in GameState.hand.size():
		var view := CARD_SCENE.instantiate()
		hand_container.add_child(view)
		view.set_card(GameState.hand[i], i)
		view.playable = GameState.hand[i].cost <= GameState.gold
	_refresh_status()


func _refresh_status() -> void:
	# Energy → money: cards now cost dollars paid from gold.
	energy_label.text = "Money: $%d" % GameState.gold
	# Draw + discard counts let the player track what's left in the cycle —
	# draw_pile auto-reshuffles from discard when empty (see GameState.draw_cards).
	deck_label.text = "Deck: %d" % GameState.draw_pile.size()
	discard_label.visible = true
	discard_label.text = "Discard: %d" % GameState.discard_pile.size()
	# Show total plays across all waves so the player sees their full plan.
	queue_label.text = "Queued: %d" % GameState.queued_modifiers.size()
	if GameState.current_waves.size() > 1:
		queue_label.text += "  (Wave %d)" % (GameState.selected_wave_index + 1)
	for view in hand_container.get_children():
		if view is CardView and view.card_data != null:
			view.playable = view.card_data.cost <= GameState.gold


func _refresh_queue_view() -> void:
	# Show only modifiers in the currently-selected wave + earlier waves (which
	# persist into this wave). Later-wave plays don't appear here yet.
	var stacks: Dictionary = {}
	var visible_mods: Array[Dictionary] = GameState.modifiers_through_wave(GameState.selected_wave_index)
	for mod in visible_mods:
		var glyph: String = _glyph_for(mod.get("type", -1))
		for c in mod.get("cells", []):
			if not stacks.has(c):
				stacks[c] = []
			stacks[c].append(glyph)
	for cell in _grid_cells:
		var stack: Array = stacks.get(cell.cell_pos, [])
		cell.set_occupied(not stack.is_empty())
		var marker: String = ""
		if not stack.is_empty():
			if stack.size() <= 3:
				marker = "".join(stack)
			else:
				# Beyond 3 stacks: show the first two glyphs + "+".
				marker = str(stack[0]) + str(stack[1]) + "+"
		else:
			if cell.is_player_spawn:
				marker = "P"
			elif cell.is_crawler_spawn:
				marker = "C"
			elif cell.is_bat_spawn:
				marker = "v"
			elif cell.is_enemy_spawn:
				marker = "E"
		cell.set_marker(marker)
	_refresh_status()


func _glyph_for(effect_type: int) -> String:
	match effect_type:
		CardData.EffectType.JUMP_PAD: return "^"
		CardData.EffectType.PLATFORM: return "#"
		CardData.EffectType.HEALTH_PACK: return "+"
		CardData.EffectType.COVER: return "B"
		CardData.EffectType.AMMO_CRATE: return "A"
		CardData.EffectType.EXPLOSIVE_BARREL: return "X"
		CardData.EffectType.TIME_SLOW_BUBBLE: return "T"
		CardData.EffectType.GRAPPLING_HOOK: return "G"
		CardData.EffectType.DECOY_PLAYER: return "D"
		CardData.EffectType.ENEMY_CONVERTER: return "C"
	return "?"


func _on_cell_drop(cell_pos: Vector2i, hand_index: int) -> void:
	if hand_index < 0 or hand_index >= GameState.hand.size():
		return
	var card: CardData = GameState.hand[hand_index]
	# Weapon cards open the slot-picker modal instead of queuing a normal
	# arena modifier. Cell position is irrelevant for weapons — the player
	# just needs SOMEWHERE to drop the card so we know they meant to play it.
	if card != null and card.is_weapon_card():
		_open_weapon_picker(hand_index)
		return
	GameState.play_card_at(hand_index, cell_pos, _drag_direction)


# Modal slot picker — Rifle Slot / Shotgun Slot / Cancel. Shows the current
# weapon name in each slot so the player knows what they're replacing.
func _open_weapon_picker(card_index: int) -> void:
	_weapon_picker_card_index = card_index
	if _weapon_picker == null:
		_build_weapon_picker()
	_refresh_weapon_picker()
	_weapon_picker.visible = true


func _build_weapon_picker() -> void:
	_weapon_picker = Control.new()
	_weapon_picker.name = "WeaponPicker"
	_weapon_picker.anchor_right = 1.0
	_weapon_picker.anchor_bottom = 1.0
	_weapon_picker.mouse_filter = Control.MOUSE_FILTER_STOP
	_weapon_picker.visible = false
	add_child(_weapon_picker)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.08, 0.20, 0.85)
	backdrop.anchor_right = 1.0
	backdrop.anchor_bottom = 1.0
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_weapon_picker.add_child(backdrop)
	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_picker.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 280)
	BlueprintStyle.style_panel(panel)
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)
	var title := Label.new()
	title.text = "Replace Which Weapon?"
	title.add_theme_font_size_override("font_size", 24)
	BlueprintStyle.style_label(title, BlueprintStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(hbox)
	var rifle_btn := Button.new()
	rifle_btn.name = "RifleBtn"
	rifle_btn.custom_minimum_size = Vector2(220, 80)
	BlueprintStyle.style_button(rifle_btn, BlueprintStyle.ACCENT)
	rifle_btn.pressed.connect(_on_weapon_picker_picked.bind(GameState.WEAPON_SLOT_RIFLE))
	hbox.add_child(rifle_btn)
	var shotgun_btn := Button.new()
	shotgun_btn.name = "ShotgunBtn"
	shotgun_btn.custom_minimum_size = Vector2(220, 80)
	BlueprintStyle.style_button(shotgun_btn, BlueprintStyle.ACCENT)
	shotgun_btn.pressed.connect(_on_weapon_picker_picked.bind(GameState.WEAPON_SLOT_SHOTGUN))
	hbox.add_child(shotgun_btn)
	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(180, 40)
	BlueprintStyle.style_button(cancel_btn)
	cancel_btn.pressed.connect(_close_weapon_picker)
	var cancel_row := HBoxContainer.new()
	cancel_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cancel_row.add_child(cancel_btn)
	vbox.add_child(cancel_row)


func _refresh_weapon_picker() -> void:
	if _weapon_picker == null:
		return
	var rifle_btn: Button = _weapon_picker.get_node_or_null("CenterContainer/PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/RifleBtn") as Button
	var shotgun_btn: Button = _weapon_picker.get_node_or_null("CenterContainer/PanelContainer/MarginContainer/VBoxContainer/HBoxContainer/ShotgunBtn") as Button
	if rifle_btn == null or shotgun_btn == null:
		return
	rifle_btn.text = "Slot 1 (LMB)\n%s" % _weapon_label_for_slot(GameState.WEAPON_SLOT_RIFLE)
	shotgun_btn.text = "Slot 2 (RMB)\n%s" % _weapon_label_for_slot(GameState.WEAPON_SLOT_SHOTGUN)


# Display name of whatever weapon currently fills `slot`. Default = Rifle/Shotgun.
func _weapon_label_for_slot(slot: int) -> String:
	var override: int = GameState.rifle_slot_override if slot == GameState.WEAPON_SLOT_RIFLE else GameState.shotgun_slot_override
	if override == 0:
		return "Rifle" if slot == GameState.WEAPON_SLOT_RIFLE else "Shotgun"
	match override:
		CardData.EffectType.NAIL_GUN: return "Nail Gun"
		CardData.EffectType.SPRAY_PAINT: return "Spray Paint"
		CardData.EffectType.WATERING_CAN: return "Watering Can"
		CardData.EffectType.BLOW_TORCH: return "Blow Torch"
	return "?"


func _on_weapon_picker_picked(slot: int) -> void:
	if _weapon_picker_card_index >= 0:
		GameState.play_weapon_card(_weapon_picker_card_index, slot)
	_close_weapon_picker()


func _close_weapon_picker() -> void:
	_weapon_picker_card_index = -1
	if _weapon_picker != null:
		_weapon_picker.visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		_start_drag_preview()
	elif what == NOTIFICATION_DRAG_END:
		_end_drag_preview()


func _start_drag_preview() -> void:
	var data: Variant = get_viewport().gui_get_drag_data()
	_drag_card_data = null
	if data is Dictionary and data.has("hand_index"):
		var idx: int = int(data["hand_index"])
		if idx >= 0 and idx < GameState.hand.size():
			_drag_card_data = GameState.hand[idx]
	_drag_direction = 0
	_hovered_cell = Vector2i(-1, -1)
	if _drag_card_data != null:
		_drag_aoe_radius = _drag_card_data.aoe_radius()
		_drag_aoe_color = _drag_card_data.aoe_color()
	else:
		_drag_aoe_radius = 0.0
		_drag_aoe_color = Color(0, 0, 0, 0)
	for cell in _grid_cells:
		cell.set_drag_active(true)
		cell.set_shape_preview(false, true)
		cell.set_aoe_overlay(false)


func _end_drag_preview() -> void:
	_drag_card_data = null
	_drag_direction = 0
	_hovered_cell = Vector2i(-1, -1)
	_drag_aoe_radius = 0.0
	_drag_aoe_color = Color(0, 0, 0, 0)
	for cell in _grid_cells:
		cell.set_drag_active(false)
		cell.set_shape_preview(false, true)
		cell.set_aoe_overlay(false)


func _refresh_aoe_preview() -> void:
	if _drag_aoe_radius <= 0.0 or _hovered_cell.x < 0:
		for cell in _grid_cells:
			cell.set_aoe_overlay(false)
		return
	# Convert world-meter radius to grid-cell distance (cell side = 2m).
	var radius_cells: float = _drag_aoe_radius / _PREVIEW_CELL_SIZE
	var radius_sq: float = radius_cells * radius_cells
	for cell in _grid_cells:
		var dx: float = float(cell.cell_pos.x - _hovered_cell.x)
		var dy: float = float(cell.cell_pos.y - _hovered_cell.y)
		if dx * dx + dy * dy <= radius_sq:
			cell.set_aoe_overlay(true, _drag_aoe_color)
		else:
			cell.set_aoe_overlay(false)


func _input(event: InputEvent) -> void:
	if _drag_card_data == null:
		return
	if not _is_line_card(_drag_card_data):
		return
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_drag_direction = (_drag_direction + 1) % 8
			_refresh_shape_preview()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_drag_direction = (_drag_direction + 7) % 8
			_refresh_shape_preview()
			get_viewport().set_input_as_handled()


func _on_cell_hover_changed(pos: Vector2i, is_hovering: bool) -> void:
	if is_hovering:
		_hovered_cell = pos
	elif _hovered_cell == pos:
		_hovered_cell = Vector2i(-1, -1)
	_refresh_shape_preview()
	_refresh_aoe_preview()


func _refresh_shape_preview() -> void:
	if _drag_card_data == null or not _is_line_card(_drag_card_data) or _hovered_cell.x < 0:
		for c in _grid_cells:
			c.set_shape_preview(false, true)
		return
	var dir_vec: Vector2i = GameState.direction_vector(_drag_direction)
	var shape_cells: Array[Vector2i] = []
	for i in _drag_card_data.cell_count:
		shape_cells.append(_hovered_cell + dir_vec * i)
	var all_valid: bool = true
	for c in shape_cells:
		if not GameState._is_cell_playable(c):
			all_valid = false
			break
	var shape_set: Dictionary = {}
	for c in shape_cells:
		shape_set[c] = true
	for cell in _grid_cells:
		if shape_set.has(cell.cell_pos):
			cell.set_shape_preview(true, all_valid)
		else:
			cell.set_shape_preview(false, true)


func _is_line_card(data: CardData) -> bool:
	return data != null and data.shape_mode == CardData.ShapeMode.LINE and data.cell_count > 1


func _build_dev_button() -> void:
	_dev_button = Button.new()
	_dev_button.text = "Dev"
	_dev_button.custom_minimum_size = Vector2(100, 48)
	BlueprintStyle.style_button(_dev_button, BlueprintStyle.NODE_PASSIVE)
	bottom_bar.add_child(_dev_button)
	bottom_bar.move_child(_dev_button, 0)
	_dev_button.pressed.connect(_open_dev_panel)


func _build_dev_panel() -> void:
	_dev_panel = Control.new()
	_dev_panel.name = "DevPanel"
	_dev_panel.anchor_right = 1.0
	_dev_panel.anchor_bottom = 1.0
	_dev_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_dev_panel.visible = false
	add_child(_dev_panel)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.08, 0.20, 0.85)
	backdrop.anchor_right = 1.0
	backdrop.anchor_bottom = 1.0
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_dev_backdrop_input)
	_dev_panel.add_child(backdrop)

	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dev_panel.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1100, 720)
	BlueprintStyle.style_panel(panel)
	center.add_child(panel)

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
	title.text = "Dev — Add Any Card"
	title.add_theme_font_size_override("font_size", 24)
	BlueprintStyle.style_label(title, BlueprintStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(120, 36)
	BlueprintStyle.style_button(close_btn)
	close_btn.pressed.connect(_close_dev_panel)
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_dev_grid = GridContainer.new()
	_dev_grid.columns = 4
	_dev_grid.add_theme_constant_override("h_separation", 12)
	_dev_grid.add_theme_constant_override("v_separation", 12)
	_dev_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_dev_grid)


func _open_dev_panel() -> void:
	_populate_dev_panel()
	_dev_panel.visible = true


func _close_dev_panel() -> void:
	_dev_panel.visible = false


func _on_dev_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_close_dev_panel()


func _populate_dev_panel() -> void:
	for child in _dev_grid.get_children():
		child.queue_free()
	var cards: Array[CardData] = []
	# Include base + every school upgrade variant so testers can grab anything.
	var seen: Dictionary = {}
	for p in GameState.REWARD_CARD_PATHS:
		var res := load(p)
		if res is CardData and not seen.has(p):
			cards.append(res)
			seen[p] = true
			var base: CardData = res as CardData
			for up_path in base.upgraded_paths.values():
				if up_path is String and not up_path.is_empty() and not seen.has(up_path):
					var up_res := load(up_path)
					if up_res is CardData:
						cards.append(up_res)
						seen[up_path] = true
	cards.sort_custom(func(a: CardData, b: CardData) -> bool: return a.display_name < b.display_name)
	for card in cards:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		_dev_grid.add_child(col)
		var view := CARD_SCENE.instantiate()
		col.add_child(view)
		view.set_card(card, -1)
		var deck_btn := Button.new()
		deck_btn.text = "+ Deck"
		deck_btn.custom_minimum_size = Vector2(140, 28)
		BlueprintStyle.style_button(deck_btn)
		deck_btn.pressed.connect(_dev_add_to_deck.bind(card))
		col.add_child(deck_btn)
		var hand_btn := Button.new()
		hand_btn.text = "+ Hand"
		hand_btn.custom_minimum_size = Vector2(140, 28)
		BlueprintStyle.style_button(hand_btn)
		hand_btn.pressed.connect(_dev_add_to_hand.bind(card))
		col.add_child(hand_btn)


func _dev_add_to_deck(card: CardData) -> void:
	_dev_grant_card(card, "deck")


func _dev_add_to_hand(card: CardData) -> void:
	_dev_grant_card(card, "hand")


# Shared add path for the dev panel's "+ Deck" / "+ Hand" buttons. Matches
# the reward + shop + upgrade flows: paint cards with UNSET color get the
# picker first, then the duplicated + stamped copy lands in the chosen pile.
# `dest` is "deck" or "hand".
func _dev_grant_card(card: CardData, dest: String) -> void:
	if card == null:
		return
	if card.is_paint_card() and card.paint_color == CardData.PaintColor.UNSET:
		var picker := PaintColorPicker.open(self, card)
		picker.picked.connect(_on_dev_paint_picked.bind(card, dest))
		return
	_dev_commit_grant(card, dest)


func _on_dev_paint_picked(color: int, card: CardData, dest: String) -> void:
	var painted: CardData = card.duplicate(true) as CardData
	painted.paint_color = color
	_dev_commit_grant(painted, dest)


func _dev_commit_grant(card: CardData, dest: String) -> void:
	if dest == "hand":
		GameState.add_card_to_hand(card)
	else:
		GameState.add_card(card)


func _on_start_fight_pressed() -> void:
	GameState.start_fight_phase()


func _build_undo_button() -> void:
	_undo_button = Button.new()
	_undo_button.text = "Undo"
	_undo_button.custom_minimum_size = Vector2(120, 48)
	BlueprintStyle.style_button(_undo_button, BlueprintStyle.DANGER)
	_undo_button.pressed.connect(_on_undo_pressed)
	bottom_bar.add_child(_undo_button)
	# Sit immediately to the left of "Start Fight ->" rather than after it.
	bottom_bar.move_child(_undo_button, start_fight_button.get_index())


func _on_undo_pressed() -> void:
	GameState.undo_last_card()


func _refresh_undo_button() -> void:
	if _undo_button == null:
		return
	_undo_button.disabled = GameState.play_history.is_empty()


func _build_wave_tabs() -> void:
	_wave_tabs = HBoxContainer.new()
	_wave_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_wave_tabs.add_theme_constant_override("separation", 6)
	# Insert above the play zone so the tabs sit between the HUD and the grid.
	var layout: VBoxContainer = $Layout
	layout.add_child(_wave_tabs)
	# After PlayerStatsHUD (added at index 0); place at index 1 so it's the
	# first thing under the HUD strip.
	layout.move_child(_wave_tabs, 1)


func _refresh_wave_tabs() -> void:
	if _wave_tabs == null:
		return
	for child in _wave_tabs.get_children():
		child.queue_free()
	_wave_tab_buttons.clear()
	var n: int = GameState.current_waves.size()
	# Hide the bar entirely for single-wave fights (boss fights, edge cases) —
	# nothing to choose between.
	if n <= 1:
		_wave_tabs.visible = false
		return
	_wave_tabs.visible = true
	for i in n:
		var btn := Button.new()
		btn.text = "Wave %d" % (i + 1)
		btn.toggle_mode = true
		btn.button_pressed = (i == GameState.selected_wave_index)
		btn.custom_minimum_size = Vector2(110, 36)
		BlueprintStyle.style_toggle_button(btn)
		btn.pressed.connect(_on_wave_tab_pressed.bind(i))
		_wave_tabs.add_child(btn)
		_wave_tab_buttons.append(btn)


func _on_wave_tab_pressed(idx: int) -> void:
	# Force the clicked tab pressed; clear others. Without this, two toggle
	# buttons can both look pressed if rapid-clicked.
	for i in _wave_tab_buttons.size():
		_wave_tab_buttons[i].button_pressed = (i == idx)
	GameState.select_wave(idx)


func _on_wave_changed(_idx: int) -> void:
	# Selected wave changed — rebuild grid (spawn cells differ per wave) and
	# refresh the modifier preview overlay.
	_apply_room(GameState.current_room)
	_refresh_queue_view()
	_refresh_status()


func _build_view_deck_button() -> void:
	_view_deck_button = Button.new()
	_view_deck_button.text = "View Deck"
	_view_deck_button.custom_minimum_size = Vector2(160, 48)
	BlueprintStyle.style_button(_view_deck_button)
	bottom_bar.add_child(_view_deck_button)
	bottom_bar.move_child(_view_deck_button, 0)
	_view_deck_button.pressed.connect(_open_deck_viewer)


func _build_deck_viewer() -> void:
	_deck_viewer = Control.new()
	_deck_viewer.name = "DeckViewer"
	_deck_viewer.anchor_right = 1.0
	_deck_viewer.anchor_bottom = 1.0
	_deck_viewer.mouse_filter = Control.MOUSE_FILTER_STOP
	_deck_viewer.visible = false
	add_child(_deck_viewer)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.08, 0.20, 0.85)
	backdrop.anchor_right = 1.0
	backdrop.anchor_bottom = 1.0
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_input)
	_deck_viewer.add_child(backdrop)

	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck_viewer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(960, 640)
	BlueprintStyle.style_panel(panel)
	center.add_child(panel)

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

	_deck_title = Label.new()
	_deck_title.text = "Deck"
	_deck_title.add_theme_font_size_override("font_size", 24)
	BlueprintStyle.style_label(_deck_title, BlueprintStyle.TEXT)
	_deck_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_deck_title)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(120, 36)
	BlueprintStyle.style_button(close_btn)
	close_btn.pressed.connect(_close_deck_viewer)
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_deck_grid = GridContainer.new()
	_deck_grid.columns = 4
	_deck_grid.add_theme_constant_override("h_separation", 12)
	_deck_grid.add_theme_constant_override("v_separation", 12)
	_deck_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_deck_grid)


func _open_deck_viewer() -> void:
	_populate_deck_viewer()
	_deck_viewer.visible = true


func _close_deck_viewer() -> void:
	_deck_viewer.visible = false


func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_close_deck_viewer()


func _populate_deck_viewer() -> void:
	for child in _deck_grid.get_children():
		child.queue_free()
	var cards: Array[CardData] = GameState.full_deck()
	cards.sort_custom(func(a: CardData, b: CardData) -> bool: return a.display_name < b.display_name)
	if _deck_title != null:
		_deck_title.text = "Deck (%d cards)" % cards.size()
	for card in cards:
		var view := CARD_SCENE.instantiate()
		_deck_grid.add_child(view)
		view.set_card(card, -1)
