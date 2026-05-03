class_name Sprinkler
extends Node3D

# Construction-school jump pad upgrade. Acts as a regular jump pad and
# additionally pulses water on a tick — Wets nearby hostile enemies (apply
# WET status) and waters nearby Plant entities (calls apply_water on each).
# A small expanding ring particle gives visual feedback per pulse.

const PULSE_INTERVAL: float = 1.5
const PULSE_RADIUS: float = 9.0
const RING_LIFETIME: float = 0.6

const JUMP_PAD_SCENE := preload("res://scenes/jump_pad.tscn")

var _pulse_timer: float = 0.0


func setup() -> void:
	_build_visuals()
	_build_jump_pad()


func _build_visuals() -> void:
	# Sprinkler head — short stem + horizontal bar.
	var stem := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.15
	sm.bottom_radius = 0.15
	sm.height = 1.2
	stem.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.40, 0.55, 0.70)
	mat.metallic = 0.5
	stem.material_override = mat
	stem.position = Vector3(0, 0.6, 0)
	add_child(stem)
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.8, 0.15, 0.15)
	bar.mesh = bm
	bar.material_override = mat
	bar.position = Vector3(0, 1.275, 0)
	add_child(bar)


func _build_jump_pad() -> void:
	var jp = JUMP_PAD_SCENE.instantiate()
	jp.position = Vector3(0, 0, 0)
	# Hide the default cyan ring — collision still works, the sprinkler has
	# its own stem/bar visuals.
	var mesh_node := jp.get_node_or_null("Mesh")
	if mesh_node is MeshInstance3D:
		(mesh_node as MeshInstance3D).visible = false
	add_child(jp)


func _process(delta: float) -> void:
	_pulse_timer -= delta
	if _pulse_timer > 0.0:
		return
	_pulse_timer = PULSE_INTERVAL
	_emit_pulse()


func _emit_pulse() -> void:
	var origin: Vector3 = global_position
	for h in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(h) or not (h is Node3D):
			continue
		if h.has_method("is_dead") and h.is_dead():
			continue
		var d: float = origin.distance_to((h as Node3D).global_position)
		if d <= PULSE_RADIUS and h.has_method("apply_status"):
			h.apply_status(StatusEffects.Kind.WET)
	for plant in get_tree().get_nodes_in_group("plant"):
		if not is_instance_valid(plant) or not (plant is Node3D):
			continue
		var d: float = origin.distance_to((plant as Node3D).global_position)
		if d <= PULSE_RADIUS and plant.has_method("apply_water"):
			plant.apply_water()
	_spawn_ring_visual()


func _spawn_ring_visual() -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.30
	torus.outer_radius = 0.40
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.40, 0.75, 1.00, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.40, 0.75, 1.00)
	mat.emission_energy_multiplier = 2.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.position = Vector3(0, 0.2, 0)
	add_child(ring)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * (PULSE_RADIUS / 0.4), RING_LIFETIME)
	var fade := mat.albedo_color
	fade.a = 0.0
	tw.tween_property(mat, "albedo_color", fade, RING_LIFETIME)
	tw.chain().tween_callback(ring.queue_free)
