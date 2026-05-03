class_name KeywordTooltip
extends RefCounted

# Singleton-ish tooltip helper. Cards call show_for(card_view) on hover and
# hide() on exit; the tooltip floats next to the hovered card listing every
# keyword on the card with its description. Anchors to a CanvasLayer attached
# to the SceneTree root so it draws above any phase Control or modal.
#
# Use the static API only (`KeywordTooltip.show_for(...)` etc.). The class
# lazily initialises a single CanvasLayer the first time it's called.

const PANEL_WIDTH: float = 280.0
const KEYWORD_FONT_SIZE: int = 16
const DESC_FONT_SIZE: int = 13
const PANEL_OFFSET_X: float = 12.0
const PANEL_OFFSET_Y: float = 0.0

static var _layer: CanvasLayer = null
static var _panel: PanelContainer = null
static var _vbox: VBoxContainer = null
static var _current_card: Object = null


# Show the tooltip next to the given CardView. No-op if the card has no
# registered keywords.
static func show_for(card_view: Control) -> void:
	if card_view == null or not is_instance_valid(card_view):
		hide()
		return
	var data = card_view.get("card_data")
	if data == null:
		hide()
		return
	var keywords: Array = data.keywords if data.keywords != null else []
	# Filter to keywords the registry knows about; unknown strings are silently
	# skipped (typo guard).
	var known: Array = []
	for k in keywords:
		if KeywordRegistry.is_known(k):
			known.append(k)
	if known.is_empty():
		hide()
		return
	_ensure_built(card_view)
	_populate(known)
	_position_next_to(card_view)
	_panel.visible = true
	_current_card = card_view


static func hide() -> void:
	if _panel != null and is_instance_valid(_panel):
		_panel.visible = false
	_current_card = null


# If the currently-hovered card just got freed (e.g. drag-drop replaced it),
# the tooltip should disappear too.
static func clear_if_for(card_view: Object) -> void:
	if _current_card == card_view:
		hide()


# --- Internal ----------------------------------------------------------------

static func _ensure_built(any_node_in_tree: Node) -> void:
	if _panel != null and is_instance_valid(_panel):
		return
	if any_node_in_tree == null or not is_instance_valid(any_node_in_tree):
		return
	_layer = CanvasLayer.new()
	# High layer so it sits above everything (modals, etc.).
	_layer.layer = 100
	any_node_in_tree.get_tree().root.add_child(_layer)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	BlueprintStyle.style_panel(_panel, BlueprintStyle.PANEL_HIGH, BlueprintStyle.ACCENT)
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_layer.add_child(_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(margin)
	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(_vbox)
	_panel.visible = false


static func _populate(keywords: Array) -> void:
	for child in _vbox.get_children():
		child.queue_free()
	for kw in keywords:
		var entry := VBoxContainer.new()
		entry.add_theme_constant_override("separation", 2)
		var name_lbl := Label.new()
		name_lbl.text = kw
		name_lbl.add_theme_font_size_override("font_size", KEYWORD_FONT_SIZE)
		BlueprintStyle.style_label(name_lbl, BlueprintStyle.ACCENT)
		entry.add_child(name_lbl)
		var desc_lbl := Label.new()
		desc_lbl.text = KeywordRegistry.description_for(kw)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", DESC_FONT_SIZE)
		BlueprintStyle.style_label(desc_lbl, BlueprintStyle.TEXT_MUTED)
		desc_lbl.custom_minimum_size = Vector2(PANEL_WIDTH - 20, 0)
		entry.add_child(desc_lbl)
		_vbox.add_child(entry)


# Place the tooltip to the right of the card. If it would overflow the
# screen, flip to the left side. Vertical alignment matches the card's top.
static func _position_next_to(card_view: Control) -> void:
	if _panel == null or card_view == null or not is_instance_valid(card_view):
		return
	# Force a layout pass so the panel reports a real size.
	_panel.reset_size()
	var panel_size: Vector2 = _panel.size
	var card_rect_pos: Vector2 = card_view.global_position
	var card_size: Vector2 = card_view.size
	var viewport_size: Vector2 = card_view.get_viewport_rect().size
	var x: float = card_rect_pos.x + card_size.x + PANEL_OFFSET_X
	if x + panel_size.x > viewport_size.x:
		x = card_rect_pos.x - panel_size.x - PANEL_OFFSET_X
	x = clampf(x, 8.0, viewport_size.x - panel_size.x - 8.0)
	var y: float = card_rect_pos.y + PANEL_OFFSET_Y
	y = clampf(y, 8.0, viewport_size.y - panel_size.y - 8.0)
	_panel.position = Vector2(x, y)
