class_name WaterProjectile
extends Area3D

# Watering Can droplet. Travels under gravity at WATER_SPEED initial velocity,
# arcs down, applies WET on enemy hit, also waters any plant in WATER_RADIUS
# of its impact point. Per-frame raycast sweep prevents tunneling at high
# velocity. Self-frees on impact or after WATER_LIFETIME.
#
# Tunables live at the top of the class so the Watering Can balance can be
# nudged without touching anything else.

const WATER_SPEED: float = 22.0
const WATER_GRAVITY: float = 28.0
const WATER_LIFETIME: float = 1.4
const WATER_DROP_RADIUS: float = 0.14
const WATER_RADIUS: float = 1.4   # plant-water + splash radius on impact
const WATER_COLOR := Color(0.40, 0.75, 1.00)

var _velocity: Vector3 = Vector3.ZERO
var _alive_t: float = WATER_LIFETIME
var _stopped: bool = false
var _shooter: Node
var _ray_query: PhysicsRayQueryParameters3D
var _exclude_rid: Array[RID] = []

@export var damage: int = 3


func setup(from: Vector3, dir: Vector3, shooter: Node, speed: float = WATER_SPEED, dmg: int = 3) -> void:
	_velocity = dir.normalized() * speed
	_shooter = shooter
	damage = dmg
	global_position = from


func _ready() -> void:
	add_to_group("water_projectile")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	_build_visuals()
	_ray_query = PhysicsRayQueryParameters3D.new()
	if _shooter != null and is_instance_valid(_shooter) and _shooter is CollisionObject3D:
		_exclude_rid.append((_shooter as CollisionObject3D).get_rid())
	_ray_query.exclude = _exclude_rid


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = WATER_DROP_RADIUS
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = WATER_DROP_RADIUS
	sphere.height = WATER_DROP_RADIUS * 2.0
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = WATER_COLOR
	mat.emission_enabled = true
	mat.emission = WATER_COLOR
	mat.emission_energy_multiplier = 2.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	add_child(mesh)


func _physics_process(delta: float) -> void:
	if _stopped:
		return
	_alive_t -= delta
	if _alive_t <= 0.0:
		queue_free()
		return
	# Apply gravity, then sweep raycast between this frame + next so a fast
	# droplet can't tunnel past thin colliders.
	_velocity.y -= WATER_GRAVITY * delta
	var next_pos: Vector3 = global_position + _velocity * delta
	_ray_query.from = global_position
	_ray_query.to = next_pos
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(_ray_query)
	if hit.has("collider"):
		_on_hit(hit)
		return
	global_position = next_pos


func _on_hit(hit: Dictionary) -> void:
	_stopped = true
	var collider = hit.get("collider")
	var hit_pos: Vector3 = hit.get("position", global_position)
	global_position = hit_pos
	# Damage + WET to direct hit if it's an enemy.
	if collider != null:
		if collider.has_method("take_damage"):
			collider.take_damage(damage)
		if collider.has_method("apply_status"):
			collider.apply_status(StatusEffects.Kind.WET)
	# Splash: water any plant within WATER_RADIUS of the impact, even if the
	# droplet hit the floor instead of the plant directly. Keeps the watering-
	# can "spray over the garden" feel.
	for plant in get_tree().get_nodes_in_group("plant"):
		if not is_instance_valid(plant):
			continue
		if hit_pos.distance_to((plant as Node3D).global_position) <= WATER_RADIUS:
			if plant.has_method("apply_water"):
				plant.apply_water()
	queue_free()
