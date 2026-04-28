class_name GrenadeProjectile
extends RigidBody3D

const IMPACT_SCRIPT := preload("res://scripts/impact_effect.gd")
const GRENADE_COLOR := Color(0.45, 0.55, 0.30)

@export var damage: int = 60
@export var blast_radius: float = 5.0
@export var fuse_time: float = 1.6
# Brief armed delay so we don't detonate on whatever's right at the muzzle
# (the grenade has a non-zero collider radius and the player capsule's edge
# is right next to the spawn point even with the forward offset).
const ARM_DELAY: float = 0.05

var _exploded: bool = false
var _armed: bool = false


func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	gravity_scale = 1.0
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_contact)
	_build_visuals()
	# Arm after a short delay so contact reports during launch are ignored.
	get_tree().create_timer(ARM_DELAY).timeout.connect(_arm)
	# Detonate after fuse time even if it never hits anything.
	var t := get_tree().create_timer(fuse_time)
	t.timeout.connect(_explode)


func ignore_collisions_with(node: Node) -> void:
	# Tell the physics engine to never report contacts with this body. Used
	# to make sure the grenade doesn't detonate on the player's capsule the
	# moment it spawns.
	if node is CollisionObject3D:
		add_collision_exception_with(node)


func _arm() -> void:
	_armed = true


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.20
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.20
	sphere.height = 0.40
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GRENADE_COLOR
	mat.metallic = 0.4
	mat.roughness = 0.5
	mat.emission_enabled = true
	mat.emission = Color(0.20, 0.30, 0.10)
	mat.emission_energy_multiplier = 0.6
	mesh.material_override = mat
	add_child(mesh)


func _on_contact(_body: Node) -> void:
	# Detonate on first solid contact, but only after we're armed — otherwise
	# the launcher itself causes an immediate detonation at the muzzle.
	if _exploded or not _armed:
		return
	_explode()


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	var origin := global_position
	# Damage every enemy-group node in radius.
	for n in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(n):
			continue
		var dist: float = origin.distance_to(n.global_position)
		if dist <= blast_radius and n.has_method("take_damage"):
			n.take_damage(damage)
	# Visible blast.
	var fx := Node3D.new()
	fx.set_script(IMPACT_SCRIPT)
	get_parent().add_child(fx)
	fx.setup(origin, Color(1.0, 0.55, 0.2, 0.9), blast_radius * 0.6)
	queue_free()
