class_name GridCell
extends Panel

signal cell_drop_requested(cell_pos: Vector2i, hand_index: int)

var cell_pos: Vector2i = Vector2i.ZERO
var occupied: bool = false
var is_void: bool = false

var _drag_active: bool = false
var _hovering: bool = false

var _style_idle: StyleBoxFlat
var _style_empty_drag: StyleBoxFlat
var _style_hover: StyleBoxFlat
var _style_occupied: StyleBoxFlat
var _style_occupied_drag: StyleBoxFlat
var _style_void: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	_build_styles()
	_refresh_style()


func _build_styles() -> void:
	_style_idle = _make_box(Color(0.18, 0.19, 0.24), Color(0.30, 0.32, 0.40))
	_style_empty_drag = _make_box(Color(0.18, 0.32, 0.22), Color(0.40, 0.75, 0.50))
	_style_hover = _make_box(Color(0.22, 0.55, 0.30), Color(0.55, 1.0, 0.65))
	_style_occupied = _make_box(Color(0.24, 0.21, 0.27), Color(0.45, 0.40, 0.55))
	_style_occupied_drag = _make_box(Color(0.40, 0.20, 0.22), Color(0.85, 0.40, 0.45))
	_style_void = _make_box(Color(0.04, 0.04, 0.06), Color(0.08, 0.08, 0.10))


func _make_box(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	return s


func set_void(value: bool) -> void:
	is_void = value
	if value:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh_style()


func set_occupied(value: bool) -> void:
	occupied = value
	_refresh_style()


func set_drag_active(value: bool) -> void:
	_drag_active = value
	if not value:
		_hovering = false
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


func _on_mouse_exited() -> void:
	_hovering = false
	_refresh_style()


func _refresh_style() -> void:
	var style: StyleBoxFlat
	if is_void:
		style = _style_void
	elif _drag_active:
		if occupied:
			style = _style_occupied_drag
		elif _hovering:
			style = _style_hover
		else:
			style = _style_empty_drag
	else:
		style = _style_occupied if occupied else _style_idle
	add_theme_stylebox_override("panel", style)


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if is_void or occupied:
		return false
	return data is Dictionary and data.has("hand_index")


func _drop_data(_at: Vector2, data: Variant) -> void:
	cell_drop_requested.emit(cell_pos, int(data["hand_index"]))
