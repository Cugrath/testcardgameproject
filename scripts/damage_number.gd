extends Node3D

const RISE_SPEED: float = 1.6
const LIFETIME: float = 0.9
const SPAWN_JITTER: float = 0.35
const DRIFT_SPEED: float = 0.6

var _label: Label3D
var _elapsed: float = 0.0
var _drift: Vector3 = Vector3.ZERO


func setup(amount: int, world_pos: Vector3, color: Color = Color(1.0, 0.5, 0.5)) -> void:
	var theta := randf() * TAU
	var r := sqrt(randf()) * SPAWN_JITTER
	global_position = world_pos + Vector3(cos(theta) * r, randf_range(-0.1, 0.1), sin(theta) * r)
	var dtheta := randf() * TAU
	_drift = Vector3(cos(dtheta), 0.0, sin(dtheta)) * DRIFT_SPEED
	_label = Label3D.new()
	_label.text = str(amount)
	_label.font_size = 64
	_label.outline_size = 12
	_label.modulate = color
	_label.outline_modulate = Color(0, 0, 0, 1)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.001
	_label.render_priority = 10
	add_child(_label)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= LIFETIME:
		queue_free()
		return
	global_position.y += RISE_SPEED * delta
	global_position.x += _drift.x * delta
	global_position.z += _drift.z * delta
	if _label != null:
		var t: float = _elapsed / LIFETIME
		var c: Color = _label.modulate
		c.a = 1.0 - t
		_label.modulate = c
