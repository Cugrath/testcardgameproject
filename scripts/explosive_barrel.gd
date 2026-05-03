class_name ExplosiveBarrel
extends StaticBody3D

const IMPACT_SCRIPT := preload("res://scripts/impact_effect.gd")

@export var hp: int = 1
@export var damage: int = 50
@export var radius: float = 9.0

var _exploded: bool = false
var _body_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("explosive_barrel")
	_build_visuals()


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = 2.1
	shape.radius = 0.675
	col.shape = shape
	col.position = Vector3(0, 1.05, 0)
	add_child(col)

	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.height = 2.1
	cyl.top_radius = 0.675
	cyl.bottom_radius = 0.675
	mesh.mesh = cyl
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.85, 0.25, 0.12)
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(1.0, 0.4, 0.1)
	_body_mat.emission_energy_multiplier = 0.6
	mesh.material_override = _body_mat
	mesh.position = Vector3(0, 1.05, 0)
	add_child(mesh)

	var stripe := MeshInstance3D.new()
	var s_mesh := CylinderMesh.new()
	s_mesh.height = 0.27
	s_mesh.top_radius = 0.69
	s_mesh.bottom_radius = 0.69
	stripe.mesh = s_mesh
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.95, 0.9, 0.2)
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(1.0, 0.95, 0.3)
	stripe_mat.emission_energy_multiplier = 0.8
	stripe.material_override = stripe_mat
	stripe.position = Vector3(0, 1.05, 0)
	add_child(stripe)


func take_damage(amount: int, _attacker: Node = null) -> void:
	if _exploded:
		return
	hp -= amount
	if hp <= 0:
		_explode()


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	var origin := global_position + Vector3(0, 1.05, 0)
	_spawn_blast_visual(origin)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(enemy):
			continue
		if enemy == self:
			continue
		if enemy.global_position.distance_to(origin) <= radius:
			if enemy.has_method("take_damage"):
				enemy.take_damage(damage)
	queue_free()


func _spawn_blast_visual(origin: Vector3) -> void:
	var fx := Node3D.new()
	fx.set_script(IMPACT_SCRIPT)
	get_parent().add_child(fx)
	fx.setup(origin, Color(1.0, 0.55, 0.15, 0.95), radius * 0.9)
