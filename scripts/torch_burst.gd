class_name TorchBurst
extends Node3D

# Single ring shooting forward along the aim axis at constant size, much
# faster + further than FlameBurst. Used by the Blow Torch weapon to render
# its long-range hot beam. Damage + status are applied separately at fire
# time (hitscan); this class is purely visual.
#
# Tunables at the top so the Blow Torch beam look can be adjusted without
# touching player_controller.

const TORCH_COLOR := Color(1.0, 0.55, 0.20)
const RING_OUTER: float = 0.32
const RING_INNER: float = 0.20


func setup(from: Vector3, direction: Vector3, range_m: float, lifetime: float) -> void:
	if direction.length_squared() < 0.0001 or range_m <= 0.0:
		queue_free()
		return
	var dir: Vector3 = direction.normalized()
	global_position = from
	var up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	look_at(from + dir, up)

	var torus := TorusMesh.new()
	torus.inner_radius = RING_INNER
	torus.outer_radius = RING_OUTER
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = torus
	# Torus's default axis is local +Y; rotate so the ring opens perpendicular
	# to the direction of travel (axis = local +Z).
	mesh_inst.rotation = Vector3(deg_to_rad(90.0), 0, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TORCH_COLOR
	mat.emission_enabled = true
	mat.emission = TORCH_COLOR
	mat.emission_energy_multiplier = 5.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_inst.material_override = mat
	add_child(mesh_inst)

	var end_pos: Vector3 = from + dir * range_m
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", end_pos, lifetime)
	# Fade out toward the end of travel so the trail doesn't pile up.
	var fade_color: Color = TORCH_COLOR
	fade_color.a = 0.0
	tw.tween_property(mat, "albedo_color", fade_color, lifetime)
	tw.tween_property(mat, "emission_energy_multiplier", 0.0, lifetime)
	tw.chain().tween_callback(queue_free)
