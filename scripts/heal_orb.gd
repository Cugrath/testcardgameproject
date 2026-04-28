class_name HealOrb
extends Area3D

const ORB_COLOR := Color(0.30, 1.0, 0.50)

@export var heal_amount: int = 25
@export var seek_speed: float = 14.0
@export var max_lifetime: float = 8.0

var _target: Node3D
var _life: float = 0.0
var _consumed: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	_build_visuals()


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.40
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.40
	sphere.height = 0.80
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ORB_COLOR
	mat.emission_enabled = true
	mat.emission = ORB_COLOR
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	add_child(mesh)


func set_target(t: Node3D) -> void:
	_target = t


func _physics_process(delta: float) -> void:
	if _consumed:
		return
	_life += delta
	if _life >= max_lifetime:
		_consumed = true
		queue_free()
		return
	if _target == null or not is_instance_valid(_target):
		return
	var to_target := _target.global_position + Vector3(0, 1.0, 0) - global_position
	if to_target.length_squared() < 0.001:
		return
	var dir := to_target.normalized()
	global_position += dir * seek_speed * delta


func _on_body_entered(body: Node) -> void:
	if _consumed:
		return
	if body == null or not body.is_in_group("player"):
		return
	if body.has_method("heal"):
		body.heal(heal_amount)
	_consumed = true
	queue_free()
