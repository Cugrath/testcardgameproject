class_name EnemyCrawler
extends CharacterBody3D

signal died

const DAMAGE_NUMBER_SCRIPT := preload("res://scripts/damage_number.gd")

enum State { WALK, WIND_UP, BITE, GRAB_HOLD, COOLDOWN }

@export var max_hp: int = 30
@export var speed: float = 7.0
@export var bite_damage: int = 18
@export var bite_range: float = 2.0
@export var bite_check_radius: float = 1.4
@export var windup_time: float = 0.7
@export var grab_duration: float = 1.5
@export var bite_cooldown: float = 1.4
@export var sight_range: float = 45.0
@export var gravity: float = 22.0
@export var stuck_recovery_seconds: float = 1.5

const TARGET_UPDATE_INTERVAL: float = 0.15
const STUCK_CHECK_INTERVAL: float = 0.5
const STUCK_DISTANCE_THRESHOLD: float = 0.3
const STUCK_TIME_THRESHOLD: float = 1.0
# Peak height = v² / (2g). With gravity = 22, a v of 9.5 peaks at ~2.05m,
# clearing a single h=1 step (1.2m) with margin. v=7 only peaked at 1.11m,
# which couldn't quite clear a 1.2m rim — that's why crawlers stuck in pits.
const STUCK_HOP_VELOCITY: float = 9.5
const HIT_FLASH_TIME: float = 0.12
const PINCER_OPEN_DEG: float = 35.0
const PINCER_LERP_OPEN: float = 6.0
const PINCER_LERP_SNAP: float = 24.0
const STEP_UP_MAX: float = 1.4
const STEP_UP_PROBE_DIST: float = 0.7
const SEPARATION_RADIUS: float = 1.6
# Cliff-drop fallback: when navmesh path ends but the real target is below us
# (taller-than-max_climb step the navmesh can't link), walk off the edge if a
# floor probe ahead+down finds new ground within DROP_PROBE_DEPTH.
const DROP_HEIGHT_THRESHOLD: float = 1.5
const DROP_PROBE_FORWARD: float = 1.0
const DROP_PROBE_DEPTH: float = 5.0

var hp: int
var _player: Node3D
var _target: Node3D
var _dead: bool = false
var _state: int = State.WALK
var _state_timer: float = 0.0
var _target_update_timer: float = 0.0
var _agent: NavigationAgent3D
var _body_mesh: MeshInstance3D
var _body_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _pincer_l_pivot: Node3D
var _pincer_r_pivot: Node3D
var _pincer_l_target_deg: float = 0.0
var _pincer_r_target_deg: float = 0.0
var _pincer_lerp_speed: float = PINCER_LERP_OPEN
var _hit_flash_timer: float = 0.0
var _body_base_color: Color = Color(0.30, 0.12, 0.34)
var _eye_base_color: Color = Color(0.30, 1.0, 1.0)
var is_friendly: bool = false
var _slow_count: int = 0
# Sticky aggro on the friendly that last hit us.
var _aggro_target: Node3D = null
var _grabbed_target: Node = null
var _grab_remaining: float = 0.0
var _stuck_check_timer: float = 0.0
var _stuck_seconds: float = 0.0
var _stuck_recovery_timer: float = 0.0
var _last_position: Vector3 = Vector3.ZERO
var _status: StatusComponent
const STATUS_ICON_Y: float = 1.3
# Visibility halo — same pattern as the turret + bat. Shadowless for perf.
const HALO_RANGE: float = 6.0
const HALO_ENERGY: float = 1.4
const HALO_OFFSET_Y: float = 0.6
const HOSTILE_HALO_COLOR := Color(1.0, 0.45, 0.45)
const FRIENDLY_HALO_COLOR := Color(0.45, 1.0, 0.55)
var _halo: OmniLight3D


func _ready() -> void:
	hp = max_hp
	add_to_group("enemy")
	add_to_group("hostile_enemy" if not is_friendly else "friendly_enemy")
	collision_layer = 1
	collision_mask = 1
	_build_visuals()
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.5
	_agent.target_desired_distance = 0.6
	_agent.path_max_distance = 80.0
	_agent.avoidance_enabled = false
	add_child(_agent)
	_last_position = global_position
	if is_friendly:
		_apply_friendly_visuals()
	_status = StatusComponent.new()
	_status.position = Vector3(0, STATUS_ICON_Y, 0)
	_status.status_applied.connect(_on_status_applied)
	_status.status_tick.connect(_on_status_tick)
	add_child(_status)
	_halo = OmniLight3D.new()
	_halo.omni_range = HALO_RANGE
	_halo.light_energy = HALO_ENERGY
	_halo.shadow_enabled = false
	_halo.light_color = FRIENDLY_HALO_COLOR if is_friendly else HOSTILE_HALO_COLOR
	_halo.position = Vector3(0, HALO_OFFSET_Y, 0)
	add_child(_halo)


func apply_status(kind: int) -> bool:
	if _status == null:
		return false
	return _status.apply(kind)


func has_status(kind: int) -> bool:
	return _status != null and _status.has(kind)


# "Consume Wet → apply X" — see StatusComponent for the contract.
func consume_wet_apply(kind: int) -> bool:
	if _status == null:
		return false
	return _status.consume_wet_apply(kind)


func _on_status_applied(kind: int) -> void:
	if _dead:
		return
	var dmg: int = StatusEffects.apply_damage_for(kind)
	if dmg > 0:
		take_damage(dmg)


func _on_status_tick(_kind: int, dmg: int) -> void:
	if _dead or dmg <= 0:
		return
	take_damage(dmg)


func apply_act_tint(tint: Color) -> void:
	if tint == Color(1, 1, 1):
		return
	_body_base_color = _body_base_color * tint
	_eye_base_color = _eye_base_color * tint
	if _body_mat != null:
		_body_mat.albedo_color = _body_base_color
		_body_mat.emission = _body_mat.emission * tint
	if _eye_mat != null:
		_eye_mat.albedo_color = _eye_base_color
		_eye_mat.emission = _eye_base_color


func set_elite(value: bool) -> void:
	if not value:
		return
	# Override the purple body with elite orange. Eye stays cyan for contrast.
	_body_base_color = Color(1.0, 0.55, 0.15)
	if _body_mat != null:
		_body_mat.albedo_color = _body_base_color
		_body_mat.emission = Color(1.0, 0.40, 0.05)
		_body_mat.emission_energy_multiplier = 1.5


func set_friendly(value: bool) -> void:
	is_friendly = value
	if value:
		speed = 7.5
		bite_damage = 24
		max_hp = 60
		hp = max_hp
		bite_cooldown = 1.2
	if is_inside_tree():
		remove_from_group("hostile_enemy")
		remove_from_group("friendly_enemy")
		add_to_group("friendly_enemy" if value else "hostile_enemy")
		if value:
			_apply_friendly_visuals()


func is_dead() -> bool:
	return _dead


# Crawler body sits at +0.45m above the origin (feet level).
func aim_height() -> float:
	return 0.45


func apply_slow(delta_count: int) -> void:
	_slow_count = max(0, _slow_count + delta_count)


func apply_banner_buff(speed_mult: float, damage_mult: float, fire_rate_mult: float) -> void:
	speed = speed * speed_mult
	bite_damage = int(round(bite_damage * damage_mult))
	bite_cooldown = bite_cooldown / fire_rate_mult


func clear_banner_buff(speed_mult: float, damage_mult: float, fire_rate_mult: float) -> void:
	speed = speed / speed_mult
	bite_damage = int(round(bite_damage / damage_mult))
	bite_cooldown = bite_cooldown * fire_rate_mult


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.height = 0.9
	shape.radius = 0.45
	col.shape = shape
	col.position = Vector3(0, 0.45, 0)
	add_child(col)

	_body_mesh = MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.9, 0.55, 1.4)
	_body_mesh.mesh = body_mesh
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = _body_base_color
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(0.10, 0.04, 0.12)
	_body_mat.emission_energy_multiplier = 0.4
	_body_mesh.material_override = _body_mat
	_body_mesh.position = Vector3(0, 0.45, 0)
	add_child(_body_mesh)

	# Single eye centered on top of the head, glowing cyan.
	var eye := MeshInstance3D.new()
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.13
	eye_mesh.height = 0.26
	eye.mesh = eye_mesh
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = _eye_base_color
	_eye_mat.emission_enabled = true
	_eye_mat.emission = _eye_base_color
	_eye_mat.emission_energy_multiplier = 3.0
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.material_override = _eye_mat
	eye.position = Vector3(0.0, 0.82, -0.5)
	add_child(eye)

	# Legs: 4 short cylinders sticking out the sides.
	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = Color(0.10, 0.16, 0.08)
	for i in 4:
		var leg := MeshInstance3D.new()
		var leg_mesh := CylinderMesh.new()
		leg_mesh.height = 0.45
		leg_mesh.top_radius = 0.07
		leg_mesh.bottom_radius = 0.10
		leg.mesh = leg_mesh
		leg.material_override = leg_mat
		var sx2: float = -1.0 if (i % 2) == 0 else 1.0
		var sz: float = -0.45 if i < 2 else 0.45
		leg.position = Vector3(sx2 * 0.45, 0.22, sz)
		leg.rotation = Vector3(0, 0, sx2 * deg_to_rad(40.0))
		add_child(leg)

	# Pincers: pivots so they can open/close. Mesh inside is offset forward.
	var pincer_mat := StandardMaterial3D.new()
	pincer_mat.albedo_color = Color(0.32, 0.32, 0.36)
	pincer_mat.metallic = 0.6
	pincer_mat.roughness = 0.4
	for sx3 in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(sx3 * 0.20, 0.45, -0.65)
		add_child(pivot)
		var pincer := MeshInstance3D.new()
		var pinc_mesh := BoxMesh.new()
		pinc_mesh.size = Vector3(0.18, 0.18, 0.55)
		pincer.mesh = pinc_mesh
		pincer.material_override = pincer_mat
		# Anchor mesh so the pivot is at the BACK end of the pincer; mesh
		# extends forward (-Z). That way rotating the pivot around Y opens
		# and closes the tips.
		pincer.position = Vector3(0, 0, -0.275)
		pivot.add_child(pincer)
		if sx3 < 0.0:
			_pincer_l_pivot = pivot
		else:
			_pincer_r_pivot = pivot


func _apply_friendly_visuals() -> void:
	_body_base_color = Color(0.10, 0.45, 0.20)
	_eye_base_color = Color(0.40, 1.0, 0.50)
	if _body_mat != null:
		_body_mat.albedo_color = _body_base_color
		_body_mat.emission = _body_base_color
		_body_mat.emission_energy_multiplier = 0.6
	if _eye_mat != null:
		_eye_mat.albedo_color = _eye_base_color
		_eye_mat.emission = _eye_base_color


func _physics_process(delta: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		_update_hit_flash()
	if _dead:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")

	_target_update_timer -= delta
	var target_stale: bool = _target == null or not is_instance_valid(_target) or (_target.has_method("is_dead") and _target.is_dead())
	if target_stale or _target_update_timer <= 0.0:
		_target = _select_target()
		_target_update_timer = TARGET_UPDATE_INTERVAL

	var slow_factor: float = 0.25 if _slow_count > 0 else 1.0
	var dt: float = delta * slow_factor

	_animate_pincers(delta)

	if not is_on_floor():
		velocity.y -= gravity * delta

	if _target == null:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	match _state:
		State.WALK:
			_walk_toward_target(dt)
		State.WIND_UP:
			velocity.x = 0.0
			velocity.z = 0.0
			_face_target(dt, 5.0)
			_state_timer -= dt
			if _state_timer <= 0.0:
				_perform_bite()
		State.BITE:
			velocity.x = 0.0
			velocity.z = 0.0
			# Single-frame state; enter cooldown next tick.
			_state = State.COOLDOWN
			_state_timer = bite_cooldown
		State.GRAB_HOLD:
			velocity.x = 0.0
			velocity.z = 0.0
			_grab_remaining -= dt
			var grabbed_alive: bool = _grabbed_target != null and is_instance_valid(_grabbed_target)
			if not grabbed_alive or _grab_remaining <= 0.0:
				_release_grab()
				_state = State.COOLDOWN
				_state_timer = bite_cooldown
		State.COOLDOWN:
			_walk_toward_target(dt, 0.5)
			_state_timer -= dt
			if _state_timer <= 0.0:
				_state = State.WALK

	_check_stuck(delta)
	# Apply slow_factor to horizontal velocity AFTER all branches have written
	# to it (walk, drop_step, stuck recovery). Until now slow_count only scaled
	# state timers + turn rate, leaving crawlers moving at full speed inside a
	# time_slow_bubble.
	if slow_factor < 1.0:
		velocity.x *= slow_factor
		velocity.z *= slow_factor
	# Status: Frozen (mult 0) hard-stops the crawler in place, Chill (0.5) halves
	# its speed. Stacks multiplicatively with slow_factor.
	var status_mult: float = _status.speed_mult() if _status != null else 1.0
	if status_mult < 1.0:
		velocity.x *= status_mult
		velocity.z *= status_mult
	move_and_slide()
	_try_step_up()


func _walk_toward_target(dt: float, speed_scale: float = 1.0) -> void:
	if _target == null:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var target_pos: Vector3 = _target.global_position
	var to_target := target_pos - global_position
	var horiz_dist := Vector2(to_target.x, to_target.z).length()
	# Bite trigger when in close range + line-of-fire-ish. Shocked / Frozen
	# crawlers still walk toward you (movement is gated separately) but won't
	# windup a bite — the suppress is checked here so they sit at bite range
	# rather than queuing a swing that never lands.
	var can_attack: bool = _status == null or _status.can_attack()
	if can_attack and _state == State.WALK and horiz_dist <= bite_range and _bite_target_eligible(_target):
		_state = State.WIND_UP
		_state_timer = windup_time
		_pincer_l_target_deg = -PINCER_OPEN_DEG
		_pincer_r_target_deg = PINCER_OPEN_DEG
		_pincer_lerp_speed = PINCER_LERP_OPEN
		velocity.x = 0.0
		velocity.z = 0.0
		return
	_agent.target_position = target_pos
	if _agent.is_navigation_finished():
		# Navmesh edge case: target on a lower platform the navmesh couldn't
		# link (drop > agent_max_climb). Walk off the cliff toward the target
		# if there's reachable floor below.
		if _try_drop_step(target_pos, dt, speed_scale):
			return
		velocity.x = 0.0
		velocity.z = 0.0
		_face_target(dt, 5.0)
		return
	var next_pos: Vector3 = _agent.get_next_path_position()
	var move := next_pos - global_position
	move.y = 0.0
	if move.length() > 0.001:
		var n := move.normalized()
		var sep := _separation_velocity()
		velocity.x = n.x * speed * speed_scale + sep.x
		velocity.z = n.z * speed * speed_scale + sep.z
		_face_direction(Vector3(n.x, 0, n.z), dt, 5.0)
	else:
		velocity.x = 0.0
		velocity.z = 0.0


func _face_target(dt: float, lerp_rate: float) -> void:
	if _target == null:
		return
	var diff := _target.global_position - global_position
	diff.y = 0.0
	if diff.length_squared() < 0.0001:
		return
	_face_direction(diff.normalized(), dt, lerp_rate)


func _face_direction(dir: Vector3, dt: float, lerp_rate: float) -> void:
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clamp(dt * lerp_rate, 0.0, 1.0))


func _bite_target_eligible(t: Node) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if not t.has_method("take_damage"):
		return false
	if not is_friendly and t.is_in_group("player"):
		return true
	if not is_friendly and t.is_in_group("decoy"):
		return true
	# Allow hostile crawlers to bite friendly_enemy units (lets aggro retarget
	# actually result in damage instead of "stuck staring").
	if not is_friendly and t.is_in_group("friendly_enemy"):
		return true
	if is_friendly and t.is_in_group("hostile_enemy"):
		return true
	return false


func _perform_bite() -> void:
	# Snap pincers shut (visual).
	_pincer_l_target_deg = 0.0
	_pincer_r_target_deg = 0.0
	_pincer_lerp_speed = PINCER_LERP_SNAP
	# Sphere overlap test in front of the body to find a victim.
	var space := get_world_3d().direct_space_state
	var bite_pos := global_position + (-global_transform.basis.z) * 1.0 + Vector3(0, 0.6, 0)
	var shape := SphereShape3D.new()
	shape.radius = bite_check_radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis(), bite_pos)
	params.exclude = [self]
	params.collide_with_bodies = true
	params.collide_with_areas = true
	var hits := space.intersect_shape(params, 8)
	var bit_target: Node = null
	for h in hits:
		var c = h.get("collider")
		if c == null or not _bite_target_eligible(c):
			continue
		bit_target = c
		break
	if bit_target != null:
		# Player takes a source_pos for knockback; others take attacker for aggro.
		if bit_target.is_in_group("player"):
			bit_target.take_damage(bite_damage, global_position)
		else:
			bit_target.take_damage(bite_damage, self)
		# Try to grab if it's a player and not already grabbed.
		if bit_target.is_in_group("player") and bit_target.has_method("set_grabbed") and bit_target.has_method("is_grabbed"):
			if not bit_target.is_grabbed():
				bit_target.set_grabbed(self, grab_duration)
				_grabbed_target = bit_target
				_grab_remaining = grab_duration
				_state = State.GRAB_HOLD
				return
	_state = State.BITE


func _release_grab() -> void:
	if _grabbed_target != null and is_instance_valid(_grabbed_target) and _grabbed_target.has_method("release_grab"):
		_grabbed_target.release_grab(self)
	_grabbed_target = null
	_grab_remaining = 0.0
	_pincer_l_target_deg = 0.0
	_pincer_r_target_deg = 0.0
	_pincer_lerp_speed = PINCER_LERP_OPEN


func _select_target() -> Node3D:
	if is_friendly:
		return _find_closest_hostile()
	# Hostile targeting priority: decoy in range > sticky ally aggro > player.
	var closest_decoy: Node3D = null
	var closest_dist: float = INF
	for d in get_tree().get_nodes_in_group("decoy"):
		if not is_instance_valid(d):
			continue
		var dist: float = global_position.distance_to(d.global_position)
		if dist <= d.aggro_radius and dist < closest_dist:
			closest_decoy = d
			closest_dist = dist
	if closest_decoy != null:
		return closest_decoy
	if _aggro_target != null:
		if not is_instance_valid(_aggro_target) or (_aggro_target.has_method("is_dead") and _aggro_target.is_dead()):
			_aggro_target = null
		else:
			return _aggro_target
	return _player


func _find_closest_hostile() -> Node3D:
	var closest: Node3D = null
	var best: float = INF
	for h in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(h) or h == self:
			continue
		if h.has_method("is_dead") and h.is_dead():
			continue
		var dist: float = global_position.distance_to(h.global_position)
		if dist < best:
			closest = h
			best = dist
	return closest


func _separation_velocity() -> Vector3:
	# Soft push away from other crawlers so they spread out around the
	# target rather than colliding into a single pile.
	var sep := Vector3.ZERO
	for c in get_tree().get_nodes_in_group("enemy"):
		if c == self or not is_instance_valid(c):
			continue
		if not (c is EnemyCrawler):
			continue
		var diff: Vector3 = global_position - c.global_position
		diff.y = 0.0
		var d: float = diff.length()
		if d > 0.001 and d < SEPARATION_RADIUS:
			var weight: float = (SEPARATION_RADIUS - d) / SEPARATION_RADIUS
			sep += diff.normalized() * weight * speed * 0.6
	return sep


func _try_drop_step(target_pos: Vector3, dt: float, speed_scale: float) -> bool:
	var height_diff: float = global_position.y - target_pos.y
	if height_diff <= DROP_HEIGHT_THRESHOLD:
		return false
	var dir := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	if dir.length_squared() < 0.0001:
		return false
	var n := dir.normalized()
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 0.6, 0) + n * DROP_PROBE_FORWARD
	var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3(0, -DROP_PROBE_DEPTH, 0))
	query.exclude = [self]
	var result = space.intersect_ray(query)
	if result == null or not result.has("position"):
		return false
	# Drive horizontally toward the target so we walk off the edge naturally;
	# gravity pulls us down to the lower floor where the navmesh re-links.
	velocity.x = n.x * speed * speed_scale
	velocity.z = n.z * speed * speed_scale
	_face_direction(n, dt, 5.0)
	return true


func _try_step_up() -> void:
	# CharacterBody3D has no built-in step-up. After move_and_slide, if we
	# bumped a wall while trying to move, probe up + forward + down to find
	# the next floor and teleport onto it. This handles all single-step
	# transitions (h=N → h=N+1 ledges and 1-deep pit walls) regardless of
	# how the navmesh bake links them.
	if _state != State.WALK and _state != State.COOLDOWN:
		return
	if not is_on_wall():
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if horiz_speed < 0.5:
		return
	var forward := Vector3(velocity.x, 0, velocity.z).normalized()
	var space := get_world_3d().direct_space_state
	# Ceiling check: nothing directly above within step height.
	var up_origin := global_position + Vector3(0, 0.1, 0)
	var up_query := PhysicsRayQueryParameters3D.create(up_origin, up_origin + Vector3(0, STEP_UP_MAX, 0))
	up_query.exclude = [self]
	if space.intersect_ray(up_query):
		return
	# Forward at step-up height: must be clear (no wall taller than the step).
	var fwd_origin := global_position + Vector3(0, STEP_UP_MAX, 0)
	var fwd_end := fwd_origin + forward * STEP_UP_PROBE_DIST
	var fwd_query := PhysicsRayQueryParameters3D.create(fwd_origin, fwd_end)
	fwd_query.exclude = [self]
	if space.intersect_ray(fwd_query):
		return
	# Down probe to find the new floor at the step destination.
	var down_origin := fwd_end + Vector3(0, 0.05, 0)
	var down_end := down_origin + Vector3(0, -STEP_UP_MAX - 0.4, 0)
	var down_query := PhysicsRayQueryParameters3D.create(down_origin, down_end)
	down_query.exclude = [self]
	var result = space.intersect_ray(down_query)
	if result == null or not result.has("position"):
		return
	# Reject character bodies: hitting another crawler/player/bat would teleport
	# us onto its head, gravity drops us, repeat — that's the visible twitch when
	# crawlers cluster, since each pair is on collision_layer=1 and `is_on_wall()`
	# fires against neighbors. Step-up must land on static world geometry.
	var collider = result.get("collider")
	if collider is CharacterBody3D:
		return
	var new_y: float = result.position.y
	if new_y > global_position.y + 0.05 and new_y - global_position.y <= STEP_UP_MAX:
		global_position.y = new_y + 0.02


func _animate_pincers(delta: float) -> void:
	if _pincer_l_pivot != null:
		var current_l: float = rad_to_deg(_pincer_l_pivot.rotation.y)
		var new_l: float = lerpf(current_l, _pincer_l_target_deg, clamp(delta * _pincer_lerp_speed, 0.0, 1.0))
		_pincer_l_pivot.rotation.y = deg_to_rad(new_l)
	if _pincer_r_pivot != null:
		var current_r: float = rad_to_deg(_pincer_r_pivot.rotation.y)
		var new_r: float = lerpf(current_r, _pincer_r_target_deg, clamp(delta * _pincer_lerp_speed, 0.0, 1.0))
		_pincer_r_pivot.rotation.y = deg_to_rad(new_r)


# Stuck detector: when we haven't moved much for STUCK_TIME_THRESHOLD seconds,
# kick a recovery window where we drop the navmesh and chase XZ directly with
# periodic upward hops to clear small ledges (handles edge cases like wedged
# in a corner of a deep pit when bake fudges the connectivity).
func _check_stuck(delta: float) -> void:
	if _state != State.WALK and _state != State.COOLDOWN:
		_stuck_seconds = 0.0
		_stuck_recovery_timer = 0.0
		return
	_stuck_check_timer -= delta
	if _stuck_check_timer <= 0.0:
		var moved: float = global_position.distance_to(_last_position)
		if moved < STUCK_DISTANCE_THRESHOLD and _target != null:
			_stuck_seconds += STUCK_CHECK_INTERVAL
		else:
			_stuck_seconds = 0.0
		_last_position = global_position
		_stuck_check_timer = STUCK_CHECK_INTERVAL
	if _stuck_seconds >= STUCK_TIME_THRESHOLD and _stuck_recovery_timer <= 0.0:
		_stuck_recovery_timer = stuck_recovery_seconds
		_stuck_seconds = 0.0
	if _stuck_recovery_timer > 0.0:
		_stuck_recovery_timer -= delta
		if _target != null:
			var diff := _target.global_position - global_position
			diff.y = 0.0
			if diff.length_squared() > 0.0001:
				var n := diff.normalized()
				velocity.x = n.x * speed
				velocity.z = n.z * speed
				if is_on_floor():
					velocity.y = STUCK_HOP_VELOCITY


func take_damage(amount: int, attacker: Node = null) -> void:
	if _dead:
		return
	if not is_friendly and attacker != null and is_instance_valid(attacker) and attacker.is_in_group("friendly_enemy"):
		_aggro_target = attacker
	hp = max(hp - amount, 0)
	_spawn_damage_number(amount)
	_hit_flash_timer = HIT_FLASH_TIME
	_update_hit_flash()
	if hp <= 0:
		_die()


func _die() -> void:
	if _dead:
		return
	_dead = true
	hp = 0
	_release_grab()
	died.emit()
	queue_free()


func _spawn_damage_number(amount: int) -> void:
	var dn := Node3D.new()
	dn.set_script(DAMAGE_NUMBER_SCRIPT)
	get_parent().add_child(dn)
	dn.setup(amount, global_position + Vector3(0, 1.4, 0), Color(0.85, 0.95, 0.5))


func _update_hit_flash() -> void:
	var t: float = clamp(_hit_flash_timer / HIT_FLASH_TIME, 0.0, 1.0)
	var flash := Color(1.0, 1.0, 1.0)
	if _body_mat != null:
		_body_mat.albedo_color = _body_base_color.lerp(flash, t)
	if _eye_mat != null:
		_eye_mat.emission = _eye_base_color.lerp(flash, t)
