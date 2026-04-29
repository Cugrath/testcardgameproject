class_name TurretProjectile
extends Area3D

const IMPACT_SCRIPT := preload("res://scripts/impact_effect.gd")
const TRAIL_COLOR := Color(1.0, 0.25, 0.25)

@export var damage: int = 12
@export var speed: float = 65.0
@export var max_lifetime: float = 2.5

# Homing: the projectile bends its velocity toward the target each frame at this
# max angular rate. Tuned so a strafing/walking player gets hit reliably; a dash
# at typical range still helps but isn't a guaranteed escape — breaking line of
# sight is the reliable counter.
const HOMING_TURN_RATE_RAD: float = 1.3
const HOMING_TARGET_HEAD_OFFSET: float = 1.5

var velocity: Vector3 = Vector3.ZERO
var _slow_count: int = 0
var _life: float = 0.0
var _ignore: Node = null  # Source turret (do not damage shooter)
var _consumed: bool = false
var _homing_target: Node3D = null
# Reused across the lifetime of the projectile — avoids allocating a fresh
# PhysicsRayQueryParameters3D each physics frame.
var _query: PhysicsRayQueryParameters3D
var _exclude_rids: Array[RID] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	# Defensive init — setup() will overwrite exclude once _ignore is known, but
	# this keeps _physics_process safe if setup() is somehow skipped.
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
	_query = PhysicsRayQueryParameters3D.new()
	_query.collide_with_areas = false
	_query.collide_with_bodies = true
	_exclude_rids.clear()
	if _ignore != null and _ignore is CollisionObject3D:
		_exclude_rids.append((_ignore as CollisionObject3D).get_rid())
	_query.exclude = _exclude_rids


func apply_slow(delta_count: int) -> void:
	_slow_count = max(0, _slow_count + delta_count)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.22
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TRAIL_COLOR
	mat.emission_enabled = true
	mat.emission = TRAIL_COLOR
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	add_child(mesh)


func _physics_process(delta: float) -> void:
	if _consumed:
		return
	var slow: float = 0.25 if _slow_count > 0 else 1.0
	# Bend velocity toward the target at HOMING_TURN_RATE_RAD before stepping.
	# Slow-bubble compresses the turn rate too so the time-bubble still slows
	# tracking visibly.
	if _homing_target != null and is_instance_valid(_homing_target):
		var aim_off: float = HOMING_TARGET_HEAD_OFFSET
		if _homing_target.has_method("aim_height"):
			aim_off = _homing_target.aim_height()
		var to_target: Vector3 = (_homing_target.global_position + Vector3(0, aim_off, 0)) - global_position
		var spd: float = velocity.length()
		if to_target.length_squared() > 0.0001 and spd > 0.0001:
			var desired_dir: Vector3 = to_target.normalized()
			var current_dir: Vector3 = velocity / spd
			var d: float = clampf(current_dir.dot(desired_dir), -1.0, 1.0)
			var angle: float = acos(d)
			var max_step: float = HOMING_TURN_RATE_RAD * delta * slow
			if angle > 0.0001:
				var t: float = 1.0 if angle <= max_step else (max_step / angle)
				velocity = current_dir.slerp(desired_dir, t).normalized() * spd
	var step: Vector3 = velocity * delta * slow
	# Sweep a raycast from current → next so high-speed shots don't tunnel
	# through walls/floors. body_entered alone misses collisions when the per-
	# frame step exceeds the wall thickness.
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
				# Pass source turret as attacker so the receiver's aggro can flip.
				c.take_damage(damage, _ignore)
		_spawn_impact()
		_consumed = true
		queue_free()
		return
	global_position = to
	_life += delta * slow
	if _life >= max_lifetime:
		_die_silent()


func _on_body_entered(body: Node) -> void:
	if _consumed:
		return
	if body == _ignore or body == self:
		return
	# Friendly turrets shouldn't damage their own side; we don't tag the
	# projectile with allegiance yet, so just check player + decoy + group.
	if body.has_method("take_damage"):
		if body.is_in_group("player"):
			body.take_damage(damage, global_position)
		else:
			body.take_damage(damage, _ignore)
	_spawn_impact()
	_consumed = true
	queue_free()


func _on_area_entered(area: Area3D) -> void:
	# Projectiles pass through other Area3Ds (decoy aggro, time bubble, etc.)
	# unless that area exposes take_damage.
	if _consumed:
		return
	if area == _ignore:
		return
	if area.has_method("take_damage"):
		area.take_damage(damage)
		_spawn_impact()
		_consumed = true
		queue_free()


func _spawn_impact() -> void:
	var fx := Node3D.new()
	fx.set_script(IMPACT_SCRIPT)
	get_parent().add_child(fx)
	fx.setup(global_position, Color(1.0, 0.4, 0.3, 0.9))


func _die_silent() -> void:
	_consumed = true
	queue_free()
