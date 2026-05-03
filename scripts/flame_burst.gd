class_name FlameBurst
extends Node3D

# A single ring shooting forward along the cone axis, expanding from a small
# muzzle ring up to the cone's far-edge radius before fading. Visualizes the
# cone shape so the player can read range + spread at a glance.

const FLAME_COLOR := Color(1.0, 0.50, 0.15)
const INITIAL_OUTER: float = 0.10
const INITIAL_INNER: float = 0.05


# Caller can override the ring color (e.g. Spray Paint passes its paint color)
# without forking the class. Default = the orange flame look used by the
# flamethrower / flame turret.
func setup(from: Vector3, direction: Vector3, range_m: float, cone_half_deg: float, lifetime: float = 0.20, override_color: Color = FLAME_COLOR) -> void:
	if direction.length_squared() < 0.0001 or range_m <= 0.0:
		queue_free()
		return
	var dir: Vector3 = direction.normalized()
	global_position = from
	var up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	look_at(from + dir, up)

	var torus := TorusMesh.new()
	torus.inner_radius = INITIAL_INNER
	torus.outer_radius = INITIAL_OUTER
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = torus
	# Default torus axis = local Y (ring lies in XZ). Rotate so axis = local Z
	# so the ring opens perpendicular to travel direction.
	mesh_inst.rotation = Vector3(deg_to_rad(90.0), 0, 0)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = override_color
	mat.emission_enabled = true
	mat.emission = override_color
	mat.emission_energy_multiplier = 4.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_inst.material_override = mat
	add_child(mesh_inst)

	# Cone radius at max range = range * tan(half_angle).
	var final_outer: float = range_m * tan(deg_to_rad(cone_half_deg))
	var final_inner: float = maxf(final_outer * 0.65, INITIAL_INNER)
	var end_pos: Vector3 = from + dir * range_m

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", end_pos, lifetime)
	tw.tween_property(torus, "outer_radius", final_outer, lifetime)
	tw.tween_property(torus, "inner_radius", final_inner, lifetime)
	var fade_color: Color = override_color
	fade_color.a = 0.0
	tw.tween_property(mat, "albedo_color", fade_color, lifetime)
	tw.tween_property(mat, "emission_energy_multiplier", 0.0, lifetime)
	tw.chain().tween_callback(queue_free)
