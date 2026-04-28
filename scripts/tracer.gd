extends Node3D

const LIFETIME_DEFAULT: float = 0.08
const THICKNESS_DEFAULT: float = 0.04
const ENERGY_DEFAULT: float = 4.0


func setup(from: Vector3, to: Vector3, color: Color, thickness: float = THICKNESS_DEFAULT, lifetime: float = LIFETIME_DEFAULT, energy: float = ENERGY_DEFAULT) -> void:
	var diff := to - from
	var distance := diff.length()
	if distance < 0.01:
		queue_free()
		return

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(thickness, thickness, distance)
	mesh_inst.mesh = box

	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh_inst.material_override = material
	add_child(mesh_inst)

	global_position = from + diff * 0.5
	var fwd := diff / distance
	var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	look_at(to, up)

	var tw := create_tween()
	tw.set_parallel(true)
	var fade_color := color
	fade_color.a = 0.0
	tw.tween_property(material, "albedo_color", fade_color, lifetime)
	tw.tween_property(material, "emission_energy_multiplier", 0.0, lifetime)
	tw.chain().tween_callback(queue_free)
