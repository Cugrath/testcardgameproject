extends Control

const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

var _resolved: bool = false


func _ready() -> void:
	_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()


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
	add_child(BlueprintStyle.make_screen_bg())

	var hud := HBoxContainer.new()
	hud.set_script(PLAYER_STATS_HUD_SCRIPT)
	hud.anchor_left = 0.0
	hud.anchor_top = 0.0
	hud.offset_left = 16.0
	hud.offset_top = 16.0
	add_child(hud)

	var center := CenterContainer.new()
	_full_rect(center)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	var title := Label.new()
	title.text = "Rest Site"
	title.add_theme_font_size_override("font_size", 40)
	BlueprintStyle.style_label(title, BlueprintStyle.NODE_REST, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Pick one. The choice is yours."
	subtitle.add_theme_font_size_override("font_size", 16)
	BlueprintStyle.style_label(subtitle, BlueprintStyle.TEXT_MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(subtitle)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 32)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(row)

	row.add_child(_make_choice("Restore Health", "Heal to full HP.", _on_heal))
	row.add_child(_make_choice("Restore Ammo", "Reload all weapons to full.", _on_ammo))


func _make_choice(label: String, desc: String, cb: Callable) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(280, 220)
	BlueprintStyle.style_panel(panel, BlueprintStyle.PANEL, BlueprintStyle.NODE_REST)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var name_lbl := Label.new()
	name_lbl.text = label
	name_lbl.add_theme_font_size_override("font_size", 22)
	BlueprintStyle.style_label(name_lbl, BlueprintStyle.TEXT)
	col.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = desc
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 14)
	BlueprintStyle.style_label(desc_lbl, BlueprintStyle.TEXT_MUTED)
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(desc_lbl)

	var btn := Button.new()
	btn.text = "Choose"
	btn.custom_minimum_size = Vector2(180, 36)
	BlueprintStyle.style_button(btn, BlueprintStyle.NODE_REST)
	btn.pressed.connect(cb)
	col.add_child(btn)

	return panel


func _on_heal() -> void:
	if _resolved:
		return
	_resolved = true
	GameState.player_hp = GameState.player_max_hp
	GameState.player_stats_changed.emit()
	GameState.complete_side_phase()


func _on_ammo() -> void:
	if _resolved:
		return
	_resolved = true
	GameState.player_rifle_ammo = GameState.player_max_rifle_ammo
	GameState.player_shotgun_ammo = GameState.player_max_shotgun_ammo
	GameState.player_stats_changed.emit()
	GameState.complete_side_phase()
