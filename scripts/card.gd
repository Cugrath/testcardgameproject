class_name CardView
extends PanelContainer

@onready var cost_label: Label = $Margin/Body/TopRow/CostLabel
@onready var school_badge: Label = $Margin/Body/TopRow/SchoolBadge
@onready var title_label: Label = $Margin/Body/TitleLabel
@onready var art_rect: TextureRect = $Margin/Body/ArtRect
@onready var art_placeholder: ColorRect = $Margin/Body/ArtRect/Placeholder
@onready var effect_label_node: Label = $Margin/Body/EffectLabel
@onready var desc_label: RichTextLabel = $Margin/Body/DescLabel

var card_data: CardData
var hand_index: int = -1
var playable: bool = true:
	set(value):
		playable = value
		modulate = Color(1, 1, 1, 1) if value else Color(0.5, 0.5, 0.5, 1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_disable_child_mouse_input(self)
	# Hover triggers the keyword tooltip if the card has any registered keywords.
	# Connect-once guards in case _ready is somehow re-entered.
	if not mouse_entered.is_connected(_on_mouse_entered_self):
		mouse_entered.connect(_on_mouse_entered_self)
	if not mouse_exited.is_connected(_on_mouse_exited_self):
		mouse_exited.connect(_on_mouse_exited_self)
	if not tree_exiting.is_connected(_on_tree_exiting):
		tree_exiting.connect(_on_tree_exiting)
	_refresh()


func _on_mouse_entered_self() -> void:
	KeywordTooltip.show_for(self)


func _on_mouse_exited_self() -> void:
	KeywordTooltip.clear_if_for(self)


func _on_tree_exiting() -> void:
	# If the hovered card disappears mid-hover, we won't get mouse_exited.
	KeywordTooltip.clear_if_for(self)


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
	# Paint cards with a chosen color get the color suffixed in the title
	# ("Spray Paint (Purple)"); unset paint cards stay generic so the player
	# isn't lied to about which color they're getting.
	title_label.text = card_data.paint_display_name()
	effect_label_node.text = "%s x%d" % [card_data.effect_label(), card_data.effect_amount]
	desc_label.text = _format_description(card_data.description, card_data.keywords)
	if card_data.art != null:
		art_rect.texture = card_data.art
		art_placeholder.visible = false
	else:
		art_rect.texture = null
		art_placeholder.visible = true
	_apply_rarity_style()


# Wraps each keyword found in the description with [b][color=#...]...[/color][/b]
# so keywords stand out inline. Match is case-sensitive and longest-first to
# avoid "Cook" inside "Cook Up" double-wrapping.
func _format_description(text: String, keywords: Array) -> String:
	if text.is_empty() or keywords.is_empty():
		return text
	var sorted := keywords.duplicate()
	sorted.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	var accent_html := "#" + BlueprintStyle.ACCENT.to_html(false)
	var out := text
	for k in sorted:
		if not (k is String) or k.is_empty():
			continue
		var replacement := "[b][color=%s]%s[/color][/b]" % [accent_html, k]
		out = out.replace(k, replacement)
	return out


func _apply_rarity_style() -> void:
	# Blueprint card frame: deep blueprint blue body. Rarity color rims the
	# border (rarity tier signal); school color tints the body subtly (school
	# identity signal). Both signals are visible without fighting each other.
	var rarity_color: Color = BlueprintStyle.color_for_rarity(card_data.rarity)
	var school_color: Color = BlueprintStyle.color_for_school(card_data.school)
	var sb := StyleBoxFlat.new()
	sb.bg_color = BlueprintStyle.PANEL.lerp(school_color, 0.18)
	sb.border_color = rarity_color
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.set_corner_radius_all(2)
	add_theme_stylebox_override("panel", sb)
	if cost_label != null:
		BlueprintStyle.style_label(cost_label, BlueprintStyle.ACCENT_GOLD, true)
	if title_label != null:
		BlueprintStyle.style_label(title_label, BlueprintStyle.TEXT)
	if effect_label_node != null:
		BlueprintStyle.style_label(effect_label_node, rarity_color)
	if desc_label != null:
		# RichTextLabel uses `default_color` for normal text (Label's `font_color`
		# is ignored), so set it directly. Bolded keyword spans override locally
		# via [color=...] tags emitted by _format_description.
		desc_label.add_theme_color_override("default_color", BlueprintStyle.TEXT_MUTED)
	if school_badge != null:
		school_badge.text = BlueprintStyle.glyph_for_school(card_data.school)
		school_badge.add_theme_color_override("font_color", school_color)
		school_badge.add_theme_color_override("font_outline_color", BlueprintStyle.OUTLINE_DARK)
		school_badge.add_theme_constant_override("outline_size", 4)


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
	label.text = "%s\n($%d)" % [card_data.paint_display_name(), card_data.cost]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.anchor_right = 1.0
	label.anchor_bottom = 1.0
	BlueprintStyle.style_label(label, BlueprintStyle.TEXT)
	preview.add_child(label)
	preview.modulate = Color(1, 1, 1, 0.9)
	return preview
