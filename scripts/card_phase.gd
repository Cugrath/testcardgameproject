extends Control

const CARD_SCENE := preload("res://scenes/card.tscn")
const GRID_W: int = 15
const GRID_H: int = 15

@onready var energy_label: Label = $Layout/TopBar/EnergyLabel
@onready var deck_label: Label = $Layout/TopBar/DeckLabel
@onready var discard_label: Label = $Layout/TopBar/DiscardLabel
@onready var queue_label: Label = $Layout/TopBar/QueueLabel
@onready var grid: GridContainer = $Layout/PlayZone/Inner/PreviewAspect/PreviewPanel/GridMargin/Grid
@onready var hand_container: HBoxContainer = $Layout/HandPanel/HandContainer
@onready var start_fight_button: Button = $Layout/BottomBar/StartFightButton
@onready var room_label: Label = $Layout/PlayZone/Inner/Label

var _grid_cells: Array[GridCell] = []


func _ready() -> void:
	grid.columns = GRID_W
	_build_grid()

	GameState.hand_changed.connect(_refresh_hand)
	GameState.energy_changed.connect(_refresh_status)
	GameState.queue_changed.connect(_refresh_queue_view)
	GameState.room_changed.connect(_on_room_changed)
	start_fight_button.pressed.connect(_on_start_fight_pressed)

	_apply_room(GameState.current_room)
	_refresh_hand()
	_refresh_status()
	_refresh_queue_view()


func _build_grid() -> void:
	for child in grid.get_children():
		child.queue_free()
	_grid_cells.clear()
	for y in GRID_H:
		for x in GRID_W:
			var cell := GridCell.new()
			cell.cell_pos = Vector2i(x, y)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
			cell.custom_minimum_size = Vector2(20, 20)
			var label := Label.new()
			label.name = "Marker"
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.anchor_right = 1.0
			label.anchor_bottom = 1.0
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_font_size_override("font_size", 18)
			cell.add_child(label)
			cell.cell_drop_requested.connect(_on_cell_drop)
			grid.add_child(cell)
			_grid_cells.append(cell)


func _apply_room(room: RoomShape) -> void:
	var has_room := room != null
	var spawn_set: Dictionary = {}
	for c in GameState.current_enemy_spawns:
		spawn_set[c] = true
	var player_cell: Vector2i = room.player_spawn_cell if has_room else Vector2i(-1, -1)
	for cell in _grid_cells:
		var v := has_room and not room.is_valid(cell.cell_pos)
		cell.set_void(v)
		cell.set_player_spawn(not v and has_room and cell.cell_pos == player_cell)
		cell.set_enemy_spawn(not v and spawn_set.has(cell.cell_pos))
	if room_label != null:
		room_label.text = "Room: %s — drop cards on cells" % (room.display_name if has_room else "?")


func _on_room_changed(room: RoomShape) -> void:
	_apply_room(room)
	_refresh_queue_view()


func _refresh_hand() -> void:
	for child in hand_container.get_children():
		child.queue_free()
	for i in GameState.hand.size():
		var view := CARD_SCENE.instantiate()
		hand_container.add_child(view)
		view.set_card(GameState.hand[i], i)
		view.playable = GameState.hand[i].cost <= GameState.energy
	_refresh_status()


func _refresh_status() -> void:
	energy_label.text = "Energy: %d / %d" % [GameState.energy, GameState.max_energy]
	deck_label.text = "Deck: %d" % GameState.draw_pile.size()
	discard_label.text = "Discard: %d" % GameState.discard_pile.size()
	queue_label.text = "Queued: %d" % GameState.queued_modifiers.size()
	for view in hand_container.get_children():
		if view is CardView and view.card_data != null:
			view.playable = view.card_data.cost <= GameState.energy


func _refresh_queue_view() -> void:
	for cell in _grid_cells:
		cell.set_occupied(false)
		var base_marker := ""
		if cell.is_player_spawn:
			base_marker = "P"
		elif cell.is_enemy_spawn:
			base_marker = "E"
		cell.set_marker(base_marker)

	for mod in GameState.queued_modifiers:
		var glyph: String = _glyph_for(mod.get("type", -1))
		var cells: Array = mod.get("cells", [])
		for c in cells:
			var idx: int = int(c.y) * GRID_W + int(c.x)
			if idx >= 0 and idx < _grid_cells.size():
				_grid_cells[idx].set_occupied(true)
				_grid_cells[idx].set_marker(glyph)
	_refresh_status()


func _glyph_for(effect_type: int) -> String:
	match effect_type:
		CardData.EffectType.JUMP_PAD: return "^"
		CardData.EffectType.PLATFORM: return "#"
		CardData.EffectType.HEALTH_PACK: return "+"
		CardData.EffectType.COVER: return "B"
		CardData.EffectType.AMMO_CRATE: return "A"
	return "?"


func _on_cell_drop(cell_pos: Vector2i, hand_index: int) -> void:
	GameState.play_card_at(hand_index, cell_pos)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		for cell in _grid_cells:
			cell.set_drag_active(true)
	elif what == NOTIFICATION_DRAG_END:
		for cell in _grid_cells:
			cell.set_drag_active(false)


func _on_start_fight_pressed() -> void:
	GameState.start_fight_phase()
