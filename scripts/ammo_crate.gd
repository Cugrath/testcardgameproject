class_name AmmoCrate
extends Area3D

const TYPE_RIFLE: int = 0
const TYPE_SHOTGUN: int = 1
const TYPE_BOTH: int = 2

@export var crate_type: int = TYPE_RIFLE
@export var rifle_amount: int = 12
@export var shotgun_amount: int = 4
@export var both_rifle_amount: int = 6
@export var both_shotgun_amount: int = 2

var _consumed: bool = false


func _ready() -> void:
	monitoring = true
	monitorable = true
	_build_visuals()
	body_entered.connect(_on_body_entered)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.05, 1.05, 1.05)
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.05, 1.05, 1.05)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _color_for_type()
	mat.emission_enabled = true
	mat.emission = _color_for_type()
	mat.emission_energy_multiplier = 0.6
	mesh.material_override = mat
	add_child(mesh)


func _color_for_type() -> Color:
	match crate_type:
		TYPE_SHOTGUN: return Color(0.95, 0.25, 0.20)
		TYPE_BOTH: return Color(1.0, 0.55, 0.10)
		_: return Color(1.0, 0.85, 0.20)


func _on_body_entered(body: Node) -> void:
	if _consumed:
		return
	if not body.is_in_group("player"):
		return
	if not body.has_method("add_ammo"):
		return
	_consumed = true
	match crate_type:
		TYPE_RIFLE:
			body.add_ammo(rifle_amount, 0)
		TYPE_SHOTGUN:
			body.add_ammo(0, shotgun_amount)
		TYPE_BOTH:
			body.add_ammo(both_rifle_amount, both_shotgun_amount)
	queue_free()
