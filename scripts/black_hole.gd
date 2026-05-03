class_name BlackHole
extends Area3D

const HOLE_COLOR := Color(0.55, 0.30, 0.95)

@export var radius: float = 9.0
@export var pull_strength: float = 27.0  # m/s at edge; falls off near center

# Pull math runs at half physics rate (30 Hz). Imperceptible at this strength
# and halves the per-frame cost when several enemies are inside.
const PULL_INTERVAL: float = 1.0 / 30.0
var _pull_accum: float = 0.0


func _ready() -> void:
	add_to_group("black_hole")
	collision_layer = 0
	monitoring = true
	monitorable = false
	_build_visuals()


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	add_child(col)
	# Translucent purple sphere so the AoE reads.
	var sphere_mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sphere_mesh.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.55, 0.30, 0.95, 0.18)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.emission_enabled = true
	smat.emission = HOLE_COLOR
	smat.emission_energy_multiplier = 0.6
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sphere_mesh.material_override = smat
	add_child(sphere_mesh)
	# Bright dense core.
	var core := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.9
	core_mesh.height = 1.8
	core.mesh = core_mesh
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.12, 0.04, 0.20)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.85, 0.45, 1.0)
	core_mat.emission_energy_multiplier = 5.0
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.material_override = core_mat
	add_child(core)


func _physics_process(delta: float) -> void:
	# Throttle: only update every PULL_INTERVAL seconds. The pull step uses
	# the accumulated dt so the resulting motion is identical to running each
	# tick — it just batches the property writes / vector math.
	_pull_accum += delta
	if _pull_accum < PULL_INTERVAL:
		return
	var step_dt: float = _pull_accum
	_pull_accum = 0.0
	for body in get_overlapping_bodies():
		if body == null or not is_instance_valid(body):
			continue
		# Don't pull the player or friendly stuff.
		if body.is_in_group("player") or body.is_in_group("friendly_enemy") or body.is_in_group("decoy"):
			continue
		if not body.is_in_group("hostile_enemy"):
			continue
		var to_center: Vector3 = global_position - body.global_position
		var dist: float = to_center.length()
		if dist < 0.001:
			continue
		var falloff: float = clampf(dist / radius, 0.0, 1.0)  # 0 at center, 1 at edge
		var step_speed: float = pull_strength * falloff
		var pull := to_center.normalized() * step_speed * step_dt
		# Apply differently based on body kind: floating-mode bats use velocity,
		# other CharacterBody3Ds nudge their position so the navmesh keeps up.
		if body is CharacterBody3D:
			var cb: CharacterBody3D = body
			cb.velocity += pull / step_dt * 0.4  # soft impulse, not full assignment
			cb.global_position += pull * 0.6
		else:
			body.global_position += pull
	# Boss missiles are Area3Ds, not bodies — pull them in via overlapping
	# areas. Reaching the core consumes the missile, giving BLACK_HOLE a
	# defensive "missile sweep" use during the act-1 boss phase 1.
	for area in get_overlapping_areas():
		if area == null or not is_instance_valid(area):
			continue
		if not area.is_in_group("boss_missile"):
			continue
		var to_center_a: Vector3 = global_position - area.global_position
		var dist_a: float = to_center_a.length()
		if dist_a <= 1.5:
			area.queue_free()
			continue
		# Stronger pull on missiles than on enemies — they're light, fast, and
		# the player should feel like the hole actually catches them.
		var falloff_a: float = clampf(dist_a / radius, 0.0, 1.0)
		var step_a: float = pull_strength * 1.5 * falloff_a
		area.global_position += to_center_a.normalized() * step_a * step_dt
