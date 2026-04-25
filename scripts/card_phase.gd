extends Control

const CARD_SCENE := preload("res://scenes/card.tscn")
const GRID_SIZE: int = 5

@onready var energy_label: Label = $Layout/TopBar/EnergyLabel
@onready var deck_label: Label = $Layout/TopBar/DeckLabel
@onready var discard_label: Label = $Layout/TopBar/DiscardLabel
@onready var queue_label: Label = $Layout/TopBar/QueueLabel
@onready var grid: GridContainer = $Layout/PlayZone/Inner/PreviewAspect/PreviewPanel/Grid
@onready var hand_container: HBoxContainer = $Layout/HandPanel/HandContainer
@onready var start_fight_button: Button = $Layout/BottomBar/StartFightButton

var _grid_cells: Array[Panel] = []


func _ready() -> void:
	grid.columns = GRID_SIZE
	_build_grid()

	GameState.hand_changed.connect(_refresh_hand)
	GameState.energy_changed.connect(_refresh_status)
	GameState.queue_changed.connect(_refresh_queue_view)
	start_fight_button.pressed.connect(_on_start_fight_pressed)

	_refresh_hand()
	_refresh_status()
	_refresh_queue_view()


func _build_grid() -> void:
	for child in grid.get_children():
		child.queue_free()
	_grid_cells.clear()
	for i in GRID_SIZE * GRID_SIZE:
		var cell := Panel.new()
		cell.custom_minimum_size = Vector2(48, 48)
		var label := Label.new()
		label.name = "Marker"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.anchor_right = 1.0
		label.anchor_bottom = 1.0
		label.add_theme_font_size_override("font_size", 22)
		cell.add_child(label)
		grid.add_child(cell)
		_grid_cells.append(cell)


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
		var marker: Label = cell.get_node("Marker")
		marker.text = ""

	for mod in GameState.queued_modifiers:
		var glyph: String = _glyph_for(mod.get("type", -1))
		var cells: Array = mod.get("cells", [])
		for c in cells:
			var idx: int = int(c.y) * GRID_SIZE + int(c.x)
			if idx >= 0 and idx < _grid_cells.size():
				var marker: Label = _grid_cells[idx].get_node("Marker")
				marker.text = glyph
	_refresh_status()


func _glyph_for(effect_type: int) -> String:
	match effect_type:
		CardData.EffectType.JUMP_PAD: return "^"
		CardData.EffectType.PLATFORM: return "#"
		CardData.EffectType.HEALTH_PACK: return "+"
		CardData.EffectType.COVER: return "B"
		CardData.EffectType.AMMO_CRATE: return "A"
	return "?"


func _on_start_fight_pressed() -> void:
	GameState.start_fight_phase()
