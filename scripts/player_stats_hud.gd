extends HBoxContainer

const HP_FILL_COLOR := Color(0.25, 0.85, 0.35)
const HP_BG_COLOR := Color(0.15, 0.15, 0.15, 0.85)
const RIFLE_FILL_COLOR := Color(1.0, 0.92, 0.45)
const SHOTGUN_FILL_COLOR := Color(1.0, 0.55, 0.4)
const BAR_BG_COLOR := Color(0.15, 0.15, 0.15, 0.85)

var _hp_bar: ProgressBar
var _rifle_label: Label
var _rifle_bar: ProgressBar
var _shotgun_label: Label
var _shotgun_bar: ProgressBar
var _gold_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 28)
	_build()
	if not GameState.player_stats_changed.is_connected(_refresh):
		GameState.player_stats_changed.connect(_refresh)
	if not GameState.gold_changed.is_connected(_refresh):
		GameState.gold_changed.connect(_refresh)
	_refresh()


func _build() -> void:
	add_child(_make_hp_section())
	add_child(_make_ammo_section("Rifle", RIFLE_FILL_COLOR, true))
	add_child(_make_ammo_section("Shotgun", SHOTGUN_FILL_COLOR, false))
	_gold_label = Label.new()
	_gold_label.add_theme_font_size_override("font_size", 16)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.30))
	_gold_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_gold_label.add_theme_constant_override("outline_size", 4)
	add_child(_gold_label)


func _make_hp_section() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = "HP"
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	lbl.add_theme_constant_override("outline_size", 4)
	box.add_child(lbl)
	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(180, 18)
	_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_bar(_hp_bar, HP_FILL_COLOR)
	box.add_child(_hp_bar)
	return box


func _make_ammo_section(_name_text: String, fill_color: Color, is_rifle: bool) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", fill_color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	lbl.add_theme_constant_override("outline_size", 4)
	box.add_child(lbl)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(120, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_bar(bar, fill_color)
	box.add_child(bar)
	if is_rifle:
		_rifle_label = lbl
		_rifle_bar = bar
	else:
		_shotgun_label = lbl
		_shotgun_bar = bar
	return box


func _style_bar(bar: ProgressBar, fill_color: Color) -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = BAR_BG_COLOR
	bg.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("background", bg)


func _refresh() -> void:
	if _hp_bar != null:
		_hp_bar.max_value = max(GameState.player_max_hp, 1)
		_hp_bar.value = GameState.player_hp
	if _rifle_label != null:
		_rifle_label.text = "Rifle %d/%d" % [GameState.player_rifle_ammo, GameState.player_max_rifle_ammo]
	if _rifle_bar != null:
		_rifle_bar.max_value = max(GameState.player_max_rifle_ammo, 1)
		_rifle_bar.value = GameState.player_rifle_ammo
	if _shotgun_label != null:
		_shotgun_label.text = "Shotgun %d/%d" % [GameState.player_shotgun_ammo, GameState.player_max_shotgun_ammo]
	if _shotgun_bar != null:
		_shotgun_bar.max_value = max(GameState.player_max_shotgun_ammo, 1)
		_shotgun_bar.value = GameState.player_shotgun_ammo
	if _gold_label != null:
		_gold_label.text = "Gold %d" % GameState.gold
