class_name GridCell
extends Panel

signal cell_drop_requested(cell_pos: Vector2i, hand_index: int)
signal cell_hover_changed(cell_pos: Vector2i, is_hovering: bool)

enum TerrainKind { FLAT, PIT, SLOPE, STAIR }

var cell_pos: Vector2i = Vector2i.ZERO
var occupied: bool = false
var is_void: bool = false
var is_enemy_spawn: bool = false
var is_player_spawn: bool = false
var is_bat_spawn: bool = false
var is_crawler_spawn: bool = false
var height: int = 0
var terrain_kind: int = TerrainKind.FLAT
var terrain_dir: int = 0  # 0=N, 1=E, 2=S, 3=W (matches RoomShape.SlopeDir)

var _drag_active: bool = false
var _hovering: bool = false
var _shape_preview_active: bool = false
var _shape_preview_valid: bool = true

var _style_idle: StyleBoxFlat
var _style_empty_drag: StyleBoxFlat
var _style_hover: StyleBoxFlat
var _style_occupied: StyleBoxFlat
var _style_occupied_drag: StyleBoxFlat
var _style_void: StyleBoxFlat
var _style_enemy_spawn: StyleBoxFlat
var _style_enemy_spawn_drag: StyleBoxFlat
var _style_player_spawn: StyleBoxFlat
var _style_player_spawn_drag: StyleBoxFlat
var _style_bat_spawn: StyleBoxFlat
var _style_bat_spawn_drag: StyleBoxFlat
var _style_crawler_spawn: StyleBoxFlat
var _style_crawler_spawn_drag: StyleBoxFlat
var _style_shape_valid: StyleBoxFlat
var _style_shape_invalid: StyleBoxFlat
var _style_pit: StyleBoxFlat
var _style_pit_drag: StyleBoxFlat
var _style_slope: StyleBoxFlat
var _style_slope_drag: StyleBoxFlat
var _style_stair: StyleBoxFlat
var _style_stair_drag: StyleBoxFlat

var _aoe_overlay: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	_build_styles()
	_build_aoe_overlay()
	_refresh_style()


func _build_aoe_overlay() -> void:
	_aoe_overlay = ColorRect.new()
	_aoe_overlay.name = "AoEOverlay"
	_aoe_overlay.anchor_right = 1.0
	_aoe_overlay.anchor_bottom = 1.0
	_aoe_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aoe_overlay.color = Color(0, 0, 0, 0)
	_aoe_overlay.visible = false
	# Add as the first child so the marker label (added later by card_phase)
	# sits on top of it.
	add_child(_aoe_overlay)
	move_child(_aoe_overlay, 0)


func set_aoe_overlay(active: bool, color: Color = Color(0, 0, 0, 0)) -> void:
	if _aoe_overlay == null:
		return
	if active:
		_aoe_overlay.color = color
		_aoe_overlay.visible = true
	else:
		_aoe_overlay.visible = false


func _build_styles() -> void:
	# Blueprint palette: shallow blueprint-blue cells with thin white borders,
	# accent hues only on the cells that need to read distinctly (player /
	# enemy spawn types, drag-state, shape-validity).
	var idle_bg := Color(0.06, 0.22, 0.42)
	var idle_border := Color(1, 1, 1, 0.35)
	_style_idle = _make_box(idle_bg, idle_border)
	_style_empty_drag = _make_box(Color(0.10, 0.32, 0.55), Color(1, 1, 1, 0.85))
	_style_hover = _make_box(Color(0.16, 0.45, 0.70), Color(0.65, 0.90, 1.0))
	_style_occupied = _make_box(Color(0.10, 0.30, 0.52), Color(0.65, 0.90, 1.0, 0.90))
	_style_occupied_drag = _make_box(Color(0.45, 0.22, 0.22), Color(1.0, 0.55, 0.55))
	# Void cells fade into the blueprint background — basically invisible.
	_style_void = _make_box(Color(0.03, 0.13, 0.30, 0.55), Color(0, 0, 0, 0))
	_style_enemy_spawn = _make_box(Color(0.36, 0.14, 0.16), Color(1.0, 0.55, 0.55))
	_style_enemy_spawn_drag = _make_box(Color(0.46, 0.20, 0.20), Color(1.0, 0.65, 0.65))
	_style_player_spawn = _make_box(Color(0.14, 0.36, 0.22), Color(0.55, 1.0, 0.78))
	_style_player_spawn_drag = _make_box(Color(0.20, 0.46, 0.28), Color(0.65, 1.0, 0.85))
	_style_bat_spawn = _make_box(Color(0.36, 0.28, 0.10), Color(1.0, 0.92, 0.55))
	_style_bat_spawn_drag = _make_box(Color(0.46, 0.36, 0.14), Color(1.0, 0.95, 0.65))
	_style_crawler_spawn = _make_box(Color(0.32, 0.16, 0.34), Color(0.92, 0.72, 1.0))
	_style_crawler_spawn_drag = _make_box(Color(0.40, 0.20, 0.42), Color(0.95, 0.80, 1.0))
	_style_shape_valid = _make_box(Color(0.16, 0.45, 0.32), Color(0.65, 1.0, 0.85))
	_style_shape_invalid = _make_box(Color(0.45, 0.20, 0.22), Color(1.0, 0.55, 0.55))
	_style_pit = _make_box(Color(0.02, 0.10, 0.24), Color(1, 1, 1, 0.20))
	_style_pit_drag = _make_box(Color(0.04, 0.16, 0.32), Color(1, 1, 1, 0.45))
	# Slopes/stairs reuse the idle palette so they don't fight with the spawn
	# accent cells — height-based brightness modulation distinguishes them.
	_style_slope = _make_box(Color(0.07, 0.26, 0.46), Color(1, 1, 1, 0.30))
	_style_slope_drag = _make_box(Color(0.10, 0.34, 0.55), Color(1, 1, 1, 0.55))
	_style_stair = _make_box(Color(0.09, 0.30, 0.50), Color(1, 1, 1, 0.40))
	_style_stair_drag = _make_box(Color(0.12, 0.38, 0.60), Color(1, 1, 1, 0.65))


func _make_box(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(0)
	return s


func set_void(value: bool) -> void:
	is_void = value
	if value:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh_style()
	_refresh_modulate()


func set_occupied(value: bool) -> void:
	occupied = value
	_refresh_style()


func set_enemy_spawn(value: bool) -> void:
	is_enemy_spawn = value
	_refresh_style()


func set_bat_spawn(value: bool) -> void:
	is_bat_spawn = value
	_refresh_style()


func set_crawler_spawn(value: bool) -> void:
	is_crawler_spawn = value
	_refresh_style()


func set_player_spawn(value: bool) -> void:
	is_player_spawn = value
	_refresh_style()


func set_height(value: int) -> void:
	height = value
	_refresh_modulate()


func set_terrain(kind: int, dir: int = 0) -> void:
	terrain_kind = kind
	terrain_dir = dir
	_refresh_style()


func _refresh_modulate() -> void:
	if is_void:
		modulate = Color.WHITE
		return
	# Pits get a flat dark tint (the stylebox already colors them).
	if terrain_kind == TerrainKind.PIT:
		modulate = Color(0.85, 0.9, 1.0)
		return
	# Heights 0..MAX brighten the cell; negatives are handled by the pit branch.
	var h: int = max(0, height)
	var b: float = 1.0 + 0.18 * float(h)
	modulate = Color(b, b, b)


func set_drag_active(value: bool) -> void:
	_drag_active = value
	if not value:
		_hovering = false
	_refresh_style()


func set_shape_preview(active: bool, valid: bool = true) -> void:
	_shape_preview_active = active
	_shape_preview_valid = valid
	_refresh_style()


func set_marker(text: String) -> void:
	var m := get_node_or_null("Marker")
	if m is Label:
		(m as Label).text = text


func _on_mouse_entered() -> void:
	if is_void:
		return
	_hovering = true
	_refresh_style()
	cell_hover_changed.emit(cell_pos, true)


func _on_mouse_exited() -> void:
	_hovering = false
	_refresh_style()
	cell_hover_changed.emit(cell_pos, false)


func _refresh_style() -> void:
	var style: StyleBoxFlat
	if is_void:
		style = _style_void
	elif _shape_preview_active:
		style = _style_shape_valid if _shape_preview_valid else _style_shape_invalid
	elif _drag_active:
		if occupied:
			style = _style_occupied_drag
		elif _hovering:
			style = _style_hover
		elif is_player_spawn:
			style = _style_player_spawn_drag
		elif is_crawler_spawn:
			style = _style_crawler_spawn_drag
		elif is_bat_spawn:
			style = _style_bat_spawn_drag
		elif is_enemy_spawn:
			style = _style_enemy_spawn_drag
		elif terrain_kind == TerrainKind.PIT:
			style = _style_pit_drag
		elif terrain_kind == TerrainKind.SLOPE:
			style = _style_slope_drag
		elif terrain_kind == TerrainKind.STAIR:
			style = _style_stair_drag
		else:
			style = _style_empty_drag
	elif occupied:
		style = _style_occupied
	elif is_player_spawn:
		style = _style_player_spawn
	elif is_crawler_spawn:
		style = _style_crawler_spawn
	elif is_bat_spawn:
		style = _style_bat_spawn
	elif is_enemy_spawn:
		style = _style_enemy_spawn
	elif terrain_kind == TerrainKind.PIT:
		style = _style_pit
	elif terrain_kind == TerrainKind.SLOPE:
		style = _style_slope
	elif terrain_kind == TerrainKind.STAIR:
		style = _style_stair
	else:
		style = _style_idle
	add_theme_stylebox_override("panel", style)


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if is_void:
		return false
	return data is Dictionary and data.has("hand_index")


func _drop_data(_at: Vector2, data: Variant) -> void:
	cell_drop_requested.emit(cell_pos, int(data["hand_index"]))
