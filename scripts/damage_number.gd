extends Node3D

const RISE_SPEED: float = 1.6
const LIFETIME: float = 0.9
const SPAWN_JITTER: float = 0.35
const DRIFT_SPEED: float = 0.6


func setup(amount: int, world_pos: Vector3, color: Color = Color(1.0, 0.5, 0.5)) -> void:
	var theta := randf() * TAU
	var r := sqrt(randf()) * SPAWN_JITTER
	var start_pos := world_pos + Vector3(cos(theta) * r, randf_range(-0.1, 0.1), sin(theta) * r)
	global_position = start_pos
	var dtheta := randf() * TAU
	var drift := Vector3(cos(dtheta), 0.0, sin(dtheta)) * DRIFT_SPEED

	var label := Label3D.new()
	label.text = str(amount)
	label.font_size = 64
	label.outline_size = 12
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 1)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.001
	label.render_priority = 10
	add_child(label)

	var end_pos := start_pos + Vector3(drift.x * LIFETIME, RISE_SPEED * LIFETIME, drift.z * LIFETIME)
	var fade_color := color
	fade_color.a = 0.0

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", end_pos, LIFETIME)
	tw.tween_property(label, "modulate", fade_color, LIFETIME)
	tw.chain().tween_callback(queue_free)
