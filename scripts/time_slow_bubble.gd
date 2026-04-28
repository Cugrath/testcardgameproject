class_name TimeSlowBubble
extends Area3D

@export var radius: float = 5.0


func _ready() -> void:
	add_to_group("time_slow_bubble")
	monitoring = true
	monitorable = true
	collision_layer = 0
	_build_visuals()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	# Projectiles are Area3D, not bodies — listen for those too.
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	add_child(col)

	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.7, 1.0, 0.18)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.4, 0.8, 1.0)
	mat.emission_energy_multiplier = 0.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	add_child(mesh)


func _on_body_entered(body: Node) -> void:
	if body != null and body.has_method("apply_slow"):
		body.apply_slow(1)


func _on_body_exited(body: Node) -> void:
	if body != null and body.has_method("apply_slow"):
		body.apply_slow(-1)


func _on_area_entered(area: Area3D) -> void:
	if area != null and area.has_method("apply_slow"):
		area.apply_slow(1)


func _on_area_exited(area: Area3D) -> void:
	if area != null and area.has_method("apply_slow"):
		area.apply_slow(-1)
