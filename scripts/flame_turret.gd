class_name FlameTurret
extends StaticBody3D

const FLAME_BURST_SCRIPT := preload("res://scripts/flame_burst.gd")
const DAMAGE_NUMBER_SCRIPT := preload("res://scripts/damage_number.gd")
const FLAME_COLOR := Color(1.00, 0.50, 0.15)
const FLAME_TIP_COLOR := Color(1.00, 0.85, 0.25)

# Higher damage than tesla coil per tick, but ticks fire only when an enemy is
# inside the cone — short range + spread keeps the area locked down rather than
# sniping the room.
@export var tick_interval: float = 0.2
@export var tick_damage: int = 12
@export var range_m: float = 7.5
@export var cone_half_deg: float = 30.0

var _timer: float = 0.0
var _slow_count: int = 0
var _orb_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("flame_turret")
	collision_layer = 1
	collision_mask = 0
	_build_visuals()


func apply_slow(delta_count: int) -> void:
	_slow_count = max(0, _slow_count + delta_count)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.525
	shape.height = 2.7
	col.shape = shape
	col.position = Vector3(0, 1.35, 0)
	add_child(col)
	# Squat steel base.
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.27
	base_mesh.bottom_radius = 0.51
	base_mesh.height = 1.8
	base.mesh = base_mesh
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.22, 0.18, 0.14)
	base_mat.metallic = 0.5
	base_mat.roughness = 0.5
	base.material_override = base_mat
	base.position = Vector3(0, 0.9, 0)
	add_child(base)
	# Glowing orange orb.
	var orb := MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.45
	orb_mesh.height = 0.90
	orb.mesh = orb_mesh
	_orb_mat = StandardMaterial3D.new()
	_orb_mat.albedo_color = FLAME_COLOR
	_orb_mat.emission_enabled = true
	_orb_mat.emission = FLAME_COLOR
	_orb_mat.emission_energy_multiplier = 4.0
	_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb.material_override = _orb_mat
	orb.position = Vector3(0, 2.25, 0)
	add_child(orb)


func _physics_process(delta: float) -> void:
	var slow: float = 0.25 if _slow_count > 0 else 1.0
	_timer -= delta * slow
	if _timer > 0.0:
		return
	_timer = tick_interval
	_burn_tick()


func _burn_tick() -> void:
	# Pick the closest hostile to set the cone direction; that target becomes
	# the apex axis. Then damage every hostile inside that cone.
	var anchor: Vector3 = global_position + Vector3(0, 2.25, 0)
	var primary := _closest_hostile(anchor, range_m)
	if primary == null:
		return
	var dir: Vector3 = (primary.global_position - anchor)
	dir.y = 0.0  # cone aims horizontally to avoid floor/ceiling weirdness
	if dir.length_squared() < 0.0001:
		return
	dir = dir.normalized()
	# Cone test via dot product: cos(half_angle) once outside the loop instead
	# of acos() per enemy via Vector3.angle_to.
	var cos_half: float = cos(deg_to_rad(cone_half_deg))
	var dmg: int = int(round(tick_damage * GameState.fire_damage_mult))
	for n in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(n):
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		var diff: Vector3 = n.global_position - anchor
		diff.y = 0.0
		var dist := diff.length()
		if dist > range_m or dist < 0.001:
			continue
		if dir.dot(diff / dist) < cos_half:
			continue
		if n.has_method("take_damage"):
			n.take_damage(dmg)
		_spawn_dmg_number(n.global_position, dmg)
	# One growing torus per tick along the cone axis — visualizes the cone and
	# reads as a "burst of fire" without spamming per-target tracers.
	_spawn_burst(anchor, dir)


func _closest_hostile(from: Vector3, max_range: float) -> Node3D:
	var best: Node3D = null
	var best_dist: float = INF
	for n in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(n):
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		var dist: float = from.distance_to(n.global_position)
		if dist <= max_range and dist < best_dist:
			best = n
			best_dist = dist
	return best


func _spawn_burst(from: Vector3, dir: Vector3) -> void:
	var burst := FLAME_BURST_SCRIPT.new()
	get_parent().add_child(burst)
	# Match tick_interval-ish lifetime so successive bursts don't overlap much.
	burst.setup(from, dir, range_m, cone_half_deg, tick_interval)


func _spawn_dmg_number(pos: Vector3, amount: int) -> void:
	var dn := Node3D.new()
	dn.set_script(DAMAGE_NUMBER_SCRIPT)
	get_parent().add_child(dn)
	dn.setup(amount, pos + Vector3(0, 1.6, 0), FLAME_TIP_COLOR)
