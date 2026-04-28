class_name TurretProjectile
extends Area3D

const IMPACT_SCRIPT := preload("res://scripts/impact_effect.gd")
const TRAIL_COLOR := Color(1.0, 0.25, 0.25)

@export var damage: int = 12
@export var speed: float = 30.0
@export var max_lifetime: float = 4.0

var velocity: Vector3 = Vector3.ZERO
var _slow_count: int = 0
var _life: float = 0.0
var _ignore: Node = null  # Source turret (do not damage shooter)
var _consumed: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_build_visuals()


func setup(from: Vector3, dir: Vector3, dmg: int, src: Node = null) -> void:
	global_position = from
	if dir.length_squared() > 0.0001:
		velocity = dir.normalized() * speed
	damage = dmg
	_ignore = src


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
	var step: Vector3 = velocity * delta * slow
	global_position += step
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
			body.take_damage(damage)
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
