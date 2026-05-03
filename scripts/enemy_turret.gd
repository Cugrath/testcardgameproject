class_name EnemyTurret
extends StaticBody3D

signal died
signal hp_changed(hp: int, max_hp: int)

enum State { COOLDOWN, CHARGING }

@export var max_hp: int = 50
@export var fire_interval: float = 0.5
@export var charge_time: float = 1.5
@export var aim_speed: float = 2.5
@export var damage: int = 12
@export var sight_range: float = 90.0

const TRACER_SCRIPT := preload("res://scripts/tracer.gd")
const DAMAGE_NUMBER_SCRIPT := preload("res://scripts/damage_number.gd")
const TURRET_PROJECTILE_SCRIPT := preload("res://scripts/turret_projectile.gd")
const TURRET_TRACER_COLOR := Color(1.0, 0.2, 0.2)
const HIT_FLASH_COLOR := Color(1.0, 1.0, 1.0)
const HIT_FLASH_TIME: float = 0.12
const WRECKAGE_COLOR := Color(0.18, 0.18, 0.20)
const WRECKAGE_EYE_COLOR := Color(0.05, 0.05, 0.05)
const DAMAGE_NUMBER_HEIGHT: float = 2.4
const WARN_BEAM_THICK: float = 0.04
const WARN_BEAM_COLOR := Color(1.0, 0.3, 0.3)
const WARN_ALPHA_MIN: float = 0.25
const WARN_ALPHA_MAX: float = 0.65
const WARN_ENERGY_MIN: float = 0.6
const WARN_ENERGY_MAX: float = 3.0
const SHOT_BEAM_THICK: float = 0.25
const SHOT_BEAM_LIFETIME: float = 0.25
const SHOT_BEAM_ENERGY: float = 6.0
const MUZZLE_HEIGHT: float = 1.4
# Aim at chest/eye height of the target rather than its origin (which sits at
# the feet for CharacterBody3D-based players + enemies). Without this offset
# the turret pitches down and clips shots into the floor in front of the player.
const TARGET_HEAD_OFFSET: float = 1.5

var hp: int
var _player: Node3D
var _target: Node3D
var _dead: bool = false
var _state: int = State.COOLDOWN
var _state_timer: float = 0.0
var _warning_beam: MeshInstance3D
var _warning_mat: StandardMaterial3D
var _body_mesh: MeshInstance3D
var _eye_mesh: MeshInstance3D
var _body_base_color: Color = Color(0.8, 0.2, 0.2)
var _eye_base_color: Color = Color(1.0, 0.9, 0.1)
var _hit_flash_timer: float = 0.0
var is_friendly: bool = false
var _slow_count: int = 0
var _target_update_timer: float = 0.0
const TARGET_UPDATE_INTERVAL: float = 0.15
# Sticky aggro: when a friendly_enemy hits this hostile, we lock on to that
# attacker until it dies. Decoys still take priority above this so the player's
# placement tools stay useful.
var _aggro_target: Node3D = null
var _warn_beam_distance: float = 0.0
var _warn_beam_raycast_timer: float = 0.0
const WARN_BEAM_RAYCAST_INTERVAL: float = 0.1
var _status: StatusComponent
const STATUS_ICON_Y: float = 1.8
# Visibility halo — soft point light so the player can see enemies even in
# dim arenas. Shadowless to keep the GL-Compat fragment cost minimal; range
# is tuned narrow so multiple enemies' lights don't pile up on one fragment.
const HALO_RANGE: float = 8.0
const HALO_ENERGY: float = 1.6
const HALO_OFFSET_Y: float = 1.2
const HOSTILE_HALO_COLOR := Color(1.0, 0.45, 0.45)
const FRIENDLY_HALO_COLOR := Color(0.45, 1.0, 0.55)
var _halo: OmniLight3D
# Aim pitch is tracked virtually so the body itself stays level (only yaws);
# fire direction + warning beam apply the pitch via _aim_dir(). Without this
# the whole turret visually tilts up and down which looked wrong.
var _aim_pitch: float = 0.0
# _aim_dir() is called several times per physics tick (fire, warn-beam,
# raycast, LOS). Compute once at the top of _physics_process and reuse.
var _cached_aim_dir: Vector3 = Vector3(0, 0, -1)
# LOS check during charge — if blocked, abort the windup and reset to cooldown.
const LOS_CHECK_INTERVAL: float = 0.1
var _los_check_timer: float = 0.0
# _has_los_to_target reuses these instead of allocating per call.
var _los_query: PhysicsRayQueryParameters3D
var _self_exclude: Array[RID] = []


func _ready() -> void:
	hp = max_hp
	# Stagger initial cooldown so a roomful of turrets doesn't fire in unison.
	# Range covers a full cycle (cooldown + charge) so any turret can be at any
	# point in its loop on fight start.
	_state_timer = randf_range(0.0, fire_interval + charge_time)
	add_to_group("enemy")
	add_to_group("friendly_enemy" if is_friendly else "hostile_enemy")
	_body_mesh = get_node_or_null("BodyMesh") as MeshInstance3D
	_eye_mesh = get_node_or_null("Eye") as MeshInstance3D
	if _body_mesh != null:
		var body_mat := _body_mesh.material_override as StandardMaterial3D
		if body_mat != null:
			_body_mesh.material_override = body_mat.duplicate()
			_body_base_color = (_body_mesh.material_override as StandardMaterial3D).albedo_color
	if _eye_mesh != null:
		var eye_mat := _eye_mesh.material_override as StandardMaterial3D
		if eye_mat != null:
			_eye_mesh.material_override = eye_mat.duplicate()
			_eye_base_color = (_eye_mesh.material_override as StandardMaterial3D).albedo_color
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
	hp_changed.emit(hp, max_hp)


func apply_status(kind: int) -> bool:
	if _status == null:
		return false
	return _status.apply(kind)


func has_status(kind: int) -> bool:
	return _status != null and _status.has(kind)


# "Consume Wet → apply X" — see StatusComponent for the contract. Returns
# true if the enemy was Wet and the new status landed.
func consume_wet_apply(kind: int) -> bool:
	if _status == null:
		return false
	return _status.consume_wet_apply(kind)


# Side-effects fired the FIRST time a status lands (refreshes don't re-fire).
# Reads StatusEffects.APPLY_DAMAGE so adding a new damaging status only
# requires a table entry, no per-enemy edits.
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
	if _body_mesh != null:
		var m := _body_mesh.material_override as StandardMaterial3D
		if m != null:
			m.albedo_color = _body_base_color
			if m.emission_enabled:
				m.emission = _body_base_color
	if _eye_mesh != null:
		var em := _eye_mesh.material_override as StandardMaterial3D
		if em != null:
			em.albedo_color = _eye_base_color
			if em.emission_enabled:
				em.emission = _eye_base_color


func set_elite(value: bool) -> void:
	if not value:
		return
	# Stat bumps already applied by fight_phase._apply_elite; this method just
	# handles the visual tint. Shift body toward bright orange and bump eye
	# emission energy so they read as distinct in the room.
	_body_base_color = Color(1.0, 0.55, 0.10)
	_eye_base_color = Color(1.0, 0.9, 0.3)
	if _body_mesh != null:
		var m := _body_mesh.material_override as StandardMaterial3D
		if m != null:
			m.albedo_color = _body_base_color
			if m.emission_enabled:
				m.emission = _body_base_color
				m.emission_energy_multiplier = 1.2
	if _eye_mesh != null:
		var em := _eye_mesh.material_override as StandardMaterial3D
		if em != null:
			em.albedo_color = _eye_base_color
			em.emission = _eye_base_color
			em.emission_energy_multiplier = 4.0


func set_friendly(value: bool) -> void:
	is_friendly = value
	if value:
		aim_speed = 2.5
		charge_time = 0.5
		fire_interval = 0.3
		damage = 20
		sight_range = 75.0
		_state_timer = fire_interval
	if is_inside_tree():
		remove_from_group("hostile_enemy")
		remove_from_group("friendly_enemy")
		add_to_group("friendly_enemy" if value else "hostile_enemy")
		if value:
			_apply_friendly_visuals()


func _apply_friendly_visuals() -> void:
	_body_base_color = Color(0.2, 0.75, 0.3)
	_eye_base_color = Color(0.4, 1.0, 0.5)
	if _body_mesh != null:
		var m := _body_mesh.material_override as StandardMaterial3D
		if m != null:
			m.albedo_color = _body_base_color
			if m.emission_enabled:
				m.emission = _body_base_color
	if _eye_mesh != null:
		var em := _eye_mesh.material_override as StandardMaterial3D
		if em != null:
			em.albedo_color = _eye_base_color
			if em.emission_enabled:
				em.emission = _eye_base_color


func apply_slow(delta_count: int) -> void:
	_slow_count = max(0, _slow_count + delta_count)


func apply_banner_buff(_speed_mult: float, damage_mult: float, fire_rate_mult: float) -> void:
	damage = int(round(damage * damage_mult))
	aim_speed = aim_speed * fire_rate_mult
	charge_time = charge_time / fire_rate_mult
	fire_interval = fire_interval / fire_rate_mult


func clear_banner_buff(_speed_mult: float, damage_mult: float, fire_rate_mult: float) -> void:
	damage = int(round(damage / damage_mult))
	aim_speed = aim_speed / fire_rate_mult
	charge_time = charge_time * fire_rate_mult
	fire_interval = fire_interval * fire_rate_mult


func is_dead() -> bool:
	return _dead


# Body-center height — fed to turret aim + projectile homing so shots track the
# turret's middle, not 1.5m above its feet.
func aim_height() -> float:
	return 0.9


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
	if _target == null:
		return

	var slow_factor: float = 0.25 if _slow_count > 0 else 1.0
	# Status effects: Frozen halts (mult 0), Chill scales aim + state timers
	# down to 0.5x. Multiplies on top of slow_factor so a chilled-and-time-
	# slowed turret is doubly slowed (intentional — both should stack).
	var status_mult: float = _status.speed_mult() if _status != null else 1.0
	var dt: float = delta * slow_factor * status_mult

	_aim_at_target(dt)
	# Refresh once per tick after aim has updated; consumers below read the cache.
	var fwd_h: Vector3 = -global_transform.basis.z
	var right: Vector3 = global_transform.basis.x
	_cached_aim_dir = fwd_h.rotated(right, _aim_pitch).normalized()

	_state_timer -= dt
	if _los_check_timer > 0.0:
		_los_check_timer -= delta
	# Shocked / Frozen suppress firing entirely. State machine still ticks (so
	# the warning beam can finish if the status drops mid-windup), but the fire
	# transition is gated so no laser leaves the muzzle.
	var can_fire: bool = _status == null or _status.can_attack()
	match _state:
		State.COOLDOWN:
			if _state_timer <= 0.0 and can_fire:
				_begin_charge()
		State.CHARGING:
			_update_warning_beam()
			# Throttled LOS recheck — if the player ducks behind cover or rounds
			# a corner during the windup, abort and go back to cooldown.
			if _los_check_timer <= 0.0:
				_los_check_timer = LOS_CHECK_INTERVAL
				if not _has_los_to_target():
					_cancel_charge()
					return
			if _state_timer <= 0.0:
				if can_fire:
					_fire_laser()
				else:
					# Suppressed mid-charge — drop back to cooldown so we
					# re-evaluate next cycle.
					_cancel_charge()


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


func _aim_at_target(delta: float) -> void:
	if _target == null:
		return
	var aim_origin: Vector3 = global_position + Vector3(0, MUZZLE_HEIGHT, 0)
	var target_pos: Vector3 = _target.global_position + Vector3(0, _target_aim_offset(_target), 0)
	var diff := target_pos - aim_origin
	var horiz_len := sqrt(diff.x * diff.x + diff.z * diff.z)
	var step := aim_speed * delta

	if horiz_len > 0.001:
		var target_yaw := atan2(-diff.x, -diff.z)
		var current_yaw := rotation.y
		var delta_yaw := wrapf(target_yaw - current_yaw, -PI, PI)
		if absf(delta_yaw) > step:
			delta_yaw = signf(delta_yaw) * step
		rotation.y = current_yaw + delta_yaw

	var target_pitch := atan2(diff.y, max(horiz_len, 0.001))
	target_pitch = clamp(target_pitch, -PI / 2.0 + 0.05, PI / 2.0 - 0.05)
	var delta_pitch := target_pitch - _aim_pitch
	if absf(delta_pitch) > step:
		delta_pitch = signf(delta_pitch) * step
	_aim_pitch += delta_pitch


func _begin_charge() -> void:
	_state = State.CHARGING
	_state_timer = charge_time
	_warn_beam_distance = _measure_visual_distance()
	_warn_beam_raycast_timer = WARN_BEAM_RAYCAST_INTERVAL
	_create_warning_beam()


func _create_warning_beam() -> void:
	if _warning_beam != null:
		return
	_warning_beam = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(WARN_BEAM_THICK, WARN_BEAM_THICK, 1.0)
	_warning_beam.mesh = box
	_warning_mat = StandardMaterial3D.new()
	_warning_mat.albedo_color = WARN_BEAM_COLOR
	_warning_mat.emission_enabled = true
	_warning_mat.emission = WARN_BEAM_COLOR
	_warning_mat.emission_energy_multiplier = WARN_ENERGY_MIN
	_warning_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_warning_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_warning_beam.material_override = _warning_mat
	add_child(_warning_beam)


func _update_warning_beam() -> void:
	if _warning_beam == null:
		return
	_warn_beam_raycast_timer -= get_physics_process_delta_time()
	if _warn_beam_raycast_timer <= 0.0:
		_warn_beam_distance = _measure_visual_distance()
		_warn_beam_raycast_timer = WARN_BEAM_RAYCAST_INTERVAL
	var from := _muzzle_pos()
	var fwd_dir := _aim_dir()
	var hit_point := from + fwd_dir * _warn_beam_distance
	var diff := hit_point - from
	var dist := diff.length()
	if dist < 0.01:
		_warning_beam.visible = false
		return
	_warning_beam.visible = true
	var box := _warning_beam.mesh as BoxMesh
	if box != null:
		box.size = Vector3(WARN_BEAM_THICK, WARN_BEAM_THICK, dist)
	_warning_beam.global_position = from + diff * 0.5
	var fwd := diff / dist
	var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	_warning_beam.look_at(hit_point, up)

	var t: float = 1.0 - clamp(_state_timer / charge_time, 0.0, 1.0)
	var color := WARN_BEAM_COLOR
	color.a = lerpf(WARN_ALPHA_MIN, WARN_ALPHA_MAX, t)
	_warning_mat.albedo_color = color
	_warning_mat.emission_energy_multiplier = lerpf(WARN_ENERGY_MIN, WARN_ENERGY_MAX, t)


func _fire_laser() -> void:
	# Now spawns a slow-able projectile instead of an instant hitscan. The
	# projectile inherits the time-bubble slow channel via apply_slow on entry.
	var from := _muzzle_pos()
	var dir := _aim_dir()
	var proj = TURRET_PROJECTILE_SCRIPT.new()
	proj.damage = damage
	get_parent().add_child(proj)
	proj.setup(from, dir, damage, self, _target)
	# Brief muzzle flash tracer (short, visual only) so the fire moment reads.
	var flash_to: Vector3 = from + dir * 1.2
	_spawn_shot_beam(from, flash_to)
	_clear_warning_beam()
	_state = State.COOLDOWN
	_state_timer = fire_interval


func _target_aim_offset(t: Node) -> float:
	# Each entity reports its own chest/center height via aim_height(). Fall back
	# to TARGET_HEAD_OFFSET for anything that doesn't implement it.
	if t != null and t.has_method("aim_height"):
		return t.aim_height()
	return TARGET_HEAD_OFFSET


func _aim_dir() -> Vector3:
	# Cached once per physics tick by _physics_process. _has_los_to_target also
	# calls this on aim init before the first cache refresh, so as a fallback we
	# just return the cached value (default -Z for fresh instances).
	return _cached_aim_dir


func _has_los_to_target() -> bool:
	# Direct ray from muzzle to target's chest. Anything in between (wall,
	# cover, platform, friendly turret body) blocks LOS and aborts the charge.
	if _target == null or not is_instance_valid(_target):
		return false
	if _los_query == null:
		_los_query = PhysicsRayQueryParameters3D.new()
		_self_exclude.clear()
		_self_exclude.append(get_rid())
		_los_query.exclude = _self_exclude
	_los_query.from = _muzzle_pos()
	_los_query.to = _target.global_position + Vector3(0, _target_aim_offset(_target), 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(_los_query)
	if not hit or not hit.has("collider"):
		return true
	return hit.collider == _target


func _cancel_charge() -> void:
	_clear_warning_beam()
	_state = State.COOLDOWN
	_state_timer = fire_interval


func _raycast_aim(exclude_target: bool) -> Dictionary:
	var from := _muzzle_pos()
	var dir := _aim_dir()
	var endpoint := from + dir * sight_range
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, endpoint)
	if exclude_target and _target != null:
		query.exclude = [self, _target]
	else:
		query.exclude = [self]
	return space.intersect_ray(query)


func _visual_endpoint() -> Vector3:
	var hit := _raycast_aim(true)
	if hit and hit.has("position"):
		return hit.position
	return _muzzle_pos() + (-global_transform.basis.z) * sight_range


func _measure_visual_distance() -> float:
	var from := _muzzle_pos()
	var hit := _raycast_aim(true)
	if hit and hit.has("position"):
		return from.distance_to(hit.position)
	return sight_range


func _muzzle_pos() -> Vector3:
	return global_position + global_transform.basis.y * MUZZLE_HEIGHT


func _spawn_shot_beam(from: Vector3, to: Vector3) -> void:
	var tracer := Node3D.new()
	tracer.set_script(TRACER_SCRIPT)
	get_parent().add_child(tracer)
	tracer.setup(from, to, TURRET_TRACER_COLOR, SHOT_BEAM_THICK, SHOT_BEAM_LIFETIME, SHOT_BEAM_ENERGY)


func _clear_warning_beam() -> void:
	if _warning_beam != null:
		_warning_beam.queue_free()
		_warning_beam = null
		_warning_mat = null


func take_damage(amount: int, attacker: Node = null) -> void:
	if _dead:
		return
	# Sticky ally aggro — only flips when a friendly_enemy hits a hostile.
	# Static structures (tesla coil, flame turret) aren't in friendly_enemy
	# group, so they don't trigger the swap.
	if not is_friendly and attacker != null and is_instance_valid(attacker) and attacker.is_in_group("friendly_enemy"):
		_aggro_target = attacker
	hp = max(hp - amount, 0)
	hp_changed.emit(hp, max_hp)
	_spawn_damage_number(amount)
	_hit_flash_timer = HIT_FLASH_TIME
	_update_hit_flash()
	if hp <= 0:
		_dead = true
		_clear_warning_beam()
		_become_wreckage()
		died.emit()


func _update_hit_flash() -> void:
	var t: float = clamp(_hit_flash_timer / HIT_FLASH_TIME, 0.0, 1.0)
	if _body_mesh != null:
		var m := _body_mesh.material_override as StandardMaterial3D
		if m != null:
			var base: Color = WRECKAGE_COLOR if _dead else _body_base_color
			m.albedo_color = base.lerp(HIT_FLASH_COLOR, t)
	if _eye_mesh != null:
		var em := _eye_mesh.material_override as StandardMaterial3D
		if em != null:
			var base_e: Color = WRECKAGE_EYE_COLOR if _dead else _eye_base_color
			em.albedo_color = base_e.lerp(HIT_FLASH_COLOR, t)
			em.emission = base_e.lerp(HIT_FLASH_COLOR, t)


func _spawn_damage_number(amount: int) -> void:
	var dn := Node3D.new()
	dn.set_script(DAMAGE_NUMBER_SCRIPT)
	get_parent().add_child(dn)
	dn.setup(amount, global_position + Vector3(0, DAMAGE_NUMBER_HEIGHT, 0))


func _become_wreckage() -> void:
	collision_layer = 0
	collision_mask = 0
	if _body_mesh != null:
		var m := _body_mesh.material_override as StandardMaterial3D
		if m != null:
			m.albedo_color = WRECKAGE_COLOR
			m.emission_enabled = false
		_body_mesh.rotation = Vector3(deg_to_rad(20.0), 0, deg_to_rad(15.0))
		_body_mesh.position.y = max(0.4, _body_mesh.position.y - 0.3)
	if _eye_mesh != null:
		var em := _eye_mesh.material_override as StandardMaterial3D
		if em != null:
			em.albedo_color = WRECKAGE_EYE_COLOR
			em.emission_enabled = false
