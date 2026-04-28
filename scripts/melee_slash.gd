extends MeshInstance3D

const LIFETIME: float = 0.22
const SEGMENTS: int = 24
const ROLL_ANGLE_DEG: float = 28.0
const HEIGHT_RATIO: float = 0.36
const HEIGHT_TAPER_MIN: float = 0.35

var _elapsed: float = 0.0
var _mat: StandardMaterial3D
var _base_color: Color


func setup(origin: Vector3, forward: Vector3, right: Vector3, up: Vector3, melee_range: float, half_angle_rad: float, color: Color = Color(0.7, 0.95, 1.0, 0.95)) -> void:
	global_position = origin
	_base_color = color
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = color
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.emission_enabled = true
	_mat.emission = color
	_mat.emission_energy_multiplier = 4.5
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.no_depth_test = true
	material_override = _mat

	var fwd := forward.normalized()
	var rt := right.normalized()
	var u := up.normalized()

	var roll := deg_to_rad(ROLL_ANGLE_DEG)
	var slash_side := rt * cos(roll) - u * sin(roll)
	var slash_up := rt * sin(roll) + u * cos(roll)

	var radius := melee_range
	var half_height := melee_range * HEIGHT_RATIO

	var im := ImmediateMesh.new()
	mesh = im
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in SEGMENTS + 1:
		var t: float = float(i) / float(SEGMENTS)
		var angle: float = lerp(-half_angle_rad, half_angle_rad, t)
		var dir: Vector3 = (fwd * cos(angle) + slash_side * sin(angle)).normalized()
		var pos: Vector3 = dir * radius
		var taper: float = HEIGHT_TAPER_MIN + (1.0 - HEIGHT_TAPER_MIN) * sin(t * PI)
		var hh: float = half_height * taper
		im.surface_add_vertex(pos + slash_up * hh)
		im.surface_add_vertex(pos - slash_up * hh)
	im.surface_end()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= LIFETIME:
		queue_free()
		return
	var t: float = _elapsed / LIFETIME
	var alpha: float = (1.0 - t) * _base_color.a
	var c: Color = _base_color
	c.a = alpha
	if _mat != null:
		_mat.albedo_color = c
		_mat.emission = c
