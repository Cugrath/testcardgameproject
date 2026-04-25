extends Node3D

const LIFETIME: float = 0.08
const THICKNESS: float = 0.04

var _elapsed: float = 0.0
var _material: StandardMaterial3D


func setup(from: Vector3, to: Vector3, color: Color) -> void:
	var diff := to - from
	var distance := diff.length()
	if distance < 0.01:
		queue_free()
		return

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(THICKNESS, THICKNESS, distance)
	mesh_inst.mesh = box

	_material = StandardMaterial3D.new()
	_material.albedo_color = color
	_material.emission_enabled = true
	_material.emission = color
	_material.emission_energy_multiplier = 4.0
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh_inst.material_override = _material
	add_child(mesh_inst)

	global_position = from + diff * 0.5
	var fwd := diff / distance
	var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	look_at(to, up)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= LIFETIME:
		queue_free()
		return
	if _material:
		var t := _elapsed / LIFETIME
		var c := _material.albedo_color
		c.a = 1.0 - t
		_material.albedo_color = c
		_material.emission_energy_multiplier = 4.0 * (1.0 - t)
