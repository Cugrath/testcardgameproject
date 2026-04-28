class_name PlayerController
extends CharacterBody3D

signal died
signal hp_changed(hp: int, max_hp: int)
signal ammo_changed
signal damaged(amount: int, source_pos: Vector3)

@export var speed: float = 8.0
@export var jump_velocity: float = 8.57
@export var gravity: float = 22.0
@export var mouse_sensitivity: float = 0.003
@export var max_hp: int = 100
@export var max_jumps: int = 2
@export var melee_damage: int = 40
@export var melee_range: float = 4.5
@export var melee_cone_half_angle_deg: float = 45.0
@export var melee_cooldown: float = 0.4
@export var knockback_speed: float = 6.0
@export var knockback_lockout: float = 0.18
@export var jump_cut_multiplier: float = 0.5

@export var grapple_speed: float = 30.0
@export var grapple_lockout: float = 0.4
@export var grapple_range: float = 50.0
@export var grapple_arrive_distance: float = 1.5
@export var grapple_above_offset: float = 2.0

@export var dash_speed: float = 28.0
@export var dash_duration: float = 0.18
@export var dash_cooldown: float = 0.8
@export var dash_jump_speed_mult: float = 1.4
@export var dash_jump_extend_to: float = 0.35

@export var wallrun_climb_speed: float = 1.5
@export var wallrun_min_speed: float = 4.0
@export var wallrun_check_distance: float = 0.7
@export var wallrun_camera_tilt_deg: float = 10.0
@export var walljump_push_speed: float = 6.0
@export var wallrun_cooldown: float = 0.3

@export var fov_dash_boost: float = 22.0
@export var fov_wallrun_boost: float = 14.0
@export var fov_grapple_boost: float = 18.0
@export var fov_lerp_speed: float = 8.0

@export var rifle_damage: int = 20
@export var rifle_cooldown: float = 0.15
@export var max_rifle_ammo: int = 60
@export var starting_rifle_ammo: int = 30

@export var shotgun_pellets: int = 8
@export var shotgun_damage_per_pellet: int = 10
@export var shotgun_cooldown: float = 0.6
@export var shotgun_half_angle_deg: float = 10.0
@export var max_shotgun_ammo: int = 16
@export var starting_shotgun_ammo: int = 8

@onready var camera: Camera3D = $Camera3D

const TRACER_SCRIPT := preload("res://scripts/tracer.gd")
const MELEE_SLASH_SCRIPT := preload("res://scripts/melee_slash.gd")
const IMPACT_SCRIPT := preload("res://scripts/impact_effect.gd")
const IMPACT_SURFACE_COLOR := Color(0.85, 0.78, 0.65, 0.9)
const IMPACT_ENEMY_COLOR := Color(1.0, 0.55, 0.45, 0.9)
const PLAYER_TRACER_COLOR := Color(1.0, 0.95, 0.3)
const SHOTGUN_TRACER_COLOR := Color(1.0, 0.55, 0.2)
const MELEE_TRACER_COLOR := Color(0.6, 0.9, 1.0)
const MELEE_TRACER_THICK: float = 0.18
const MELEE_TRACER_LIFETIME: float = 0.12
const MELEE_TRACER_ENERGY: float = 5.0
const SHOT_RANGE: float = 100.0

var hp: int
var rifle_ammo: int
var shotgun_ammo: int

var _jumps_used: int = 0
var _melee_timer: float = 0.0
var _rifle_timer: float = 0.0
var _shotgun_timer: float = 0.0
var _knockback_timer: float = 0.0
var _highlighted_anchor: Node = null
var _grapple_highlight_timer: float = 0.0
const GRAPPLE_HIGHLIGHT_INTERVAL: float = 0.08
var _is_grappling: bool = false
var _grapple_target_pos: Vector3 = Vector3.ZERO
var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO
var _dash_jumped: bool = false
var _is_wallrunning: bool = false
var _wall_normal: Vector3 = Vector3.ZERO
var _wall_run_dir: Vector3 = Vector3.ZERO
var _wallrun_cooldown_timer: float = 0.0
var _default_fov: float = 75.0
var _grabber: Node = null
var _grab_timer: float = 0.0


func is_grabbed() -> bool:
	return _grab_timer > 0.0 and _grabber != null and is_instance_valid(_grabber)


func set_grabbed(grabber: Node, duration: float) -> void:
	# Crawler-style hold: lock movement but allow aim + shoot + melee.
	# Auto-releases when duration elapses or grabber dies/invalidates.
	if hp <= 0:
		return
	_grabber = grabber
	_grab_timer = max(_grab_timer, duration)
	# Cancel mobility states so we don't keep momentum during the hold.
	_is_grappling = false
	_dash_timer = 0.0
	if _is_wallrunning:
		_exit_wallrun()
	velocity = Vector3.ZERO


func release_grab(grabber: Node = null) -> void:
	if grabber != null and grabber != _grabber:
		return
	_grabber = null
	_grab_timer = 0.0


func _ready() -> void:
	hp = max_hp
	rifle_ammo = starting_rifle_ammo
	shotgun_ammo = starting_shotgun_ammo
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hp_changed.emit(hp, max_hp)
	ammo_changed.emit()
	if camera != null:
		_default_fov = camera.fov


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera.rotate_x(-event.relative.y * mouse_sensitivity)
		camera.rotation.x = clamp(camera.rotation.x, -PI / 2.0 + 0.05, PI / 2.0 - 0.05)
	elif event.is_action_pressed("melee") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_melee()
	elif event.is_action_pressed("grapple") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_try_grapple()
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if _melee_timer > 0.0:
		_melee_timer -= delta
	if _rifle_timer > 0.0:
		_rifle_timer -= delta
	if _shotgun_timer > 0.0:
		_shotgun_timer -= delta
	if _knockback_timer > 0.0:
		_knockback_timer -= delta
	if _dash_cooldown_timer > 0.0:
		_dash_cooldown_timer -= delta
	if _dash_timer > 0.0:
		_dash_timer -= delta
	if _wallrun_cooldown_timer > 0.0:
		_wallrun_cooldown_timer -= delta

	# Grab lock takes priority over movement: shooting + look still allowed.
	if _grab_timer > 0.0:
		_grab_timer -= delta
		if _grabber == null or not is_instance_valid(_grabber) or (_grabber.has_method("is_dead") and _grabber.is_dead()):
			release_grab()
		elif _grab_timer <= 0.0:
			release_grab()
	if is_grabbed():
		velocity = Vector3.ZERO
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if Input.is_action_pressed("shoot") and _rifle_timer <= 0.0:
				_fire_rifle()
			if Input.is_action_pressed("shotgun") and _shotgun_timer <= 0.0:
				_fire_shotgun()
		move_and_slide()
		_update_camera_roll(delta)
		_update_camera_fov(delta)
		return

	var grounded := is_on_floor()
	if grounded:
		_jumps_used = 0
		if _is_wallrunning:
			_exit_wallrun()

	if Input.is_action_just_pressed("dash") and _dash_cooldown_timer <= 0.0 and not _is_grappling:
		if _is_wallrunning:
			_exit_wallrun()
		_start_dash()

	if Input.is_action_just_pressed("jump"):
		if _is_grappling:
			_is_grappling = false
			velocity.y = jump_velocity
			_jumps_used = 1
		elif _is_wallrunning:
			_wall_jump()
		elif _dash_timer > 0.0 and not _dash_jumped:
			_dash_jumped = true
			velocity.y = jump_velocity
			_jumps_used += 1
			_dash_timer = maxf(_dash_timer, dash_jump_extend_to)
		elif _jumps_used < max_jumps:
			velocity.y = jump_velocity
			_jumps_used += 1
	if Input.is_action_just_released("jump") and velocity.y > 0.0 and not _is_grappling and _dash_timer <= 0.0 and not _is_wallrunning:
		velocity.y *= jump_cut_multiplier

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Input.is_action_pressed("shoot") and _rifle_timer <= 0.0:
			_fire_rifle()
		if Input.is_action_pressed("shotgun") and _shotgun_timer <= 0.0:
			_fire_shotgun()

	if not _is_wallrunning and not _is_grappling and _dash_timer <= 0.0 and not grounded and _wallrun_cooldown_timer <= 0.0:
		_try_start_wallrun()

	if _is_grappling:
		_process_grapple()
	elif _dash_timer > 0.0:
		_process_dash(delta)
	elif _is_wallrunning:
		_process_wallrun()
	else:
		if not grounded:
			velocity.y -= gravity * delta
		if _knockback_timer <= 0.0:
			var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
			var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
			velocity.x = direction.x * speed
			velocity.z = direction.z * speed
	move_and_slide()
	_update_camera_roll(delta)
	_update_camera_fov(delta)
	_grapple_highlight_timer -= delta
	if _grapple_highlight_timer <= 0.0:
		_update_grapple_highlight()
		_grapple_highlight_timer = GRAPPLE_HIGHLIGHT_INTERVAL


func _process_dash(delta: float) -> void:
	var horizontal_speed: float = dash_speed
	if _dash_jumped:
		horizontal_speed *= dash_jump_speed_mult
	velocity.x = _dash_dir.x * horizontal_speed
	velocity.z = _dash_dir.z * horizontal_speed
	if _dash_jumped:
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0


func _try_start_wallrun() -> void:
	var horizontal_vel := Vector3(velocity.x, 0, velocity.z)
	var hspeed := horizontal_vel.length()
	if hspeed < wallrun_min_speed:
		return
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var local_input := Vector3(input_dir.x, 0, input_dir.y)
	if local_input.length_squared() < 0.001:
		return
	var world_input := (transform.basis * local_input).normalized()
	var vel_norm := horizontal_vel / hspeed
	if world_input.dot(vel_norm) < 0.3:
		return
	var space := get_world_3d().direct_space_state
	var origin := global_position
	var right_dir := transform.basis.x
	var sides := [right_dir, -right_dir]
	for side_dir in sides:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + side_dir * wallrun_check_distance)
		query.exclude = [self]
		query.collide_with_areas = false
		var result := space.intersect_ray(query)
		if not result or not result.has("normal"):
			continue
		var n: Vector3 = result.normal
		if absf(n.y) > 0.3:
			continue
		var hn := Vector3(n.x, 0, n.z).normalized()
		if absf(vel_norm.dot(hn)) > 0.5:
			continue
		var tangent := vel_norm - vel_norm.dot(hn) * hn
		if tangent.length_squared() < 0.001:
			continue
		_wall_normal = hn
		_wall_run_dir = tangent.normalized()
		_is_wallrunning = true
		return


func _process_wallrun() -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var local_input := Vector3(input_dir.x, 0, input_dir.y)
	if local_input.length_squared() < 0.001:
		_exit_wallrun()
		return
	var world_input := (transform.basis * local_input).normalized()
	if world_input.dot(_wall_run_dir) < 0.3:
		_exit_wallrun()
		return
	var space := get_world_3d().direct_space_state
	var origin := global_position
	var to := origin - _wall_normal * (wallrun_check_distance + 0.4)
	var query := PhysicsRayQueryParameters3D.create(origin, to)
	query.exclude = [self]
	query.collide_with_areas = false
	var result := space.intersect_ray(query)
	if not result or not result.has("normal"):
		_exit_wallrun()
		return
	var hn := Vector3(result.normal.x, 0, result.normal.z).normalized()
	_wall_normal = hn
	var tangent := _wall_run_dir - _wall_run_dir.dot(_wall_normal) * _wall_normal
	if tangent.length_squared() > 0.001:
		_wall_run_dir = tangent.normalized()
	velocity.x = _wall_run_dir.x * speed
	velocity.z = _wall_run_dir.z * speed
	velocity.y = wallrun_climb_speed


func _wall_jump() -> void:
	velocity.y = jump_velocity
	velocity.x = _wall_run_dir.x * speed * 0.5 + _wall_normal.x * walljump_push_speed
	velocity.z = _wall_run_dir.z * speed * 0.5 + _wall_normal.z * walljump_push_speed
	_jumps_used = 1
	_is_wallrunning = false
	_wallrun_cooldown_timer = wallrun_cooldown


func _exit_wallrun() -> void:
	_is_wallrunning = false
	_wallrun_cooldown_timer = wallrun_cooldown


func _update_camera_roll(delta: float) -> void:
	if camera == null:
		return
	var target: float = 0.0
	if _is_wallrunning:
		var local_normal: Vector3 = transform.basis.inverse() * _wall_normal
		target = -deg_to_rad(wallrun_camera_tilt_deg) * signf(local_normal.x)
	camera.rotation.z = lerpf(camera.rotation.z, target, delta * 8.0)


func _update_camera_fov(delta: float) -> void:
	if camera == null:
		return
	var target: float = _default_fov
	if _is_grappling:
		target = _default_fov + fov_grapple_boost
	elif _dash_timer > 0.0:
		target = _default_fov + fov_dash_boost
	elif _is_wallrunning:
		target = _default_fov + fov_wallrun_boost
	camera.fov = lerpf(camera.fov, target, delta * fov_lerp_speed)


func _start_dash() -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var local_dir := Vector3(input_dir.x, 0, input_dir.y)
	if local_dir.length_squared() < 0.001:
		local_dir = Vector3(0, 0, -1)
	else:
		local_dir = local_dir.normalized()
	var world_dir := (transform.basis * local_dir)
	world_dir.y = 0.0
	if world_dir.length_squared() < 0.0001:
		return
	_dash_dir = world_dir.normalized()
	_dash_timer = dash_duration
	_dash_cooldown_timer = dash_cooldown
	_dash_jumped = false
	_knockback_timer = 0.0


func _process_grapple() -> void:
	var diff: Vector3 = _grapple_target_pos - global_position
	if diff.length() <= grapple_arrive_distance:
		_is_grappling = false
		return
	velocity = diff.normalized() * grapple_speed


func _update_grapple_highlight() -> void:
	if camera == null:
		return
	var space := get_world_3d().direct_space_state
	var from := camera.global_position
	var to := from + (-camera.global_transform.basis.z) * grapple_range
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self]
	query.collide_with_areas = false
	var result := space.intersect_ray(query)
	var anchor: Node = null
	if result and result.has("collider"):
		var c = result.collider
		if c != null and c.is_in_group("grapple_anchor"):
			anchor = c
	if anchor == _highlighted_anchor:
		return
	if _highlighted_anchor != null and is_instance_valid(_highlighted_anchor) and _highlighted_anchor.has_method("set_highlighted"):
		_highlighted_anchor.set_highlighted(false)
	_highlighted_anchor = anchor
	if _highlighted_anchor != null and _highlighted_anchor.has_method("set_highlighted"):
		_highlighted_anchor.set_highlighted(true)


func _try_grapple() -> void:
	if _is_grappling:
		_is_grappling = false
		return
	if _highlighted_anchor == null or not is_instance_valid(_highlighted_anchor):
		return
	if _is_wallrunning:
		_exit_wallrun()
	var anchor_pos: Vector3 = (_highlighted_anchor as Node3D).global_position
	_grapple_target_pos = anchor_pos + Vector3(0, grapple_above_offset, 0)
	_is_grappling = true
	_knockback_timer = 0.0


func _fire_rifle() -> void:
	# Per-fight weapon overrides — set by the GRENADE_LAUNCHER / TESLA_RIFLE
	# cards. Each routes the rifle button to its alternate fire path.
	if GameState.grenade_launcher_active:
		_fire_grenade()
		return
	if GameState.tesla_rifle_active:
		_fire_tesla_beam()
		return
	if rifle_ammo <= 0:
		return
	rifle_ammo -= 1
	_rifle_timer = rifle_cooldown
	ammo_changed.emit()
	var aim_from := camera.global_position
	var forward := -camera.global_transform.basis.z
	var hit_point := _hitscan(aim_from, forward, rifle_damage)
	var tracer_from := aim_from + forward * 0.3
	_spawn_tracer(tracer_from, hit_point, PLAYER_TRACER_COLOR)


const GRENADE_PROJECTILE_SCRIPT := preload("res://scripts/grenade_projectile.gd")
const GRENADE_AMMO_COST: int = 4
# Tuned for arena-scale lobs: peak ~1.2m above muzzle, range ~15m. Old values
# (25 m/s, 35°) launched the grenade ~10m up and ~60m far which felt like a mortar.
const GRENADE_LAUNCH_SPEED: float = 16.0
const GRENADE_PITCH_DEG: float = 18.0

const TESLA_BEAM_COOLDOWN: float = 0.06    # ~16 ticks/sec when held
const TESLA_BEAM_TRACER_COLOR := Color(0.55, 0.85, 1.00)
var _tesla_tick_count: int = 0


func _fire_grenade() -> void:
	if rifle_ammo < GRENADE_AMMO_COST:
		return
	rifle_ammo -= GRENADE_AMMO_COST
	_rifle_timer = rifle_cooldown * 3.0  # heavier weapon, slower follow-up
	ammo_changed.emit()
	var aim_from := camera.global_position + (-camera.global_transform.basis.z) * 0.5
	var cam_basis := camera.global_transform.basis
	var forward := -cam_basis.z
	# Arc upward by GRENADE_PITCH_DEG so it lobs toward the target.
	var pitch_rad := deg_to_rad(GRENADE_PITCH_DEG)
	var launch_dir: Vector3 = (forward * cos(pitch_rad) + Vector3.UP * sin(pitch_rad)).normalized()
	var grenade = GRENADE_PROJECTILE_SCRIPT.new()
	grenade.damage = GameState.grenade_launcher_damage
	grenade.blast_radius = GameState.grenade_launcher_blast_radius
	get_tree().current_scene.add_child(grenade)
	grenade.global_position = aim_from
	# Exclude the player from the grenade's collisions so it can't detonate on
	# our own capsule the moment it spawns — without this it falls + booms at
	# our feet immediately.
	grenade.ignore_collisions_with(self)
	grenade.linear_velocity = launch_dir * GRENADE_LAUNCH_SPEED


# Fast-firing beam mode — held LMB triggers this once per TESLA_BEAM_COOLDOWN.
# Ammo is consumed every Nth tick (configurable via GameState) so it lasts a
# while compared to the regular rifle.
func _fire_tesla_beam() -> void:
	if rifle_ammo <= 0:
		return
	_rifle_timer = TESLA_BEAM_COOLDOWN
	_tesla_tick_count += 1
	# Only consume ammo every Nth fire so the beam feels cheap.
	var n: int = max(1, GameState.tesla_rifle_ammo_per_n_ticks)
	if _tesla_tick_count % n == 0:
		rifle_ammo -= 1
		ammo_changed.emit()
	var aim_from := camera.global_position
	var forward := -camera.global_transform.basis.z
	var dmg: int = GameState.tesla_rifle_damage
	var hit_point := _hitscan(aim_from, forward, dmg)
	var tracer_from := aim_from + forward * 0.3
	_spawn_tracer(tracer_from, hit_point, TESLA_BEAM_TRACER_COLOR, 0.08, 0.08, 5.0)


func _fire_shotgun() -> void:
	if shotgun_ammo <= 0:
		return
	shotgun_ammo -= 1
	_shotgun_timer = shotgun_cooldown
	ammo_changed.emit()
	var aim_from := camera.global_position
	var cam_basis := camera.global_transform.basis
	var forward := -cam_basis.z
	var right := cam_basis.x
	var up := cam_basis.y
	var half_angle := deg_to_rad(shotgun_half_angle_deg)
	var tracer_from := aim_from + forward * 0.3
	var center_hit := _hitscan(aim_from, forward, shotgun_damage_per_pellet, 0.25)
	_spawn_tracer(tracer_from, center_hit, SHOTGUN_TRACER_COLOR, 0.05, 0.1, 4.0)
	for i in shotgun_pellets:
		var theta := randf() * TAU
		var r := tan(half_angle) * sqrt(randf())
		var dir := (forward + right * cos(theta) * r + up * sin(theta) * r).normalized()
		var hit_point := _hitscan(aim_from, dir, shotgun_damage_per_pellet, 0.25)
		_spawn_tracer(tracer_from, hit_point, SHOTGUN_TRACER_COLOR, 0.05, 0.1, 4.0)


func _hitscan(from: Vector3, dir: Vector3, damage: int, impact_scale: float = 0.5) -> Vector3:
	var space := get_world_3d().direct_space_state
	var endpoint := from + dir * SHOT_RANGE
	var query := PhysicsRayQueryParameters3D.create(from, endpoint)
	query.exclude = [self]
	query.collide_with_areas = true
	var result := space.intersect_ray(query)
	if result and result.has("collider"):
		var hit = result.collider
		var hit_enemy: bool = hit != null and hit.has_method("take_damage")
		if hit_enemy:
			hit.take_damage(damage)
		var normal: Vector3 = result.get("normal", Vector3.UP)
		var pos: Vector3 = result.position + normal * 0.02
		var color: Color = IMPACT_ENEMY_COLOR if hit_enemy else IMPACT_SURFACE_COLOR
		_spawn_impact(pos, color, impact_scale)
		return result.position
	return endpoint


func _spawn_impact(world_pos: Vector3, color: Color, max_scale: float) -> void:
	var fx := Node3D.new()
	fx.set_script(IMPACT_SCRIPT)
	get_parent().add_child(fx)
	fx.setup(world_pos, color, max_scale)


func _melee() -> void:
	if _melee_timer > 0.0:
		return
	_melee_timer = melee_cooldown
	var origin := camera.global_position
	var cam_basis := camera.global_transform.basis
	var forward := -cam_basis.z
	var right := cam_basis.x
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = melee_range
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis(), origin)
	params.exclude = [self]
	params.collide_with_bodies = true
	params.collide_with_areas = true
	# Bigger cap so enemies aren't filtered out when many floor/wall
	# colliders fall inside the (now 4.5m) sphere — saturation at 16 was
	# why melee stopped registering damage after the range bump.
	var hits := space.intersect_shape(params, 64)
	var seen: Dictionary = {}
	var cone_half := deg_to_rad(melee_cone_half_angle_deg)
	for h in hits:
		var c = h.get("collider")
		if c == null or seen.has(c):
			continue
		seen[c] = true
		if not c.has_method("take_damage"):
			continue
		var diff: Vector3 = c.global_position - origin
		var dist := diff.length()
		if dist > melee_range or dist < 0.001:
			continue
		if forward.angle_to(diff / dist) > cone_half:
			continue
		c.take_damage(melee_damage)
	_spawn_melee_slash(origin, forward, right, cone_half)


func _spawn_melee_slash(origin: Vector3, forward: Vector3, right: Vector3, half_angle_rad: float) -> void:
	var slash := MeshInstance3D.new()
	slash.set_script(MELEE_SLASH_SCRIPT)
	get_parent().add_child(slash)
	slash.setup(origin, forward, right, camera.global_transform.basis.y, melee_range, half_angle_rad, MELEE_TRACER_COLOR)


func _spawn_tracer(from: Vector3, to: Vector3, color: Color, thickness: float = 0.04, lifetime: float = 0.08, energy: float = 4.0) -> void:
	var tracer := Node3D.new()
	tracer.set_script(TRACER_SCRIPT)
	get_parent().add_child(tracer)
	tracer.setup(from, to, color, thickness, lifetime, energy)


func take_damage(amount: int, source_pos: Vector3 = Vector3.ZERO) -> void:
	if hp <= 0:
		return
	hp = max(hp - amount, 0)
	hp_changed.emit(hp, max_hp)
	damaged.emit(amount, source_pos)
	var push := global_position - source_pos
	push.y = 0.0
	if push.length_squared() > 0.0001:
		push = push.normalized() * knockback_speed
		velocity.x = push.x
		velocity.z = push.z
		_knockback_timer = knockback_lockout
	if hp <= 0:
		died.emit()


func heal(amount: int) -> void:
	hp = min(hp + amount, max_hp)
	hp_changed.emit(hp, max_hp)


func add_ammo(rifle: int, shotgun: int) -> void:
	rifle_ammo = clampi(rifle_ammo + rifle, 0, max_rifle_ammo)
	shotgun_ammo = clampi(shotgun_ammo + shotgun, 0, max_shotgun_ammo)
	ammo_changed.emit()


# Banner buffs: multiplicative overlays applied while inside the banner aura.
# clear_banner_buff is given the same multipliers so it can divide them back
# out — the banner stores them at apply time, so the values match at exit.
func apply_banner_buff(speed_mult: float, damage_mult: float, fire_rate_mult: float) -> void:
	speed = speed * speed_mult
	melee_damage = int(round(melee_damage * damage_mult))
	rifle_damage = int(round(rifle_damage * damage_mult))
	rifle_cooldown = rifle_cooldown / fire_rate_mult
	shotgun_cooldown = shotgun_cooldown / fire_rate_mult


func clear_banner_buff(speed_mult: float, damage_mult: float, fire_rate_mult: float) -> void:
	speed = speed / speed_mult
	melee_damage = int(round(melee_damage / damage_mult))
	rifle_damage = int(round(rifle_damage / damage_mult))
	rifle_cooldown = rifle_cooldown * fire_rate_mult
	shotgun_cooldown = shotgun_cooldown * fire_rate_mult
