extends Node3D

const LIFETIME: float = 0.3
const START_SCALE: float = 0.04

var _elapsed: float = 0.0
var _mesh_inst: MeshInstance3D
var _mat: StandardMaterial3D
var _max_scale: float = 0.4
var _base_color: Color = Color(0.85, 0.78, 0.65, 0.9)


func setup(world_pos: Vector3, color: Color = Color(0.85, 0.78, 0.65, 0.9), max_scale: float = 0.4) -> void:
	global_position = world_pos
	_max_scale = max_scale
	_base_color = color
	_mesh_inst = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	_mesh_inst.mesh = s
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = color
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh_inst.material_override = _mat
	_mesh_inst.scale = Vector3.ONE * START_SCALE
	add_child(_mesh_inst)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= LIFETIME:
		queue_free()
		return
	var t: float = _elapsed / LIFETIME
	_mesh_inst.scale = Vector3.ONE * lerp(START_SCALE, _max_scale, t)
	var c: Color = _base_color
	c.a = (1.0 - t) * _base_color.a
	_mat.albedo_color = c
