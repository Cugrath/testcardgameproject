extends Node3D

const LIFETIME: float = 0.3
const START_SCALE: float = 0.04


func setup(world_pos: Vector3, color: Color = Color(0.85, 0.78, 0.65, 0.9), max_scale: float = 0.4) -> void:
	global_position = world_pos
	var mesh_inst := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	mesh_inst.mesh = s
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh_inst.material_override = mat
	mesh_inst.scale = Vector3.ONE * START_SCALE
	add_child(mesh_inst)

	var fade_color := color
	fade_color.a = 0.0

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mesh_inst, "scale", Vector3.ONE * max_scale, LIFETIME)
	tw.tween_property(mat, "albedo_color", fade_color, LIFETIME)
	tw.chain().tween_callback(queue_free)
