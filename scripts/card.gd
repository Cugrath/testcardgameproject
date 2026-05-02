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
	cost_label.text = "$%d" % card_data.cost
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
	# Blueprint card frame: deep blueprint blue body, rarity color picks the
	# accent border so the four rarities still read at a glance.
	var color: Color = BlueprintStyle.color_for_rarity(card_data.rarity)
	var sb := StyleBoxFlat.new()
	sb.bg_color = BlueprintStyle.PANEL.lerp(color, 0.10)
	sb.border_color = color
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.set_corner_radius_all(2)
	add_theme_stylebox_override("panel", sb)
	if cost_label != null:
		BlueprintStyle.style_label(cost_label, BlueprintStyle.ACCENT_GOLD)
	if title_label != null:
		BlueprintStyle.style_label(title_label, BlueprintStyle.TEXT)
	if effect_label_node != null:
		BlueprintStyle.style_label(effect_label_node, color)
	if desc_label != null:
		BlueprintStyle.style_label(desc_label, BlueprintStyle.TEXT_MUTED)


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
	var color: Color = BlueprintStyle.color_for_rarity(card_data.rarity)
	BlueprintStyle.style_panel(preview, BlueprintStyle.PANEL_HIGH, color)
	var label := Label.new()
	label.text = "%s\n($%d)" % [card_data.display_name, card_data.cost]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.anchor_right = 1.0
	label.anchor_bottom = 1.0
	BlueprintStyle.style_label(label, BlueprintStyle.TEXT)
	preview.add_child(label)
	preview.modulate = Color(1, 1, 1, 0.9)
	return preview
