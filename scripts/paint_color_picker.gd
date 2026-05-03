class_name PaintColorPicker
extends Control

# Reusable modal that asks the player to choose a Paint color (Purple, Gold,
# or Red) for a freshly-acquired Paint card. Used by reward_phase + future
# shop checkout. Self-contained: parent it under any Control, call show_for
# (card, callback). Callback fires once with the chosen PaintColor enum and
# the picker auto-frees.
#
# Picker UI: 3 swatches in a row. Hovering a swatch displays a description
# below ("2× money on kill", etc.) so the player understands the choice
# before committing.

signal picked(color: int)

const SWATCH_COLORS := {
	CardData.PaintColor.PURPLE: Color(0.65, 0.30, 0.95),
	CardData.PaintColor.GOLD:   Color(1.00, 0.85, 0.30),
	CardData.PaintColor.RED:    Color(0.95, 0.25, 0.30),
}
const SWATCH_NAMES := {
	CardData.PaintColor.PURPLE: "Purple Paint",
	CardData.PaintColor.GOLD:   "Gold Paint",
	CardData.PaintColor.RED:    "Red Paint",
}
const SWATCH_DESCRIPTIONS := {
	CardData.PaintColor.PURPLE: "Slows + damages painted enemies (2 dmg/sec).",
	CardData.PaintColor.GOLD:   "Painted enemies drop double gold on death.",
	CardData.PaintColor.RED:    "Feng Shui: +1%% movement & attack speed per painted enemy or surface (max 100%%).",
}

# Tunable so callers can swap card sizes if a future card view changes scale.
const SWATCH_SIZE := Vector2(160, 160)
const PICKER_PANEL_SIZE := Vector2(720, 520)

var _description_label: Label
var _resolved: bool = false


# Spawn the picker as a child of `parent`, fill the screen, return self so
# callers can chain a callback or just await `picked`. The picker auto-frees
# after the player chooses (or cancels) — call sites don't need to clean up.
static func open(parent: Node, card: CardData) -> PaintColorPicker:
	var picker := PaintColorPicker.new()
	picker.anchor_right = 1.0
	picker.anchor_bottom = 1.0
	picker.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(picker)
	picker._build_ui(card)
	return picker


func _build_ui(card: CardData) -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.08, 0.20, 0.85)
	backdrop.anchor_right = 1.0
	backdrop.anchor_bottom = 1.0
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = PICKER_PANEL_SIZE
	BlueprintStyle.style_panel(panel)
	center.add_child(panel)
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
	title.text = "Choose Paint Color for %s" % (card.display_name if card != null else "Card")
	title.add_theme_font_size_override("font_size", 26)
	BlueprintStyle.style_label(title, BlueprintStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var swatch_row := HBoxContainer.new()
	swatch_row.add_theme_constant_override("separation", 18)
	swatch_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(swatch_row)
	for color_id in [CardData.PaintColor.PURPLE, CardData.PaintColor.GOLD, CardData.PaintColor.RED]:
		swatch_row.add_child(_make_swatch(color_id))
	# Hover description sits below the row — reads like the existing keyword
	# tooltips. Default text gets cleared/re-set by the swatch hover handlers.
	_description_label = Label.new()
	_description_label.add_theme_font_size_override("font_size", 16)
	_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description_label.custom_minimum_size = Vector2(PICKER_PANEL_SIZE.x - 80, 60)
	_description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	BlueprintStyle.style_label(_description_label, BlueprintStyle.TEXT_MUTED)
	_description_label.text = "Hover a color for details. Click to lock in."
	vbox.add_child(_description_label)


func _make_swatch(color_id: int) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = SWATCH_SIZE
	btn.flat = false
	# The swatch IS the color preview — fill the button with the paint color
	# via a styled stylebox.
	var sb := StyleBoxFlat.new()
	sb.bg_color = SWATCH_COLORS[color_id]
	sb.border_color = BlueprintStyle.BORDER_DIM
	sb.border_width_left = 4
	sb.border_width_top = 4
	sb.border_width_right = 4
	sb.border_width_bottom = 4
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	btn.add_theme_stylebox_override("normal", sb)
	# Hover stylebox: slightly brighter border to read interactive.
	var hb: StyleBoxFlat = sb.duplicate() as StyleBoxFlat
	hb.border_color = BlueprintStyle.ACCENT
	btn.add_theme_stylebox_override("hover", hb)
	btn.add_theme_stylebox_override("pressed", hb)
	btn.text = SWATCH_NAMES[color_id]
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0, 0, 0))
	btn.add_theme_color_override("font_outline_color", Color(1, 1, 1))
	btn.add_theme_constant_override("outline_size", 4)
	btn.mouse_entered.connect(_on_swatch_hover.bind(color_id))
	btn.pressed.connect(_on_swatch_picked.bind(color_id))
	return btn


func _on_swatch_hover(color_id: int) -> void:
	if _description_label == null:
		return
	_description_label.text = "%s — %s" % [SWATCH_NAMES[color_id], SWATCH_DESCRIPTIONS[color_id]]


func _on_swatch_picked(color_id: int) -> void:
	if _resolved:
		return
	_resolved = true
	picked.emit(color_id)
	queue_free()
