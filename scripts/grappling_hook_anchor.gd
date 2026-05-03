class_name GrapplingHookAnchor
extends StaticBody3D

var _label: Label3D
var _hook_mat: StandardMaterial3D
var _highlighted: bool = false


func _ready() -> void:
	add_to_group("grapple_anchor")
	_build_visuals()


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 3.0
	col.shape = shape
	add_child(col)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.825
	torus.outer_radius = 1.275
	ring.mesh = torus
	ring.rotation = Vector3(PI / 2.0, 0, 0)
	_hook_mat = StandardMaterial3D.new()
	_hook_mat.albedo_color = Color(0.4, 0.85, 1.0)
	_hook_mat.emission_enabled = true
	_hook_mat.emission = Color(0.5, 0.95, 1.0)
	_hook_mat.emission_energy_multiplier = 1.6
	_hook_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = _hook_mat
	add_child(ring)

	_label = Label3D.new()
	_label.text = "[Q]"
	_label.font_size = 64
	_label.outline_size = 12
	_label.modulate = Color(1.0, 1.0, 1.0)
	_label.outline_modulate = Color(0, 0, 0, 1)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.0015
	_label.position = Vector3(0, 1.35, 0)
	_label.visible = false
	add_child(_label)


func set_highlighted(value: bool) -> void:
	if _highlighted == value:
		return
	_highlighted = value
	if _label != null:
		_label.visible = value
	if _hook_mat != null:
		_hook_mat.emission_energy_multiplier = 3.0 if value else 1.6
