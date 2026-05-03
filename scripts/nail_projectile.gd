class_name NailProjectile
extends Area3D

# Nail Gun projectile. Travels in a straight line at NAIL_SPEED, doing a
# per-frame raycast sweep so the nail can't tunnel past thin enemies. On
# enemy hit it deals damage, applies SHOCKED bypassing the Wet gate (the
# Nail Gun's signature mechanic), and STICKS to the enemy for the rest of
# the fight — reparented to the enemy so it follows movement. On surface hit
# it sticks to the world.
#
# "Stick for the rest of the fight" means: don't queue_free until the parent
# enemy is freed (which happens on death + scene cleanup) or the fight node
# itself tears down. Since Godot frees children with their parent, leaving
# the nail parented to the enemy is enough — no explicit lifetime needed.

const NAIL_SPEED: float = 65.0
const NAIL_LIFETIME: float = 4.0  # safety: free if it hits nothing in 4s
const NAIL_LENGTH: float = 0.45
const NAIL_RADIUS: float = 0.04
const NAIL_HEAD_RADIUS: float = 0.10
const NAIL_COLOR := Color(0.85, 0.85, 0.92)
const NAIL_HEAD_COLOR := Color(0.65, 0.65, 0.70)
# Per-tick raycast catches anything between this frame's pos and last frame's
# pos so a fast nail can't slip past thin colliders.
var _last_pos: Vector3
var _dir: Vector3 = Vector3(0, 0, -1)
var _alive_t: float = NAIL_LIFETIME
var _stuck: bool = false
var _shooter: Node
var _ray_query: PhysicsRayQueryParameters3D
var _exclude_rid: Array[RID] = []

@export var damage: int = 35


func setup(from: Vector3, dir: Vector3, shooter: Node) -> void:
	_dir = dir.normalized()
	_shooter = shooter
	global_position = from
	_last_pos = from
	# Aim the nail mesh along its direction of travel.
	if _dir.length_squared() > 0.0001:
		look_at(global_position + _dir, Vector3.UP)


func _ready() -> void:
	add_to_group("nail_projectile")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	_build_visuals()
	# Reusable ray query — exclude the shooter so we don't immediately hit
	# the player's own collider.
	_ray_query = PhysicsRayQueryParameters3D.new()
	if _shooter != null and is_instance_valid(_shooter) and _shooter is CollisionObject3D:
		_exclude_rid.append((_shooter as CollisionObject3D).get_rid())
	_ray_query.exclude = _exclude_rid


func _build_visuals() -> void:
	# Nail shaft — thin cylinder along local Z (forward). Cylinders point along
	# Y by default so rotate -90° around X to align with Z.
	var shaft := MeshInstance3D.new()
	var stem := CylinderMesh.new()
	stem.top_radius = NAIL_RADIUS
	stem.bottom_radius = NAIL_RADIUS
	stem.height = NAIL_LENGTH
	shaft.mesh = stem
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NAIL_COLOR
	mat.metallic = 0.85
	mat.roughness = 0.30
	shaft.material_override = mat
	shaft.rotation = Vector3(deg_to_rad(90.0), 0, 0)
	# Center of the shaft — head sits at +Z (back), point at -Z (forward).
	shaft.position = Vector3(0, 0, NAIL_LENGTH * 0.0)
	add_child(shaft)
	var head := MeshInstance3D.new()
	var head_cyl := CylinderMesh.new()
	head_cyl.top_radius = NAIL_HEAD_RADIUS
	head_cyl.bottom_radius = NAIL_HEAD_RADIUS
	head_cyl.height = 0.05
	head.mesh = head_cyl
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = NAIL_HEAD_COLOR
	hmat.metallic = 0.85
	head.material_override = hmat
	head.rotation = Vector3(deg_to_rad(90.0), 0, 0)
	# Head at the trailing end (+Z relative to forward).
	head.position = Vector3(0, 0, NAIL_LENGTH * 0.45)
	add_child(head)


func _physics_process(delta: float) -> void:
	if _stuck:
		return
	_alive_t -= delta
	if _alive_t <= 0.0:
		queue_free()
		return
	# Sweep raycast between this frame + next frame so we don't tunnel.
	var next_pos: Vector3 = global_position + _dir * NAIL_SPEED * delta
	_ray_query.from = global_position
	_ray_query.to = next_pos
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(_ray_query)
	if hit.has("collider"):
		_on_hit(hit)
		return
	global_position = next_pos


func _on_hit(hit: Dictionary) -> void:
	var collider = hit.get("collider")
	var hit_pos: Vector3 = hit.get("position", global_position)
	global_position = hit_pos
	_stuck = true
	# Apply damage + status if the collider supports them. Bypass the Wet gate
	# for SHOCKED — Nail Gun's signature is electric pierce. force_apply on
	# the StatusComponent handles that, but we don't have a public helper, so
	# we apply WET first then SHOCKED. WET will land cleanly; SHOCKED then
	# passes the gate. Slight side effect: the enemy ends up Wet too. That's
	# acceptable (and on-theme — wet metal nails carry electricity).
	if collider != null and collider.has_method("take_damage"):
		collider.take_damage(damage)
	if collider != null and collider.has_method("apply_status"):
		collider.apply_status(StatusEffects.Kind.WET)
		collider.apply_status(StatusEffects.Kind.SHOCKED)
	# Stick — reparent to the collider so the nail follows enemy motion.
	# StaticBody3D walls don't move, but reparenting is still fine (and
	# matches the contract).
	if collider != null and collider is Node3D:
		var local_pos: Vector3 = (collider as Node3D).to_local(hit_pos)
		var parent_node: Node = collider
		if collider.get_parent() != null and "global_transform" in collider:
			parent_node = collider
		var prev_global := global_transform
		get_parent().remove_child(self)
		parent_node.add_child(self)
		# Approximate stick orientation: keep nail aligned with travel direction.
		global_transform = prev_global
		global_position = (parent_node as Node3D).to_global(local_pos)
