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

# Visible dummy gun mounted to the camera. Tracers + projectiles spawn at the
# muzzle but the aim ray still originates from the camera (convergent fire) so
# shots land where the crosshair points.
const GUN_OFFSET := Vector3(0.35, -0.25, -0.6)
const GUN_SIZE := Vector3(0.12, 0.12, 0.55)
const GUN_BARREL_LENGTH: float = 0.25
const GUN_BODY_COLOR := Color(0.30, 0.31, 0.36)
const GUN_BARREL_COLOR := Color(0.18, 0.18, 0.20)

# Recoil: every fire pushes the gun back along +Z (toward the camera) and tips
# the muzzle up; both decay back to rest. Per-weapon strength is set at the
# fire call site.
const RECOIL_RECOVER_RATE: float = 22.0
const RECOIL_MAX_Z: float = 0.16
const RECOIL_MAX_PITCH: float = 0.18

# Damage overlay: as HP drops the screen gains a red tint.
const DAMAGE_TINT_COLOR := Color(0.85, 0.05, 0.05)
const DAMAGE_TINT_MAX_ALPHA: float = 0.45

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
var _banner_damage_mult: float = 1.0
# Set by VictorySequence during the post-fight rapture. Disables input, gravity,
# and physics-y movement; allows the sequence to set velocity directly so the
# player floats upward through move_and_slide.
var _celebrating: bool = false
var _gun: Node3D
var _gun_muzzle: Node3D
# Camera shake — driven by external triggers (boss slams, etc) via shake_camera.
const CAMERA_REST_OFFSET := Vector3(0, 1.6, 0)
var _shake_strength: float = 0.0
var _shake_decay: float = 0.0
var _gun_recoil_z: float = 0.0
var _gun_recoil_pitch: float = 0.0
var _damage_layer: CanvasLayer
var _damage_overlay: ColorRect


func is_grabbed() -> bool:
	return _grab_timer > 0.0 and _grabber != null and is_instance_valid(_grabber)


# Where projectiles + turret aim should target on this entity (offset from
# global_position). Player chest = 1.5m above feet, near the camera.
func aim_height() -> float:
	return 1.5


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


func set_celebrating(value: bool) -> void:
	_celebrating = value
	if value:
		# Drop any active mobility states so the rapture starts cleanly.
		release_grab()
		_is_grappling = false
		_dash_timer = 0.0
		if _is_wallrunning:
			_exit_wallrun()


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
		_build_gun()
	_build_damage_overlay()
	# Catches every HP path — direct take_damage, heal(), and the late
	# re-emission inside GameState.apply_to_player() at fight start.
	hp_changed.connect(_on_hp_changed_for_tint)
	_refresh_damage_overlay()


func _build_gun() -> void:
	_gun = Node3D.new()
	_gun.position = GUN_OFFSET
	camera.add_child(_gun)
	# Body (grip): box centered behind the barrel.
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = GUN_SIZE
	body.mesh = body_mesh
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = GUN_BODY_COLOR
	body_mat.metallic = 0.4
	body_mat.roughness = 0.55
	body.material_override = body_mat
	# Box is centered at z=-size.z/2 so the back of the body sits at the gun
	# root (camera-space (0,0,0)) and the front face is at z=-size.z.
	body.position = Vector3(0, 0, -GUN_SIZE.z * 0.5)
	_gun.add_child(body)
	# Barrel: thin cylinder protruding from the front of the body.
	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.025
	barrel_mesh.bottom_radius = 0.025
	barrel_mesh.height = GUN_BARREL_LENGTH
	barrel.mesh = barrel_mesh
	var barrel_mat := StandardMaterial3D.new()
	barrel_mat.albedo_color = GUN_BARREL_COLOR
	barrel_mat.metallic = 0.7
	barrel_mat.roughness = 0.3
	barrel.material_override = barrel_mat
	# Cylinders point along +Y by default — rotate to point along -Z (forward).
	barrel.rotation = Vector3(deg_to_rad(90.0), 0, 0)
	barrel.position = Vector3(0, 0, -GUN_SIZE.z - GUN_BARREL_LENGTH * 0.5)
	_gun.add_child(barrel)
	# Muzzle marker at the very tip of the barrel — used as the spawn origin
	# for tracers and projectiles.
	_gun_muzzle = Node3D.new()
	_gun_muzzle.position = Vector3(0, 0, -GUN_SIZE.z - GUN_BARREL_LENGTH)
	_gun.add_child(_gun_muzzle)


func _muzzle_world_pos() -> Vector3:
	if _gun_muzzle != null and is_instance_valid(_gun_muzzle):
		return _gun_muzzle.global_position
	return camera.global_position


func _kick_gun(z_strength: float, pitch_strength: float) -> void:
	_gun_recoil_z = clampf(_gun_recoil_z + z_strength, 0.0, RECOIL_MAX_Z)
	_gun_recoil_pitch = clampf(_gun_recoil_pitch + pitch_strength, 0.0, RECOIL_MAX_PITCH)


func shake_camera(strength: float, duration: float) -> void:
	# Take the maximum so a fresh hit while still shaking doesn't weaken the kick.
	_shake_strength = max(_shake_strength, strength)
	_shake_decay = max(_shake_decay, strength / max(0.05, duration))


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_strength <= 0.0:
		return
	var off := Vector3(
		randf_range(-_shake_strength, _shake_strength),
		randf_range(-_shake_strength, _shake_strength),
		randf_range(-_shake_strength, _shake_strength)
	)
	camera.position = CAMERA_REST_OFFSET + off
	_shake_strength = max(0.0, _shake_strength - _shake_decay * delta)
	if _shake_strength <= 0.0:
		camera.position = CAMERA_REST_OFFSET
		_shake_decay = 0.0


func _update_recoil(delta: float) -> void:
	if _gun == null or not is_instance_valid(_gun):
		return
	# Early exit when both recoil channels have converged to rest — most frames
	# fall here, so skipping the property writes is the cheapest possible path.
	if _gun_recoil_z < 0.0005 and _gun_recoil_pitch < 0.0005:
		if _gun_recoil_z != 0.0 or _gun_recoil_pitch != 0.0:
			# Snap to exact zero once + write rest pose, then stay quiet.
			_gun_recoil_z = 0.0
			_gun_recoil_pitch = 0.0
			_gun.position = GUN_OFFSET
			_gun.rotation = Vector3.ZERO
		return
	var t: float = clampf(delta * RECOIL_RECOVER_RATE, 0.0, 1.0)
	_gun_recoil_z = lerpf(_gun_recoil_z, 0.0, t)
	_gun_recoil_pitch = lerpf(_gun_recoil_pitch, 0.0, t)
	_gun.position = GUN_OFFSET + Vector3(0, 0, _gun_recoil_z)
	# Positive X rotation tilts the muzzle (-Z) up toward +Y → reads as kickback.
	_gun.rotation = Vector3(_gun_recoil_pitch, 0, 0)


func _build_damage_overlay() -> void:
	_damage_layer = CanvasLayer.new()
	# Above gameplay HUD (which sits at default layer 1) but well below any
	# modal/menu overlays.
	_damage_layer.layer = 5
	add_child(_damage_layer)
	_damage_overlay = ColorRect.new()
	_damage_overlay.anchor_right = 1.0
	_damage_overlay.anchor_bottom = 1.0
	_damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c: Color = DAMAGE_TINT_COLOR
	c.a = 0.0
	_damage_overlay.color = c
	_damage_layer.add_child(_damage_overlay)


func _on_hp_changed_for_tint(_h: int, _mh: int) -> void:
	_refresh_damage_overlay()


func _refresh_damage_overlay() -> void:
	if _damage_overlay == null or not is_instance_valid(_damage_overlay):
		return
	var ratio: float = clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0)
	# Tint stays clear above half HP, then ramps linearly from 0 at 50% to full
	# DAMAGE_TINT_MAX_ALPHA at 0%.
	var t: float = clampf((0.5 - ratio) * 2.0, 0.0, 1.0)
	var c: Color = DAMAGE_TINT_COLOR
	c.a = t * DAMAGE_TINT_MAX_ALPHA
	_damage_overlay.color = c


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if _celebrating:
		# Swallow input during the rapture so the auto-pitch + spin aren't
		# fought by the user.
		return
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
	_update_recoil(delta)
	_update_camera_shake(delta)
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

	# Rapture override — VictorySequence sets velocity each frame, we just
	# move + render. No input, no gravity, no grab-handling.
	if _celebrating:
		move_and_slide()
		_update_camera_roll(delta)
		_update_camera_fov(delta)
		return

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
	_kick_gun(0.04, 0.05)
	var aim_from := camera.global_position
	var forward := -camera.global_transform.basis.z
	var hit_point := _hitscan(aim_from, forward, rifle_damage)
	_spawn_tracer(_muzzle_world_pos(), hit_point, PLAYER_TRACER_COLOR)


const GRENADE_PROJECTILE_SCRIPT := preload("res://scripts/grenade_projectile.gd")
const GRENADE_AMMO_COST: int = 4
# Tuned for arena-scale lobs: peak ~1.2m above muzzle, range ~15m. Old values
# (25 m/s, 35°) launched the grenade ~10m up and ~60m far which felt like a mortar.
const GRENADE_LAUNCH_SPEED: float = 16.0
const GRENADE_PITCH_DEG: float = 18.0

const TESLA_BEAM_COOLDOWN: float = 0.06    # ~16 ticks/sec when held
const TESLA_BEAM_TRACER_COLOR := Color(0.55, 0.85, 1.00)
var _tesla_tick_count: int = 0

# Flamethrower: the SHOTGUN card path swaps to this when flamethrower_active is
# set. Held RMB sprays a cone every FLAME_COOLDOWN seconds; ammo is consumed
# every Nth tick (configured in GameState).
const FLAME_COOLDOWN: float = 0.06       # ~16 ticks/sec when held
const FLAME_BURST_SCRIPT := preload("res://scripts/flame_burst.gd")
var _flame_tick_count: int = 0


func _fire_grenade() -> void:
	if rifle_ammo < GRENADE_AMMO_COST:
		return
	rifle_ammo -= GRENADE_AMMO_COST
	_rifle_timer = rifle_cooldown * 3.0  # heavier weapon, slower follow-up
	ammo_changed.emit()
	_kick_gun(0.13, 0.14)
	var cam_basis := camera.global_transform.basis
	var forward := -cam_basis.z
	# Arc upward by GRENADE_PITCH_DEG so it lobs toward the target.
	var pitch_rad := deg_to_rad(GRENADE_PITCH_DEG)
	var launch_dir: Vector3 = (forward * cos(pitch_rad) + Vector3.UP * sin(pitch_rad)).normalized()
	var grenade = GRENADE_PROJECTILE_SCRIPT.new()
	grenade.damage = int(round(GameState.grenade_launcher_damage * _banner_damage_mult))
	grenade.blast_radius = GameState.grenade_launcher_blast_radius
	get_tree().current_scene.add_child(grenade)
	grenade.global_position = _muzzle_world_pos()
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
	# Tiny per-tick jitter — held fire stacks but the cap keeps it from drifting.
	_kick_gun(0.012, 0.015)
	# Only consume ammo every Nth fire so the beam feels cheap.
	var n: int = max(1, GameState.tesla_rifle_ammo_per_n_ticks)
	if _tesla_tick_count % n == 0:
		rifle_ammo -= 1
		ammo_changed.emit()
	var aim_from := camera.global_position
	var forward := -camera.global_transform.basis.z
	var dmg: int = int(round(GameState.tesla_rifle_damage * _banner_damage_mult * GameState.electric_damage_mult))
	var hit_point := _hitscan(aim_from, forward, dmg)
	_spawn_tracer(_muzzle_world_pos(), hit_point, TESLA_BEAM_TRACER_COLOR, 0.08, 0.04, 5.0)


func _fire_shotgun() -> void:
	# Per-fight weapon override: FLAMETHROWER card replaces the shotgun for the
	# duration of the fight, routing RMB to a continuous cone-of-fire spray.
	if GameState.flamethrower_active:
		_fire_flamethrower()
		return
	if shotgun_ammo <= 0:
		return
	shotgun_ammo -= 1
	_shotgun_timer = shotgun_cooldown
	ammo_changed.emit()
	_kick_gun(0.10, 0.10)
	var aim_from := camera.global_position
	var cam_basis := camera.global_transform.basis
	var forward := -cam_basis.z
	var right := cam_basis.x
	var up := cam_basis.y
	var half_angle := deg_to_rad(shotgun_half_angle_deg)
	var tracer_from := _muzzle_world_pos()
	var center_hit := _hitscan(aim_from, forward, shotgun_damage_per_pellet, 0.25)
	_spawn_tracer(tracer_from, center_hit, SHOTGUN_TRACER_COLOR, 0.05, 0.05, 4.0)
	for i in shotgun_pellets:
		var theta := randf() * TAU
		var r := tan(half_angle) * sqrt(randf())
		var dir := (forward + right * cos(theta) * r + up * sin(theta) * r).normalized()
		var hit_point := _hitscan(aim_from, dir, shotgun_damage_per_pellet, 0.25)
		_spawn_tracer(tracer_from, hit_point, SHOTGUN_TRACER_COLOR, 0.05, 0.05, 4.0)


func _fire_flamethrower() -> void:
	if shotgun_ammo <= 0:
		return
	_shotgun_timer = FLAME_COOLDOWN
	_flame_tick_count += 1
	var n: int = max(1, GameState.flamethrower_ammo_per_n_ticks)
	if _flame_tick_count % n == 0:
		shotgun_ammo -= 1
		ammo_changed.emit()
	_kick_gun(0.025, 0.03)

	# Cone hit detection: iterate hostiles (matches the pattern flame_turret
	# uses successfully). Aim ray still originates from the camera so the cone
	# follows the crosshair, not the gun barrel.
	var aim_from: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_transform.basis.z
	var range_m: float = GameState.flamethrower_range
	var cone_half_deg: float = GameState.flamethrower_cone_deg
	# Dot-product cone test: precompute cos once instead of calling acos
	# (via angle_to) on every enemy, every tick.
	var cos_half: float = cos(deg_to_rad(cone_half_deg))
	var dmg: int = int(round(GameState.flamethrower_damage * GameState.fire_damage_mult * _banner_damage_mult))
	for enemy in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("is_dead") and enemy.is_dead():
			continue
		if not enemy.has_method("take_damage"):
			continue
		var diff: Vector3 = enemy.global_position - aim_from
		var dist: float = diff.length()
		if dist > range_m or dist < 0.001:
			continue
		if forward.dot(diff / dist) < cos_half:
			continue
		enemy.take_damage(dmg)

	# Visual: one growing torus per tick from the muzzle along the aim axis.
	var burst := FLAME_BURST_SCRIPT.new()
	get_parent().add_child(burst)
	burst.setup(_muzzle_world_pos(), forward, range_m, cone_half_deg)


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


func _spawn_tracer(from: Vector3, to: Vector3, color: Color, thickness: float = 0.04, lifetime: float = 0.04, energy: float = 4.0) -> void:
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
	# Alt weapons (grenade launcher, tesla rifle) read base damage from
	# GameState at fire time, so the banner can't pre-multiply them. Track the
	# multiplier here and scale at fire time instead.
	_banner_damage_mult *= damage_mult


func clear_banner_buff(speed_mult: float, damage_mult: float, fire_rate_mult: float) -> void:
	speed = speed / speed_mult
	melee_damage = int(round(melee_damage / damage_mult))
	rifle_damage = int(round(rifle_damage / damage_mult))
	rifle_cooldown = rifle_cooldown * fire_rate_mult
	shotgun_cooldown = shotgun_cooldown * fire_rate_mult
	_banner_damage_mult /= damage_mult
