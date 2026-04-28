class_name CardView
extends PanelContainer

@onready var cost_label: Label = $Margin/Body/Header/CostLabel
@onready var title_label: Label = $Margin/Body/Header/TitleLabel
@onready var art_rect: TextureRect = $Margin/Body/ArtRect
@onready var art_placeholder: ColorRect = $Margin/Body/ArtRect/Placeholder
@onready var effect_label_node: Label = $Margin/Body/EffectLabel
@onready var desc_label: Label = $Margin/Body/DescLabel

var card_data: CardData
var hand_index: int = -1
var playable: bool = true:
	set(value):
		playable = value
		modulate = Color(1, 1, 1, 1) if value else Color(0.5, 0.5, 0.5, 1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_disable_child_mouse_input(self)
	_refresh()


func _disable_child_mouse_input(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_disable_child_mouse_input(child)


func set_card(data: CardData, idx: int) -> void:
	card_data = data
	hand_index = idx
	if is_node_ready():
		_refresh()


func _refresh() -> void:
	if card_data == null:
		return
	cost_label.text = str(card_data.cost)
	title_label.text = card_data.display_name
	effect_label_node.text = "%s x%d" % [card_data.effect_label(), card_data.effect_amount]
	desc_label.text = card_data.description
	if card_data.art != null:
		art_rect.texture = card_data.art
		art_placeholder.visible = false
	else:
		art_rect.texture = null
		art_placeholder.visible = true
	_apply_rarity_style()


func _apply_rarity_style() -> void:
	var color: Color = _rarity_color(card_data.rarity)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.13, 0.16).lerp(color, 0.18)
	sb.border_color = color
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", sb)


static func _rarity_color(r: int) -> Color:
	match r:
		CardData.Rarity.NORMAL: return Color(0.65, 0.65, 0.7)
		CardData.Rarity.UNCOMMON: return Color(0.35, 0.85, 0.45)
		CardData.Rarity.RARE: return Color(0.35, 0.6, 1.0)
		CardData.Rarity.ULTRA_RARE: return Color(1.0, 0.45, 0.85)
	return Color(0.65, 0.65, 0.7)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not playable or card_data == null or hand_index < 0:
		return null
	var preview := _make_drag_preview()
	set_drag_preview(preview)
	modulate = Color(1, 1, 1, 0.3)
	return {"hand_index": hand_index, "card_id": card_data.id}


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		modulate = Color(1, 1, 1, 1) if playable else Color(0.5, 0.5, 0.5, 1)


func _make_drag_preview() -> Control:
	var preview := PanelContainer.new()
	preview.custom_minimum_size = size
	var label := Label.new()
	label.text = "%s\n(cost %d)" % [card_data.display_name, card_data.cost]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.anchor_right = 1.0
	label.anchor_bottom = 1.0
	preview.add_child(label)
	preview.modulate = Color(1, 1, 1, 0.85)
	return preview
