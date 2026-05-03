class_name Banner
extends StaticBody3D

const BANNER_COLOR := Color(1.0, 0.85, 0.30)

@export var radius: float = 12.0
@export var speed_mult: float = 1.20
@export var damage_mult: float = 1.25
@export var fire_rate_mult: float = 1.30

var _aura: Area3D
var _buffed: Dictionary = {}  # instance_id -> true (so we don't double-apply)


func _ready() -> void:
	add_to_group("banner")
	collision_layer = 1
	collision_mask = 0
	_build_visuals()
	_build_aura()


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.27
	shape.height = 3.9
	col.shape = shape
	col.position = Vector3(0, 1.95, 0)
	add_child(col)
	# Pole.
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.15
	pm.bottom_radius = 0.15
	pm.height = 3.9
	pole.mesh = pm
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.30, 0.22, 0.15)
	pole.material_override = pole_mat
	pole.position = Vector3(0, 1.95, 0)
	add_child(pole)
	# Flag (yellow).
	var flag := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(1.8, 1.2, 0.09)
	flag.mesh = fm
	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = BANNER_COLOR
	flag_mat.emission_enabled = true
	flag_mat.emission = BANNER_COLOR
	flag_mat.emission_energy_multiplier = 1.5
	flag.material_override = flag_mat
	flag.position = Vector3(0.9, 3.3, 0)
	add_child(flag)


func _build_aura() -> void:
	_aura = Area3D.new()
	_aura.collision_layer = 0
	_aura.monitoring = true
	_aura.monitorable = false
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	_aura.add_child(col)
	add_child(_aura)
	_aura.body_entered.connect(_on_body_entered)
	_aura.body_exited.connect(_on_body_exited)
	# Translucent yellow aura sphere.
	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.3, 0.10)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = BANNER_COLOR
	mat.emission_energy_multiplier = 0.4
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	_aura.add_child(mesh)


func _on_body_entered(body: Node) -> void:
	if body == null:
		return
	# Player, friendly enemies — anything on "our side". Hostile enemies are
	# excluded.
	var allied: bool = body.is_in_group("player") or body.is_in_group("friendly_enemy")
	if not allied:
		return
	if body.has_method("apply_banner_buff"):
		body.apply_banner_buff(speed_mult, damage_mult, fire_rate_mult)
		_buffed[body.get_instance_id()] = true


func _on_body_exited(body: Node) -> void:
	if body == null:
		return
	if not _buffed.has(body.get_instance_id()):
		return
	if body.has_method("clear_banner_buff"):
		body.clear_banner_buff(speed_mult, damage_mult, fire_rate_mult)
	_buffed.erase(body.get_instance_id())
