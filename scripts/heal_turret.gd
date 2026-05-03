class_name HealTurret
extends StaticBody3D

const HEAL_ORB_SCRIPT := preload("res://scripts/heal_orb.gd")

@export var fire_interval: float = 6.0
@export var heal_amount: int = 25

var _timer: float = 0.0
var _slow_count: int = 0
var _player: Node3D


func _ready() -> void:
	add_to_group("heal_turret")
	collision_layer = 1
	collision_mask = 0
	_timer = 1.0  # short start delay so it doesn't fire instantly
	_build_visuals()


func apply_slow(delta_count: int) -> void:
	_slow_count = max(0, _slow_count + delta_count)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.5, 2.1, 1.5)
	col.shape = shape
	col.position = Vector3(0, 1.05, 0)
	add_child(col)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.5, 2.1, 1.5)
	body.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.85, 0.95, 0.85)
	bmat.metallic = 0.2
	bmat.roughness = 0.5
	body.material_override = bmat
	body.position = Vector3(0, 1.05, 0)
	add_child(body)
	# Cross emblem on top so it visually reads as a healer.
	var cross_mat := StandardMaterial3D.new()
	cross_mat.albedo_color = Color(0.20, 0.95, 0.45)
	cross_mat.emission_enabled = true
	cross_mat.emission = Color(0.20, 0.95, 0.45)
	cross_mat.emission_energy_multiplier = 3.0
	cross_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for sz in [Vector3(0.9, 0.18, 0.27), Vector3(0.27, 0.18, 0.9)]:
		var bar := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = sz
		bar.mesh = bm2
		bar.material_override = cross_mat
		bar.position = Vector3(0, 2.175, 0)
		add_child(bar)


func _physics_process(delta: float) -> void:
	var slow: float = 0.25 if _slow_count > 0 else 1.0
	_timer -= delta * slow
	if _timer > 0.0:
		return
	_timer = fire_interval
	_fire_orb()


func _fire_orb() -> void:
	# Cache player ref — get_first_node_in_group walks the SceneTree group
	# list, so we look it up once and reuse across the fight.
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _player == null:
		return
	var orb = HEAL_ORB_SCRIPT.new()
	orb.heal_amount = heal_amount
	get_parent().add_child(orb)
	orb.global_position = global_position + Vector3(0, 2.4, 0)
	orb.set_target(_player)
