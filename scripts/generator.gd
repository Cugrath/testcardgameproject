class_name Generator
extends Node3D

# Construction-school platform upgrade. A 1×2-cell rectangular platform with
# a chunky industrial generator body bolted on top (Dead-by-Daylight /
# Left-4-Dead-2 styling — exhausts, control box, indicator lights, cooling
# grille). The platform is walkable; the body is a solid obstacle.
#
# Mechanics:
#   - ELECTRIFY for powerable cards (joins them into the powered set, drawing
#     an animated electric arc to each).
#   - SHOCK enemies in range, but ONLY by CONSUMING their existing Wet status.
#     Generator never applies Wet itself — it just transmutes Wet into Shock.
#     Re-shocking is gated by the enemy's current Shock state: an enemy that
#     still has Shock from this generator (or any source) is skipped until the
#     status drops, so we don't refresh the Shock duration forever.
#
# All tunables sit at the top of the class so the Generator's reach +
# behavior can be balanced without touching anything else.

# 4-5 cells reach. CELL_SIZE = 3m → 4.5 cells = 13.5m.
const POWER_RADIUS: float = 13.5
const SCAN_INTERVAL: float = 0.1
const ENEMY_PULSE_INTERVAL: float = 0.5

# Platform footprint — 1 cell wide × 2 cells deep at CELL_SIZE = 3.
const PLATFORM_THICK: float = 0.4
const DEFAULT_SPAN_X: float = 3.0
const DEFAULT_SPAN_Z: float = 6.0
const PLATFORM_TOP: float = PLATFORM_THICK

# Body chassis sitting on top of the platform. Slightly narrower than the
# platform so the platform reads as a base.
const BODY_SIZE := Vector3(2.4, 1.6, 5.0)
const BODY_COLOR := Color(0.40, 0.30, 0.20)
const FRAME_COLOR := Color(0.20, 0.18, 0.16)
const PANEL_COLOR := Color(0.28, 0.30, 0.34)
const COIL_COLOR := Color(0.65, 0.95, 1.0)
const RUNNING_COLOR := Color(0.30, 1.0, 0.40)

var _powered_targets: Dictionary = {}  # Node3D powerable → ElectricArc
var _enemy_arcs: Dictionary = {}       # Node3D enemy → ElectricArc
var _scan_timer: float = 0.0
var _enemy_pulse_timer: float = 0.0
var _spark_origins: Array[Vector3] = []
var _arc_root: Node3D


# `span` (originally meant for line stretch) is currently ignored — the
# generator's footprint is fixed at the DBD/L4D2 1×2 chassis. Kept in the
# signature so fight_phase doesn't need a special-case spawn path.
func setup(_span: float = 0.0) -> void:
	_build_platform()
	_build_body()
	_build_arc_root()


func _build_platform() -> void:
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(DEFAULT_SPAN_X, PLATFORM_THICK, DEFAULT_SPAN_Z)
	col.shape = box
	col.position = Vector3(0, PLATFORM_THICK * 0.5, 0)
	sb.add_child(col)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(DEFAULT_SPAN_X, PLATFORM_THICK, DEFAULT_SPAN_Z)
	mesh.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = FRAME_COLOR
	mat.metallic = 0.7
	mat.roughness = 0.5
	mesh.material_override = mat
	mesh.position = Vector3(0, PLATFORM_THICK * 0.5, 0)
	sb.add_child(mesh)
	add_child(sb)


# Body is its own StaticBody3D so the chassis is solid (player can't clip
# through). Visuals attach as children of the body so collision + render
# share one transform.
func _build_body() -> void:
	var body_sb := StaticBody3D.new()
	body_sb.position = Vector3(0, PLATFORM_TOP, 0)
	add_child(body_sb)
	# Single big collision box for the chassis — narrower than the platform.
	var body_col := CollisionShape3D.new()
	var body_box := BoxShape3D.new()
	body_box.size = BODY_SIZE
	body_col.shape = body_box
	body_col.position = Vector3(0, BODY_SIZE.y * 0.5, 0)
	body_sb.add_child(body_col)
	# Chassis mesh.
	var chassis := MeshInstance3D.new()
	var cmesh := BoxMesh.new()
	cmesh.size = BODY_SIZE
	chassis.mesh = cmesh
	var chassis_mat := StandardMaterial3D.new()
	chassis_mat.albedo_color = BODY_COLOR
	chassis_mat.metallic = 0.55
	chassis_mat.roughness = 0.55
	chassis.material_override = chassis_mat
	chassis.position = Vector3(0, BODY_SIZE.y * 0.5, 0)
	body_sb.add_child(chassis)
	# Side panel strips — darker mid-line accent.
	for sx in [-1.0, 1.0]:
		var panel := MeshInstance3D.new()
		var pmesh := BoxMesh.new()
		pmesh.size = Vector3(0.05, BODY_SIZE.y * 0.5, BODY_SIZE.z * 0.85)
		panel.mesh = pmesh
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = PANEL_COLOR
		pmat.metallic = 0.8
		pmat.roughness = 0.35
		panel.material_override = pmat
		panel.position = Vector3(sx * (BODY_SIZE.x * 0.5 + 0.025), BODY_SIZE.y * 0.5, 0)
		body_sb.add_child(panel)
	# Twin exhaust stacks.
	for sx in [-0.5, 0.5]:
		var stack := MeshInstance3D.new()
		var stem := CylinderMesh.new()
		stem.top_radius = 0.18
		stem.bottom_radius = 0.18
		stem.height = 1.0
		stack.mesh = stem
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.10, 0.10, 0.10)
		smat.metallic = 0.6
		stack.material_override = smat
		stack.position = Vector3(sx * 0.65, BODY_SIZE.y + 0.5, -BODY_SIZE.z * 0.35)
		body_sb.add_child(stack)
		var cap := MeshInstance3D.new()
		var ccyl := CylinderMesh.new()
		ccyl.top_radius = 0.24
		ccyl.bottom_radius = 0.24
		ccyl.height = 0.12
		cap.mesh = ccyl
		cap.material_override = smat
		cap.position = Vector3(sx * 0.65, BODY_SIZE.y + 1.06, -BODY_SIZE.z * 0.35)
		body_sb.add_child(cap)
	# Top-mounted control box with two indicator lights.
	var control_box := MeshInstance3D.new()
	var cb_mesh := BoxMesh.new()
	cb_mesh.size = Vector3(1.2, 0.3, 1.6)
	control_box.mesh = cb_mesh
	var cb_mat := StandardMaterial3D.new()
	cb_mat.albedo_color = PANEL_COLOR.darkened(0.2)
	cb_mat.metallic = 0.7
	cb_mat.roughness = 0.3
	control_box.material_override = cb_mat
	control_box.position = Vector3(0, BODY_SIZE.y + 0.15, BODY_SIZE.z * 0.20)
	body_sb.add_child(control_box)
	for i in 2:
		var light := MeshInstance3D.new()
		var lmesh := SphereMesh.new()
		lmesh.radius = 0.085
		lmesh.height = 0.17
		light.mesh = lmesh
		var lmat := StandardMaterial3D.new()
		lmat.albedo_color = RUNNING_COLOR
		lmat.emission_enabled = true
		lmat.emission = RUNNING_COLOR
		lmat.emission_energy_multiplier = 4.0
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		light.material_override = lmat
		light.position = Vector3(-0.35 + float(i) * 0.7, BODY_SIZE.y + 0.32, BODY_SIZE.z * 0.20)
		body_sb.add_child(light)
	# Cooling grille — three horizontal slats on the front face.
	for i in 3:
		var slat := MeshInstance3D.new()
		var smesh := BoxMesh.new()
		smesh.size = Vector3(BODY_SIZE.x * 0.7, 0.06, 0.04)
		slat.mesh = smesh
		var slat_mat := StandardMaterial3D.new()
		slat_mat.albedo_color = Color(0.08, 0.08, 0.08)
		slat.material_override = slat_mat
		var ty: float = BODY_SIZE.y * 0.30 + float(i) * 0.18
		slat.position = Vector3(0, ty, BODY_SIZE.z * 0.5 + 0.02)
		body_sb.add_child(slat)
	# Glowing electrify coil ringing the chassis — visual cue this is THE
	# electrify source.
	var coil := MeshInstance3D.new()
	var coil_torus := TorusMesh.new()
	coil_torus.inner_radius = 0.4
	coil_torus.outer_radius = 0.6
	coil.mesh = coil_torus
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = COIL_COLOR
	cmat.emission_enabled = true
	cmat.emission = COIL_COLOR
	cmat.emission_energy_multiplier = 3.5
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coil.material_override = cmat
	coil.position = Vector3(0, BODY_SIZE.y + 0.05, -BODY_SIZE.z * 0.05)
	body_sb.add_child(coil)
	# Spark anchors — local-space points where arcs originate.
	_spark_origins.clear()
	_spark_origins.append(Vector3(-BODY_SIZE.x * 0.3, PLATFORM_TOP + BODY_SIZE.y + 0.5, 0))
	_spark_origins.append(Vector3(BODY_SIZE.x * 0.3, PLATFORM_TOP + BODY_SIZE.y + 0.5, 0))


func _build_arc_root() -> void:
	# Parent for ElectricArc nodes so their world transforms are independent
	# of any future body animation.
	_arc_root = Node3D.new()
	add_child(_arc_root)


func _process(delta: float) -> void:
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = SCAN_INTERVAL
		_rescan_powerables()
		_rescan_enemies()
	_enemy_pulse_timer -= delta
	if _enemy_pulse_timer <= 0.0:
		_enemy_pulse_timer = ENEMY_PULSE_INTERVAL
		_pulse_enemy_statuses()
	_update_arc_visuals()


func _rescan_powerables() -> void:
	var found: Dictionary = {}
	for n in get_tree().get_nodes_in_group("powerable"):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		if n == self:
			continue
		var d: float = global_position.distance_to((n as Node3D).global_position)
		if d <= POWER_RADIUS:
			found[n] = true
	for n in found.keys():
		if not _powered_targets.has(n):
			if n.has_method("set_powered"):
				n.set_powered(true)
			var arc := ElectricArc.new()
			_arc_root.add_child(arc)
			_powered_targets[n] = arc
	for n in _powered_targets.keys():
		if not found.has(n):
			if is_instance_valid(n) and n.has_method("set_powered"):
				n.set_powered(false)
			var arc = _powered_targets[n]
			if is_instance_valid(arc):
				arc.queue_free()
			_powered_targets.erase(n)


# Track every hostile in range so the arc-zap visual can keep up. The arc
# gets created/destroyed independently of whether the enemy is currently
# Shocked — visual continues regardless, even while Shock is active.
func _rescan_enemies() -> void:
	var found: Dictionary = {}
	for n in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		var d: float = global_position.distance_to((n as Node3D).global_position)
		if d <= POWER_RADIUS:
			found[n] = true
	for n in found.keys():
		if not _enemy_arcs.has(n):
			var arc := ElectricArc.new()
			_arc_root.add_child(arc)
			_enemy_arcs[n] = arc
	for n in _enemy_arcs.keys():
		if not found.has(n) or not is_instance_valid(n):
			var arc = _enemy_arcs[n]
			if is_instance_valid(arc):
				arc.queue_free()
			_enemy_arcs.erase(n)


# Shock pulse: for each in-range hostile, if it's already Shocked do nothing
# (cooldown — wait for the status to drop before re-zapping). Otherwise, try
# to consume Wet to apply Shock. consume_wet_apply silently no-ops on dry
# enemies, so the pulse is cheap and Wet-less enemies just sit there until
# something else (Sprinkler, Watering Can, future water source) wets them.
func _pulse_enemy_statuses() -> void:
	for n in _enemy_arcs.keys():
		if not is_instance_valid(n):
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		if n.has_method("has_status") and n.has_status(StatusEffects.Kind.SHOCKED):
			continue
		if n.has_method("consume_wet_apply"):
			n.consume_wet_apply(StatusEffects.Kind.SHOCKED)


# World-space arc origin — round-robins the spark anchors so multiple zaps
# fan out from different points instead of all stacking at one vertex.
func _arc_origin_for(target: Node3D) -> Vector3:
	if _spark_origins.is_empty():
		return global_position + Vector3(0, PLATFORM_TOP + BODY_SIZE.y + 0.5, 0)
	var idx: int = absi(target.get_instance_id()) % _spark_origins.size()
	return global_transform * _spark_origins[idx]


func _update_arc_visuals() -> void:
	for n in _powered_targets.keys():
		if not is_instance_valid(n):
			continue
		var arc: ElectricArc = _powered_targets[n]
		if not is_instance_valid(arc):
			continue
		arc.update_endpoints(_arc_origin_for(n), (n as Node3D).global_position + Vector3(0, 0.9, 0))
	for n in _enemy_arcs.keys():
		if not is_instance_valid(n):
			continue
		var arc: ElectricArc = _enemy_arcs[n]
		if not is_instance_valid(arc):
			continue
		var aim_y: float = 1.5
		if n.has_method("aim_height"):
			aim_y = n.aim_height()
		arc.update_endpoints(_arc_origin_for(n), (n as Node3D).global_position + Vector3(0, aim_y, 0))
