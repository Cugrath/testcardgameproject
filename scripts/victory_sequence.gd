class_name VictorySequence
extends Node

# Plays the post-fight celebration. Two flavors:
#   lean — the original BATTLE WON title-flash + 1.5s wait. Used for normal
#          fight rooms (~30 per run, can't afford a 3s pageant on each).
#   full — slow-mo on final kill, then a player rapture with light pillar +
#          sparkle swarm + camera pitch + spinning ascent. Used for elites + boss.

const RISE_SPEED: float = 6.0
const SPIN_RATE: float = 1.4
const RAPTURE_DURATION: float = 1.0
const SLOWMO_DURATION: float = 0.4   # real seconds; uses ignore_time_scale
const SLOWMO_SCALE: float = 0.3

const PILLAR_HEIGHT: float = 80.0
const PILLAR_RADIUS_START: float = 1.0
const PILLAR_RADIUS_END: float = 4.0
const PILLAR_COLOR := Color(1.00, 0.92, 0.40)

const SPARKLE_COUNT: int = 35
const SPARKLE_COLOR := Color(1.00, 0.95, 0.45)

const CAMERA_PITCH_DOWN_RAD: float = -0.45  # ~26° down so the receding floor is visible


func run(player: Node3D, root: Node3D, label: Label, full: bool) -> void:
	if full:
		await _run_full(player, root, label)
	else:
		await _run_lean(label)


func _run_lean(label: Label) -> void:
	if label != null:
		label.text = "BATTLE WON"
		label.add_theme_color_override("font_color", Color(1, 0.95, 0.4))
		label.scale = Vector2.ONE
		label.visible = true
	await get_tree().create_timer(1.5).timeout


func _run_full(player: Node3D, root: Node3D, label: Label) -> void:
	# 1. Slow-mo over the final kill moment. ignore_time_scale lets us wait
	#    real seconds while the world plays out at 0.3×.
	Engine.time_scale = SLOWMO_SCALE
	await get_tree().create_timer(SLOWMO_DURATION, true, false, true).timeout
	Engine.time_scale = 1.0

	if not is_instance_valid(player):
		return

	# 2. Hand the player to the rapture: input + gravity off, gun stays out.
	if player.has_method("set_celebrating"):
		player.set_celebrating(true)
	var pillar_origin: Vector3 = player.global_position

	# 3. Light pillar — fixed in space, player rises through it.
	var pillar := _spawn_pillar(pillar_origin)
	if root != null:
		root.add_child(pillar)

	# 4. Sparkle swarm rising around the start position.
	_spawn_sparkles(pillar_origin, root)

	# 5. Big BATTLE WON with a scale-in pop.
	_animate_label(label)

	# 6. Camera tilts down so the receding arena reads.
	var camera: Camera3D = player.get_node_or_null("Camera3D") as Camera3D
	if camera != null:
		var cam_tw := create_tween()
		cam_tw.tween_property(camera, "rotation:x", CAMERA_PITCH_DOWN_RAD, 0.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# 7. Drive rise + spin per frame for the rapture window.
	var elapsed: float = 0.0
	while elapsed < RAPTURE_DURATION:
		var dt: float = get_process_delta_time()
		elapsed += dt
		if is_instance_valid(player):
			player.velocity = Vector3(0, RISE_SPEED, 0)
			player.rotation.y += SPIN_RATE * dt
		if is_instance_valid(pillar):
			var t: float = clampf(elapsed / RAPTURE_DURATION, 0.0, 1.0)
			var radius_scale: float = lerpf(PILLAR_RADIUS_START, PILLAR_RADIUS_END, t) / PILLAR_RADIUS_END
			pillar.scale = Vector3(radius_scale, 1.0, radius_scale)
		await get_tree().process_frame

	if is_instance_valid(pillar):
		pillar.queue_free()


func _spawn_pillar(pos: Vector3) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = PILLAR_RADIUS_END
	cyl.bottom_radius = PILLAR_RADIUS_END
	cyl.height = PILLAR_HEIGHT
	mesh.mesh = cyl
	var mat := StandardMaterial3D.new()
	var c := PILLAR_COLOR
	c.a = 0.2
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = PILLAR_COLOR
	mat.emission_energy_multiplier = 1.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	# Center the cylinder so the bottom sits ~5m below the player; top reaches
	# well above the room walls (WALL_MIN_HEIGHT = 25).
	mesh.position = Vector3(pos.x, pos.y + PILLAR_HEIGHT * 0.5 - 5.0, pos.z)
	var initial: float = PILLAR_RADIUS_START / PILLAR_RADIUS_END
	mesh.scale = Vector3(initial, 1.0, initial)
	return mesh


func _spawn_sparkles(origin: Vector3, root: Node3D) -> void:
	if root == null:
		return
	for i in SPARKLE_COUNT:
		var sparkle := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.10
		sphere.height = 0.20
		sparkle.mesh = sphere
		var mat := StandardMaterial3D.new()
		mat.albedo_color = SPARKLE_COLOR
		mat.emission_enabled = true
		mat.emission = SPARKLE_COLOR
		mat.emission_energy_multiplier = 5.0
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sparkle.material_override = mat
		var theta: float = randf() * TAU
		var r: float = randf_range(0.5, 3.0)
		sparkle.position = origin + Vector3(cos(theta) * r, randf_range(-1.0, 1.5), sin(theta) * r)
		root.add_child(sparkle)
		var rise: float = randf_range(15.0, 30.0)
		var lifetime: float = randf_range(2.0, 3.0)
		var tw := sparkle.create_tween()
		tw.set_parallel(true)
		var end_pos: Vector3 = sparkle.global_position + Vector3(0, rise, 0)
		tw.tween_property(sparkle, "global_position", end_pos, lifetime)
		var fade := SPARKLE_COLOR
		fade.a = 0.0
		tw.tween_property(mat, "albedo_color", fade, lifetime)
		tw.tween_property(mat, "emission_energy_multiplier", 0.0, lifetime)
		tw.chain().tween_callback(sparkle.queue_free)


func _animate_label(label: Label) -> void:
	if label == null:
		return
	label.text = "BATTLE WON"
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.4))
	label.visible = true
	# Pivot from the visual centre so the scale-in pops around the text rather
	# than the top-left corner.
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2(0.4, 0.4)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_BACK)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "scale", Vector2.ONE, 0.5)
