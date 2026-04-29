class_name BossDrone
extends CharacterBody3D

# Act 1 boss: floating cube with 8 corner thrusters that can be shot off in
# phase 1. When all 8 are gone, the cube falls, reveals 6 face-center weakspots,
# and starts sliding along cardinal axes to slam the player.

signal died
signal parts_changed

const HOVER_Y: float = 8.0
const BOB_AMPLITUDE: float = 0.3
const BOB_FREQ: float = 0.9         # cycles per second
const FALL_DURATION: float = 1.2
# Phase-2 ground hover height. Sits 0.2m above the floor so move_and_slide
# doesn't treat the floor as a "wall hit" each frame and end every slide
# instantly — that was the "jerky little steps" symptom.
const PHASE2_Y: float = 1.7
const SLIDE_SPEED: float = 25.0
# Long enough that the boss can pivot a full 180° at TURN_RATE_RAD before the
# next slide starts. Player sees a clear "wind up" toward the new direction.
const SLIDE_PAUSE: float = 0.65
const TURN_RATE_RAD: float = 6.5
const CONTACT_DAMAGE: int = 25
const CONTACT_RADIUS: float = 2.6
const CONTACT_COOLDOWN: float = 0.7
const THRUSTER_HP: int = 18
const WEAKSPOT_HP: int = 30
const BODY_HALF: float = 1.5
const THRUSTER_OFFSET: float = 1.9  # body half + protrusion
const WEAKSPOT_OFFSET: float = 1.65 # body half + slight protrusion (smaller than thrusters)
# Phase 2 hover-up window: every N slides the boss lifts to expose the bottom
# weakspot (otherwise hidden against the floor).
const SLIDES_BEFORE_HOVER: int = 3
const HOVER_RISE_AMOUNT: float = 4.5
const HOVER_RISE_DURATION: float = 0.4
const HOVER_HOLD_DURATION: float = 1.5
const HOVER_FALL_DURATION: float = 0.4
# Phase-1 missile swarm.
const MISSILE_SWARM_INTERVAL: float = 4.5
const MISSILE_INITIAL_DELAY: float = 2.0
const MISSILE_COUNT_MIN: int = 7
const MISSILE_COUNT_MAX: int = 10
const MISSILE_SPAWN_RADIUS: float = 2.5  # spawn around the body shell
const BOSS_MISSILE_SCRIPT := preload("res://scripts/boss_missile.gd")
const IMPACT_SCRIPT := preload("res://scripts/impact_effect.gd")
const SLAM_IMPACT_COLOR := Color(1.0, 0.55, 0.20, 0.95)
const SLAM_IMPACT_SCALE: float = 2.5
const SLAM_SHAKE_STRENGTH: float = 0.30
const SLAM_SHAKE_DURATION: float = 0.45

const BODY_COLOR := Color(0.32, 0.34, 0.42)
const THRUSTER_COLOR := Color(1.0, 0.55, 0.15)
const WEAKSPOT_COLOR := Color(1.0, 0.30, 0.30)


# Inner class for thrusters + weakspots — small Area3Ds with their own HP and
# a destroyed signal so the boss can count them down.
class BossPart extends Area3D:
	signal destroyed
	var hp: int = 25
	# queue_free is deferred — multiple shots in the same frame would
	# re-enter take_damage and emit destroyed multiple times, double-decrementing
	# the boss's part counter. The latch keeps that to a single emit per part.
	var _destroyed_emitted: bool = false

	func take_damage(amount: int, _attacker: Node = null) -> void:
		if _destroyed_emitted:
			return
		hp = max(hp - amount, 0)
		if hp <= 0:
			_destroyed_emitted = true
			destroyed.emit()
			queue_free()


enum Phase { PHASE_1, TRANSITION, PHASE_2 }
# Sub-states for phase 2 movement choreography.
enum P2Sub { SLIDING, PAUSING, RISING, HOVERING, FALLING }

var _phase: int = Phase.PHASE_1
var _p2_sub: int = P2Sub.SLIDING
var _player: Node3D
var _thrusters_alive: int = 8
var _weakspots_alive: int = 6
var _bob_t: float = 0.0
var _slide_dir: Vector3 = Vector3.ZERO
var _p2_timer: float = 0.0
var _slides_done: int = 0
var _contact_cooldown: float = 0.0
var _missile_timer: float = MISSILE_INITIAL_DELAY
var _dead: bool = false


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("hostile_enemy")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 1
	collision_mask = 1
	_build_body()
	_build_thrusters()
	_build_weakspots()
	# Boss passes through the player so slamming continues without snagging.
	_player = get_tree().get_first_node_in_group("player")
	if _player != null and _player is CollisionObject3D:
		add_collision_exception_with(_player)


func is_dead() -> bool:
	return _dead


# Friendly-fire / homing target offset — body centre.
func aim_height() -> float:
	return 0.0


func _build_body() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(BODY_HALF * 2.0, BODY_HALF * 2.0, BODY_HALF * 2.0)
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(BODY_HALF * 2.0, BODY_HALF * 2.0, BODY_HALF * 2.0)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BODY_COLOR
	mat.metallic = 0.6
	mat.roughness = 0.4
	mesh.material_override = mat
	add_child(mesh)


func _build_thrusters() -> void:
	for i in 8:
		# Spread bits over X/Y/Z signs for the 8 corners.
		var sx: float = -1.0 if (i & 1) == 0 else 1.0
		var sy: float = -1.0 if (i & 2) == 0 else 1.0
		var sz: float = -1.0 if (i & 4) == 0 else 1.0
		var pos := Vector3(sx * THRUSTER_OFFSET, sy * THRUSTER_OFFSET, sz * THRUSTER_OFFSET)
		add_child(_make_thruster(pos))


func _make_thruster(pos: Vector3) -> BossPart:
	var part := BossPart.new()
	part.hp = THRUSTER_HP
	part.position = pos
	part.collision_layer = 1
	part.collision_mask = 0
	part.monitorable = true
	part.monitoring = false
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.85, 0.85, 0.85)
	col.shape = sh
	part.add_child(col)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.85, 0.85, 0.85)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = THRUSTER_COLOR
	mat.emission_enabled = true
	mat.emission = THRUSTER_COLOR
	mat.emission_energy_multiplier = 3.0
	mesh.material_override = mat
	part.add_child(mesh)
	part.destroyed.connect(_on_thruster_destroyed)
	return part


func _build_weakspots() -> void:
	# 6 face centers — hidden during phase 1, revealed after the fall.
	var faces := [
		Vector3(WEAKSPOT_OFFSET, 0, 0),
		Vector3(-WEAKSPOT_OFFSET, 0, 0),
		Vector3(0, WEAKSPOT_OFFSET, 0),
		Vector3(0, -WEAKSPOT_OFFSET, 0),
		Vector3(0, 0, WEAKSPOT_OFFSET),
		Vector3(0, 0, -WEAKSPOT_OFFSET),
	]
	for face_pos in faces:
		var part := _make_weakspot(face_pos)
		part.visible = false
		# Disable collision while hidden so phase-1 shots can't stumble onto them.
		for c in part.get_children():
			if c is CollisionShape3D:
				c.disabled = true
		add_child(part)


func _make_weakspot(pos: Vector3) -> BossPart:
	var part := BossPart.new()
	part.hp = WEAKSPOT_HP
	part.position = pos
	part.collision_layer = 1
	part.collision_mask = 0
	part.monitorable = true
	part.monitoring = false
	var col := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.55
	col.shape = sh
	part.add_child(col)
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.50
	sphere.height = 1.0
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = WEAKSPOT_COLOR
	mat.emission_enabled = true
	mat.emission = WEAKSPOT_COLOR
	mat.emission_energy_multiplier = 4.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	part.add_child(mesh)
	part.destroyed.connect(_on_weakspot_destroyed)
	return part


func _on_thruster_destroyed() -> void:
	_thrusters_alive -= 1
	parts_changed.emit()
	if _thrusters_alive <= 0 and _phase == Phase.PHASE_1:
		_begin_transition()


func _on_weakspot_destroyed() -> void:
	_weakspots_alive -= 1
	parts_changed.emit()
	if _weakspots_alive <= 0 and not _dead:
		_die()


func _begin_transition() -> void:
	_phase = Phase.TRANSITION
	# Reveal weakspots immediately (faded in) so the player can read what they
	# are while the boss is falling.
	for c in get_children():
		if c is BossPart and not c.visible:
			c.visible = true
			for sub in c.get_children():
				if sub is CollisionShape3D:
					sub.disabled = false
	# Fall to the floor.
	var tw := create_tween()
	tw.tween_property(self, "global_position:y", PHASE2_Y, FALL_DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_on_fall_complete)


func _on_fall_complete() -> void:
	_phase = Phase.PHASE_2
	# Pick a direction immediately and pause-and-turn before the first slide so
	# the boss visibly orients toward the player rather than snapping.
	_pick_new_slide_dir()
	_p2_sub = P2Sub.PAUSING
	_p2_timer = SLIDE_PAUSE


func _physics_process(delta: float) -> void:
	if _dead:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _contact_cooldown > 0.0:
		_contact_cooldown = max(0.0, _contact_cooldown - delta)

	match _phase:
		Phase.PHASE_1:
			_phase1_tick(delta)
		Phase.TRANSITION:
			# Tween drives Y; just keep velocity zeroed.
			velocity = Vector3.ZERO
		Phase.PHASE_2:
			_phase2_tick(delta)


func _phase1_tick(delta: float) -> void:
	_bob_t += delta * BOB_FREQ * TAU
	velocity = Vector3.ZERO
	var target_y: float = HOVER_Y + sin(_bob_t) * BOB_AMPLITUDE
	global_position.y = lerpf(global_position.y, target_y, clampf(delta * 4.0, 0.0, 1.0))
	rotate_y(delta * 0.4)
	# Periodically launch a swarm of homing missiles around the body.
	_missile_timer -= delta
	if _missile_timer <= 0.0:
		_spawn_missile_swarm()
		_missile_timer = MISSILE_SWARM_INTERVAL


func _phase2_tick(delta: float) -> void:
	# Apply slam damage continuously regardless of sub-state — the boss can
	# still touch the player while pausing/hovering if the player runs into it.
	_apply_slam_damage(delta)
	match _p2_sub:
		P2Sub.SLIDING:
			_phase2_slide(delta)
		P2Sub.PAUSING:
			_phase2_pause(delta)
		P2Sub.RISING, P2Sub.FALLING:
			# Tween drives the Y motion; just keep velocity at zero so move_and_slide
			# doesn't drift the boss.
			velocity = Vector3.ZERO
		P2Sub.HOVERING:
			_phase2_hover(delta)


func _apply_slam_damage(_delta: float) -> void:
	if _contact_cooldown <= 0.0 and _player != null and is_instance_valid(_player):
		if global_position.distance_to(_player.global_position) <= CONTACT_RADIUS:
			if _player.has_method("take_damage"):
				_player.take_damage(CONTACT_DAMAGE, global_position)
			_contact_cooldown = CONTACT_COOLDOWN


func _phase2_slide(_delta: float) -> void:
	velocity = _slide_dir * SLIDE_SPEED
	move_and_slide()
	# Slide only ends on a real wall (filter floor/ceiling normals so the slight
	# floor contact at PHASE2_Y doesn't end every slide after a few cm).
	var hit_wall: bool = false
	var hit_pos: Vector3 = Vector3.ZERO
	for i in get_slide_collision_count():
		var coll := get_slide_collision(i)
		if absf(coll.get_normal().y) < 0.5:
			hit_wall = true
			hit_pos = coll.get_position()
			break
	if hit_wall:
		_on_slam_impact(hit_pos)
		# Pick the next direction now so the body can rotate toward it during
		# the pause instead of snapping when the slide starts.
		_pick_new_slide_dir(_slide_dir)
		_p2_sub = P2Sub.PAUSING
		_p2_timer = SLIDE_PAUSE


func _on_slam_impact(hit_pos: Vector3) -> void:
	# Visual burst at the impact point.
	var fx := Node3D.new()
	fx.set_script(IMPACT_SCRIPT)
	get_parent().add_child(fx)
	fx.setup(hit_pos, SLAM_IMPACT_COLOR, SLAM_IMPACT_SCALE)
	# Camera shake on the player.
	if _player != null and is_instance_valid(_player) and _player.has_method("shake_camera"):
		_player.shake_camera(SLAM_SHAKE_STRENGTH, SLAM_SHAKE_DURATION)


func _phase2_pause(delta: float) -> void:
	velocity = Vector3.ZERO
	move_and_slide()
	# Gradually rotate to face the next slide direction during the pause so
	# the body visibly "winds up" toward where it's about to charge.
	_turn_toward_slide_dir(delta)
	_p2_timer -= delta
	if _p2_timer <= 0.0:
		_slides_done += 1
		if _slides_done >= SLIDES_BEFORE_HOVER:
			_slides_done = 0
			_begin_phase2_hover()
		else:
			# Direction was already picked at slam time; just commit to sliding.
			_p2_sub = P2Sub.SLIDING


func _turn_toward_slide_dir(delta: float) -> void:
	if _slide_dir.length_squared() < 0.0001:
		return
	# Default Node3D forward is local -Z; atan2(-x, -z) maps a world direction
	# to the yaw that aligns -Z with it.
	var target_yaw: float = atan2(-_slide_dir.x, -_slide_dir.z)
	var current_yaw: float = rotation.y
	var delta_yaw: float = wrapf(target_yaw - current_yaw, -PI, PI)
	var step: float = TURN_RATE_RAD * delta
	if absf(delta_yaw) <= step:
		rotation.y = target_yaw
	else:
		rotation.y = current_yaw + signf(delta_yaw) * step


func _phase2_hover(delta: float) -> void:
	velocity = Vector3.ZERO
	move_and_slide()
	_p2_timer -= delta
	if _p2_timer <= 0.0:
		_p2_sub = P2Sub.FALLING
		var tw := create_tween()
		tw.tween_property(self, "global_position:y", PHASE2_Y, HOVER_FALL_DURATION) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(_resume_sliding_after_hover)


func _begin_phase2_hover() -> void:
	# Lift up so the bottom-face weakspot (otherwise hidden against the floor)
	# is exposed for ~1.5s. Player has a brief shooting gallery window.
	_p2_sub = P2Sub.RISING
	var tw := create_tween()
	tw.tween_property(self, "global_position:y", PHASE2_Y + HOVER_RISE_AMOUNT, HOVER_RISE_DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_enter_phase2_hovering)


func _enter_phase2_hovering() -> void:
	_p2_sub = P2Sub.HOVERING
	_p2_timer = HOVER_HOLD_DURATION


func _resume_sliding_after_hover() -> void:
	# Same pause-and-turn pattern as wall slams + fall: the boss reorients
	# toward the player before charging again.
	_pick_new_slide_dir()
	_p2_sub = P2Sub.PAUSING
	_p2_timer = SLIDE_PAUSE


func _spawn_missile_swarm() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	var count: int = randi_range(MISSILE_COUNT_MIN, MISSILE_COUNT_MAX)
	for i in count:
		# Spawn around the body shell — random direction on a sphere.
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
		if dir.length_squared() < 0.0001:
			dir = Vector3.RIGHT
		dir = dir.normalized()
		var spawn_pos: Vector3 = global_position + dir * MISSILE_SPAWN_RADIUS
		# Initial velocity outward from the boss; homing kicks in immediately.
		var initial_dir: Vector3 = dir
		var missile = BOSS_MISSILE_SCRIPT.new()
		get_parent().add_child(missile)
		missile.setup(spawn_pos, initial_dir, missile.damage, self, _player)


func _pick_new_slide_dir(avoid: Vector3 = Vector3.ZERO) -> void:
	if _player == null or not is_instance_valid(_player):
		_slide_dir = Vector3.RIGHT
		return
	var to_player: Vector3 = _player.global_position - global_position
	# Horizontal-only chase. Pick the dominant axis toward the player; if that
	# axis matches the wall we just slammed, fall back to the perpendicular one
	# so we don't keep grinding the same wall.
	var sx: float = signf(to_player.x) if to_player.x != 0.0 else 1.0
	var sz: float = signf(to_player.z) if to_player.z != 0.0 else 1.0
	var dir_x := Vector3(sx, 0, 0)
	var dir_z := Vector3(0, 0, sz)
	var prefer_x: bool = absf(to_player.x) >= absf(to_player.z)
	var primary: Vector3 = dir_x if prefer_x else dir_z
	var secondary: Vector3 = dir_z if prefer_x else dir_x
	if avoid == primary:
		_slide_dir = secondary
	else:
		_slide_dir = primary


func _die() -> void:
	if _dead:
		return
	_dead = true
	died.emit()
	queue_free()
