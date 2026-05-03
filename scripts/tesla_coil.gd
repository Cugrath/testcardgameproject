class_name TeslaCoil
extends StaticBody3D

const TRACER_SCRIPT := preload("res://scripts/tracer.gd")
const DAMAGE_NUMBER_SCRIPT := preload("res://scripts/damage_number.gd")
const ZAP_COLOR := Color(0.55, 0.85, 1.0)

@export var zap_interval: float = 1.0
@export var zap_damage: int = 25
@export var zap_range: float = 18.0
@export var chain_range: float = 9.0
@export var chains: bool = false  # Set true on the upgraded variant.

var _timer: float = 0.0
var _slow_count: int = 0


func _ready() -> void:
	add_to_group("tesla_coil")
	collision_layer = 1
	collision_mask = 0
	_build_visuals()


func apply_slow(delta_count: int) -> void:
	_slow_count = max(0, _slow_count + delta_count)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.525
	shape.height = 3.6
	col.shape = shape
	col.position = Vector3(0, 1.8, 0)
	add_child(col)
	# Base pillar (dark steel).
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.30
	base_mesh.bottom_radius = 0.48
	base_mesh.height = 2.4
	base.mesh = base_mesh
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.20, 0.22, 0.28)
	base_mat.metallic = 0.6
	base_mat.roughness = 0.4
	base.material_override = base_mat
	base.position = Vector3(0, 1.2, 0)
	add_child(base)
	# Glowing cyan orb on top.
	var orb := MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.48
	orb_mesh.height = 0.96
	orb.mesh = orb_mesh
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = ZAP_COLOR
	orb_mat.emission_enabled = true
	orb_mat.emission = ZAP_COLOR
	orb_mat.emission_energy_multiplier = 4.0
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb.material_override = orb_mat
	orb.position = Vector3(0, 2.85, 0)
	add_child(orb)


func _physics_process(delta: float) -> void:
	var slow: float = 0.25 if _slow_count > 0 else 1.0
	_timer -= delta * slow
	if _timer > 0.0:
		return
	_timer = zap_interval
	_attempt_zap()


func _attempt_zap() -> void:
	var first := _pick_target(global_position, null)
	if first == null:
		return
	_zap(global_position + Vector3(0, 2.85, 0), first)
	if chains:
		var second := _pick_target(first.global_position, first)
		if second != null and first.global_position.distance_to(second.global_position) <= chain_range:
			_zap(first.global_position + Vector3(0, 1.0, 0), second)


func _pick_target(from: Vector3, exclude: Node) -> Node3D:
	var best: Node3D = null
	var best_dist: float = INF
	for n in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(n) or n == exclude:
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		var dist: float = from.distance_to(n.global_position)
		var range_check: float = chain_range if exclude != null else zap_range
		if dist <= range_check and dist < best_dist:
			best = n
			best_dist = dist
	return best


func _zap(from: Vector3, target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		return
	var to: Vector3 = target.global_position + Vector3(0, 1.0, 0)
	var tracer := Node3D.new()
	tracer.set_script(TRACER_SCRIPT)
	get_parent().add_child(tracer)
	tracer.setup(from, to, ZAP_COLOR, 0.10, 0.15, 5.0)
	if target.has_method("take_damage"):
		var dmg: int = int(round(zap_damage * GameState.electric_damage_mult))
		target.take_damage(dmg)
		_spawn_dmg_number(target.global_position, dmg)


func _spawn_dmg_number(pos: Vector3, amount: int) -> void:
	var dn := Node3D.new()
	dn.set_script(DAMAGE_NUMBER_SCRIPT)
	get_parent().add_child(dn)
	dn.setup(amount, pos + Vector3(0, 1.6, 0), ZAP_COLOR)
