class_name BossMissile
extends Area3D

# Tightly-homing slow-ish missile launched in swarms during the boss's phase 1.
# The strong turn rate means standing still is fatal; dashing or breaking line
# of sight is how you survive a swarm.

const IMPACT_SCRIPT := preload("res://scripts/impact_effect.gd")
const TRAIL_COLOR := Color(1.0, 0.55, 0.20)
const HOMING_TURN_RATE_RAD: float = 2.6
const HOMING_TARGET_HEAD_OFFSET: float = 1.0  # fallback if target lacks aim_height

@export var damage: int = 8
@export var speed: float = 16.0
@export var max_lifetime: float = 4.5

var velocity: Vector3 = Vector3.ZERO
var _life: float = 0.0
var _ignore: Node = null  # boss source — don't damage shooter
var _consumed: bool = false
var _homing_target: Node3D = null
var _query: PhysicsRayQueryParameters3D
var _exclude_rids: Array[RID] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	if _query == null:
		_query = PhysicsRayQueryParameters3D.new()
		_query.collide_with_areas = false
		_query.collide_with_bodies = true
		_query.exclude = _exclude_rids
	_build_visuals()


func setup(from: Vector3, dir: Vector3, dmg: int, src: Node = null, target: Node3D = null) -> void:
	global_position = from
	if dir.length_squared() > 0.0001:
		velocity = dir.normalized() * speed
	damage = dmg
	_ignore = src
	_homing_target = target
	_exclude_rids.clear()
	if _ignore != null and _ignore is CollisionObject3D:
		_exclude_rids.append((_ignore as CollisionObject3D).get_rid())
	if _query != null:
		_query.exclude = _exclude_rids


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.20
	col.shape = shape
	add_child(col)
	# Glowing tip.
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.20
	sphere.height = 0.40
	head.mesh = sphere
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = TRAIL_COLOR
	head_mat.emission_enabled = true
	head_mat.emission = TRAIL_COLOR
	head_mat.emission_energy_multiplier = 4.0
	head_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	head.material_override = head_mat
	add_child(head)
	# Stubby trail tail behind the head — purely cosmetic.
	var tail := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 0.12
	cyl.height = 0.5
	tail.mesh = cyl
	tail.material_override = head_mat
	tail.rotation = Vector3(deg_to_rad(90.0), 0, 0)
	tail.position = Vector3(0, 0, 0.30)
	add_child(tail)


func _physics_process(delta: float) -> void:
	if _consumed:
		return
	# Bend velocity toward the target (player). Stronger turn rate than turret
	# bullets because these are explicit homing missiles.
	if _homing_target != null and is_instance_valid(_homing_target):
		var aim_off: float = HOMING_TARGET_HEAD_OFFSET
		if _homing_target.has_method("aim_height"):
			aim_off = _homing_target.aim_height()
		var to_target: Vector3 = (_homing_target.global_position + Vector3(0, aim_off, 0)) - global_position
		var spd: float = velocity.length()
		if to_target.length_squared() > 0.0001 and spd > 0.0001:
			var desired: Vector3 = to_target.normalized()
			var current: Vector3 = velocity / spd
			var d: float = clampf(current.dot(desired), -1.0, 1.0)
			var angle: float = acos(d)
			var max_step: float = HOMING_TURN_RATE_RAD * delta
			if angle > 0.0001:
				var t: float = 1.0 if angle <= max_step else (max_step / angle)
				velocity = current.slerp(desired, t).normalized() * spd

	# Orient the missile so its local -Z aligns with velocity. The tail mesh
	# sits at +Z in local space, so this naturally puts the trail behind the
	# direction of travel and keeps it tracking through homing arcs.
	var spd_sq: float = velocity.length_squared()
	if spd_sq > 0.0001:
		var fwd: Vector3 = velocity / sqrt(spd_sq)
		var up: Vector3 = Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
		look_at(global_position + fwd, up)

	# Sweep raycast each frame to avoid tunneling through walls/floor.
	var step: Vector3 = velocity * delta
	var from := global_position
	var to: Vector3 = from + step
	_query.from = from
	_query.to = to
	var hit := get_world_3d().direct_space_state.intersect_ray(_query)
	if hit and hit.has("collider"):
		var c = hit.collider
		var hit_pos: Vector3 = hit.position
		global_position = hit_pos
		if c != null and c.has_method("take_damage") and c != _ignore:
			if c.is_in_group("player"):
				c.take_damage(damage, hit_pos)
			else:
				c.take_damage(damage, _ignore)
		_spawn_impact()
		_consumed = true
		queue_free()
		return
	global_position = to
	_life += delta
	if _life >= max_lifetime:
		_consumed = true
		queue_free()


func _on_body_entered(body: Node) -> void:
	if _consumed:
		return
	if body == _ignore or body == self:
		return
	if body.has_method("take_damage"):
		if body.is_in_group("player"):
			body.take_damage(damage, global_position)
		else:
			body.take_damage(damage, _ignore)
	_spawn_impact()
	_consumed = true
	queue_free()


func _spawn_impact() -> void:
	var fx := Node3D.new()
	fx.set_script(IMPACT_SCRIPT)
	get_parent().add_child(fx)
	fx.setup(global_position, Color(1.0, 0.5, 0.2, 0.9))
