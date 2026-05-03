class_name DecoyPlayer
extends StaticBody3D

const DAMAGE_NUMBER_SCRIPT := preload("res://scripts/damage_number.gd")

signal died

@export var max_hp: int = 80
@export var aggro_radius: float = 18.0

var hp: int
var _dead: bool = false
var _body_mat: StandardMaterial3D


func _ready() -> void:
	hp = max_hp
	add_to_group("decoy")
	_build_visuals()


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.height = 2.0
	shape.radius = 0.4
	col.shape = shape
	col.position = Vector3(0, 1.0, 0)
	add_child(col)

	var mesh := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.height = 2.0
	cap.radius = 0.4
	mesh.mesh = cap
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.7, 0.85, 1.0)
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(0.4, 0.7, 1.0)
	_body_mat.emission_energy_multiplier = 0.6
	mesh.material_override = _body_mat
	mesh.position = Vector3(0, 1.0, 0)
	add_child(mesh)

	var aggro_mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = aggro_radius
	sphere.height = aggro_radius * 2.0
	aggro_mesh.mesh = sphere
	var aggro_mat := StandardMaterial3D.new()
	aggro_mat.albedo_color = Color(0.5, 0.8, 1.0, 0.10)
	aggro_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aggro_mat.emission_enabled = true
	aggro_mat.emission = Color(0.5, 0.8, 1.0)
	aggro_mat.emission_energy_multiplier = 0.25
	aggro_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aggro_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	aggro_mesh.material_override = aggro_mat
	aggro_mesh.position = Vector3(0, 1.0, 0)
	add_child(aggro_mesh)


func take_damage(amount: int, _attacker: Node = null) -> void:
	if _dead:
		return
	hp = max(hp - amount, 0)
	_spawn_damage_number(amount)
	if hp <= 0:
		_die()


func _die() -> void:
	if _dead:
		return
	_dead = true
	died.emit()
	queue_free()


func _spawn_damage_number(amount: int) -> void:
	var dn := Node3D.new()
	dn.set_script(DAMAGE_NUMBER_SCRIPT)
	get_parent().add_child(dn)
	dn.setup(amount, global_position + Vector3(0, 2.4, 0), Color(0.6, 0.85, 1.0))
