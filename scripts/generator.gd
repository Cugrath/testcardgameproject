class_name Generator
extends Node3D

# Construction-school platform upgrade. A 1×2-cell rectangular platform with a
# Dead-by-Daylight / Left-4-Dead-2 style industrial generator body bolted to
# the top — chunky metal block, twin exhaust pipes, a fat flywheel that spins
# on the side, indicator lights, and a row of grilles.
#
# Functions like a regular Platform (walkable static box) AND acts as an
# Electrify source: each frame it scans group "powerable" within POWER_RADIUS
# and toggles their `set_powered(bool)` state, drawing an animated electric
# arc to each powered target.
#
# Also lashes nearby hostile_enemy units: any enemy within POWER_RADIUS gets
# WET (so the framework's gate applies cleanly) then SHOCKED. The status
# system refreshes on re-apply, so re-pulsing every ENEMY_PULSE_INTERVAL is
# cheap. A live electric arc tracks each in-range enemy for visual feedback.

# 4-5 cells reach. CELL_SIZE = 3m → 4.5 cells = 13.5m. Generous so a single
# generator anchors a chunk of the room.
const POWER_RADIUS: float = 13.5
const SCAN_INTERVAL: float = 0.1
const ENEMY_PULSE_INTERVAL: float = 0.5

# Platform footprint — 1 cell wide × 2 cells deep at CELL_SIZE = 3. Span is
# overrideable via setup() so a future LINE-card shape could stretch it.
const PLATFORM_THICK: float = 0.4
const DEFAULT_SPAN_X: float = 3.0   # 1 cell
const DEFAULT_SPAN_Z: float = 6.0   # 2 cells
const PLATFORM_TOP: float = PLATFORM_THICK  # platform top y = thick (origin sits at floor)

# Generator body — chunky industrial cube/cylinder hybrid.
const BODY_SIZE := Vector3(2.4, 1.6, 5.0)  # narrower than platform so the platform reads as a base
const BODY_COLOR := Color(0.40, 0.30, 0.20)        # rusty industrial brown
const FRAME_COLOR := Color(0.20, 0.18, 0.16)       # darker steel frame
const PANEL_COLOR := Color(0.28, 0.30, 0.34)       # cooler metal accents
const COIL_COLOR := Color(0.65, 0.95, 1.0)         # glowing electrify highlight
const RUNNING_COLOR := Color(0.30, 1.0, 0.40)      # green run lights

var _powered_targets: Dictionary = {}  # Node3D → ElectricArc
var _enemy_arcs: Dictionary = {}       # Node3D enemy → ElectricArc
var _scan_timer: float = 0.0
var _enemy_pulse_timer: float = 0.0
var _flywheel: Node3D                  # spins continuously in _process
var _spark_origins: Array[Vector3] = []  # local-space anchor points for arcs
var _arc_root: Node3D                  # ensures arcs originate from spark origins


func setup(span: float = 0.0) -> void:
	# Span maps to X (the "1 cell" dimension); Z stays at the default 2 cells.
	# Pass 0 (or negative) for default 1-cell span.
	var span_x: float = DEFAULT_SPAN_X if span <= 0.0 else span
	_build_platform(span_x, DEFAULT_SPAN_Z)
	_build_body()
	_build_arc_root()


func _build_platform(span_x: float, span_z: float) -> void:
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(span_x, PLATFORM_THICK, span_z)
	col.shape = box
	sb.add_child(col)
	# Platform body sits with its top at PLATFORM_TOP (origin = floor).
	col.position = Vector3(0, PLATFORM_THICK * 0.5, 0)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(span_x, PLATFORM_THICK, span_z)
	mesh.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = FRAME_COLOR
	mat.metallic = 0.7
	mat.roughness = 0.5
	mesh.material_override = mat
	mesh.position = Vector3(0, PLATFORM_THICK * 0.5, 0)
	sb.add_child(mesh)
	add_child(sb)


func _build_body() -> void:
	var body_root := Node3D.new()
	body_root.position = Vector3(0, PLATFORM_TOP, 0)
	add_child(body_root)
	# Main chassis — fat rectangular metal block.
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
	body_root.add_child(chassis)
	# Side panel strip — a darker mid-line accent so the chassis doesn't read flat.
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
		body_root.add_child(panel)
	# Twin exhaust stacks — short black pipes erupting from the back of the chassis.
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
		body_root.add_child(stack)
		# Cap on top of the exhaust — slightly fatter rim, classic muffler look.
		var cap := MeshInstance3D.new()
		var ccyl := CylinderMesh.new()
		ccyl.top_radius = 0.24
		ccyl.bottom_radius = 0.24
		ccyl.height = 0.12
		cap.mesh = ccyl
		cap.material_override = smat
		cap.position = Vector3(sx * 0.65, BODY_SIZE.y + 1.06, -BODY_SIZE.z * 0.35)
		body_root.add_child(cap)
	# Big flywheel sticking out the side — spins continuously in _process. Made
	# from a torus + spokes for the crank-driven generator look.
	_flywheel = Node3D.new()
	# Mount on the +X side of the chassis, mid-height, near the front.
	_flywheel.position = Vector3(BODY_SIZE.x * 0.5 + 0.15, BODY_SIZE.y * 0.5, BODY_SIZE.z * 0.25)
	_flywheel.rotation = Vector3(0, 0, deg_to_rad(90.0))  # axis along +X (rotates around X)
	body_root.add_child(_flywheel)
	var wheel_outer := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.85
	wheel_outer.mesh = torus
	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = PANEL_COLOR
	wheel_mat.metallic = 0.85
	wheel_mat.roughness = 0.25
	wheel_outer.material_override = wheel_mat
	_flywheel.add_child(wheel_outer)
	# Hub at center.
	var hub := MeshInstance3D.new()
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.18
	hub_mesh.bottom_radius = 0.18
	hub_mesh.height = 0.16
	hub.mesh = hub_mesh
	hub.material_override = wheel_mat
	_flywheel.add_child(hub)
	# Spokes — three thin bars across the wheel.
	for i in 3:
		var spoke := MeshInstance3D.new()
		var smesh := BoxMesh.new()
		smesh.size = Vector3(0.10, 1.55, 0.10)
		spoke.mesh = smesh
		spoke.material_override = wheel_mat
		spoke.rotation = Vector3(0, deg_to_rad(60.0 * float(i)), 0)
		_flywheel.add_child(spoke)
	# Top-mounted control box with two indicator lights — the recognizable
	# "the generator is on" cue from DBD/L4D2.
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
	body_root.add_child(control_box)
	# Two glowing lights on the control box.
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
		body_root.add_child(light)
	# Cooling grille on the front face — three horizontal slats so the chassis
	# reads as a real working machine.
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
		body_root.add_child(slat)
	# Glowing electrify coil ringing the chassis — stylized cue that this is
	# THE electrify source. Sits across the top of the chassis.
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
	body_root.add_child(coil)
	# Spark anchors — local-space points where arcs originate. Two side coils
	# so the lightning fan looks symmetric. Stored in WORLD space; updated
	# inside _arc_origins() each call so a moved generator still anchors right.
	_spark_origins.clear()
	_spark_origins.append(Vector3(-BODY_SIZE.x * 0.3, BODY_SIZE.y + 0.5, 0))
	_spark_origins.append(Vector3(BODY_SIZE.x * 0.3, BODY_SIZE.y + 0.5, 0))


func _build_arc_root() -> void:
	# Parent for the ElectricArc nodes so their world transforms stay independent
	# of the visible body (which we may animate later).
	_arc_root = Node3D.new()
	add_child(_arc_root)


func _process(delta: float) -> void:
	# Flywheel spin — characteristic L4D2/DBD cue that the generator is alive.
	if _flywheel != null:
		_flywheel.rotate_y(delta * 4.0)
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


# Maintain a parallel arc set for hostile enemies so the player sees lightning
# leap to anything getting tasered. Status application is on its own timer
# (see _pulse_enemy_statuses) to keep refresh rate decoupled from the visual.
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


# Apply WET + SHOCKED to all currently-arced enemies. Wet first so the
# framework's gate (Shock requires Wet) lets the Shock land on the same call.
# StatusComponent refreshes the duration on re-apply (no extra apply-damage),
# so calling this on a tight loop is cheap.
func _pulse_enemy_statuses() -> void:
	for n in _enemy_arcs.keys():
		if not is_instance_valid(n):
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		if n.has_method("apply_status"):
			n.apply_status(StatusEffects.Kind.WET)
			n.apply_status(StatusEffects.Kind.SHOCKED)


# World-space arc origin points (relative to the spark anchors set up in
# _build_body). Cycle through anchors per call so arcs visually fan out from
# different points each refresh.
func _arc_origin_for(target: Node3D) -> Vector3:
	if _spark_origins.is_empty():
		return global_position + Vector3(0, BODY_SIZE.y + 0.5, 0)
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
