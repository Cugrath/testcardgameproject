class_name EnemyBat
extends Area3D

signal died

const DAMAGE_NUMBER_SCRIPT := preload("res://scripts/damage_number.gd")

@export var max_hp: int = 1
@export var speed: float = 6.0
@export var contact_damage: int = 7
@export var contact_radius: float = 1.2

var hp: int
var _player: Node3D
var _dead: bool = false
var _body_mat: StandardMaterial3D


func _ready() -> void:
	hp = max_hp
	add_to_group("enemy")
	monitoring = true
	monitorable = true
	_build_visuals()
	body_entered.connect(_on_body_entered)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.4
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	mesh.mesh = sphere
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.08, 0.04, 0.06)
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(0.95, 0.15, 0.15)
	_body_mat.emission_energy_multiplier = 1.4
	mesh.material_override = _body_mat
	add_child(mesh)
	# Two small eyes for character.
	for sx in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var ems := SphereMesh.new()
		ems.radius = 0.07
		ems.height = 0.14
		eye.mesh = ems
		var em := StandardMaterial3D.new()
		em.albedo_color = Color(1.0, 0.8, 0.2)
		em.emission_enabled = true
		em.emission = Color(1.0, 0.85, 0.3)
		em.emission_energy_multiplier = 3.0
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		eye.material_override = em
		eye.position = Vector3(sx * 0.13, 0.06, -0.27)
		add_child(eye)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
	var target: Vector3 = _player.global_position
	var diff := target - global_position
	var dist := diff.length()
	if dist <= contact_radius:
		_kamikaze()
		return
	var step: float = speed * delta
	if step >= dist:
		global_position = target
	else:
		global_position += diff / dist * step


func _kamikaze() -> void:
	if _dead or _player == null or not is_instance_valid(_player):
		return
	if _player.has_method("take_damage"):
		_player.take_damage(contact_damage, global_position)
	_die()


func _on_body_entered(body: Node) -> void:
	if _dead:
		return
	if body.is_in_group("player"):
		_kamikaze()


func take_damage(amount: int) -> void:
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
	hp = 0
	died.emit()
	queue_free()


func _spawn_damage_number(amount: int) -> void:
	var dn := Node3D.new()
	dn.set_script(DAMAGE_NUMBER_SCRIPT)
	get_parent().add_child(dn)
	dn.setup(amount, global_position + Vector3(0, 0.7, 0), Color(1.0, 0.7, 0.3))
