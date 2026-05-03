class_name EnemyBat
extends CharacterBody3D

signal died

const DAMAGE_NUMBER_SCRIPT := preload("res://scripts/damage_number.gd")

@export var max_hp: int = 1
@export var speed: float = 8.0
@export var contact_damage: int = 7
@export var contact_radius: float = 1.2
@export var hover_height: float = 4.0
@export var swoop_near: float = 2.0
@export var swoop_far: float = 6.0
@export var attack_cooldown_duration: float = 0.4

var hp: int
var _player: Node3D
var _target: Node3D
var _dead: bool = false
var _body_mat: StandardMaterial3D
var is_friendly: bool = false
var _slow_count: int = 0
var _attack_cooldown: float = 0.0
var _target_update_timer: float = 0.0
const TARGET_UPDATE_INTERVAL: float = 0.15
# Sticky aggro on the friendly that last hit us. Hostile bats lock on until
# that ally dies, then revert to default targeting.
var _aggro_target: Node3D = null
var _status: StatusComponent
const STATUS_ICON_Y: float = 1.0
# Visibility halo — same pattern as the turret. Shadowless to stay within
# the GL-Compat omni-light budget when many bats spawn at once.
const HALO_RANGE: float = 6.0
const HALO_ENERGY: float = 1.4
const HOSTILE_HALO_COLOR := Color(1.0, 0.45, 0.45)
const FRIENDLY_HALO_COLOR := Color(0.45, 1.0, 0.55)
var _halo: OmniLight3D


func _ready() -> void:
	hp = max_hp
	add_to_group("enemy")
	add_to_group("friendly_enemy" if is_friendly else "hostile_enemy")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build_visuals()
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
	add_child(_halo)


func apply_status(kind: int) -> bool:
	if _status == null:
		return false
	return _status.apply(kind)


func has_status(kind: int) -> bool:
	return _status != null and _status.has(kind)


# "Consume Wet → apply X" — see StatusComponent for the contract. Returns
# true if the bat was Wet and the new status landed.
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
	if _body_mat != null:
		_body_mat.albedo_color = _body_mat.albedo_color * tint
		if _body_mat.emission_enabled:
			_body_mat.emission = _body_mat.emission * tint


func set_elite(value: bool) -> void:
	if not value:
		return
	if _body_mat != null:
		_body_mat.albedo_color = Color(1.0, 0.55, 0.15)
		_body_mat.emission = Color(1.0, 0.45, 0.10)
		_body_mat.emission_energy_multiplier = 2.0


func set_friendly(value: bool) -> void:
	is_friendly = value
	if value:
		speed = 12.0
		contact_damage = 12
		max_hp = 3
		hp = max_hp
	if is_inside_tree():
		remove_from_group("hostile_enemy")
		remove_from_group("friendly_enemy")
		add_to_group("friendly_enemy" if value else "hostile_enemy")
		if value:
			_apply_friendly_visuals()


func _apply_friendly_visuals() -> void:
	if _body_mat != null:
		_body_mat.albedo_color = Color(0.05, 0.18, 0.06)
		_body_mat.emission = Color(0.25, 0.95, 0.35)


func apply_slow(delta_count: int) -> void:
	_slow_count = max(0, _slow_count + delta_count)


func apply_banner_buff(speed_mult: float, damage_mult: float, fire_rate_mult: float) -> void:
	speed = speed * speed_mult
	contact_damage = int(round(contact_damage * damage_mult))
	attack_cooldown_duration = attack_cooldown_duration / fire_rate_mult


func clear_banner_buff(speed_mult: float, damage_mult: float, fire_rate_mult: float) -> void:
	speed = speed / speed_mult
	contact_damage = int(round(contact_damage / damage_mult))
	attack_cooldown_duration = attack_cooldown_duration * fire_rate_mult


func is_dead() -> bool:
	return _dead


# Bat mesh is centered on its origin, so the aim point is just the body center.
func aim_height() -> float:
	return 0.0


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.4
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	mesh.mesh = sphere
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.08, 0.04, 0.06)
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(0.95, 0.15, 0.15)
	_body_mat.emission_energy_multiplier = 1.4
	mesh.material_override = _body_mat
	add_child(mesh)
	# Two small eyes for character.
	for sx in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var ems := SphereMesh.new()
		ems.radius = 0.07
		ems.height = 0.14
		eye.mesh = ems
		var em := StandardMaterial3D.new()
		em.albedo_color = Color(1.0, 0.8, 0.2)
		em.emission_enabled = true
		em.emission = Color(1.0, 0.85, 0.3)
		em.emission_energy_multiplier = 3.0
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		eye.material_override = em
		eye.position = Vector3(sx * 0.13, 0.06, -0.27)
		add_child(eye)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	if _attack_cooldown > 0.0:
		_attack_cooldown -= delta
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player != null:
			add_collision_exception_with(_player)
	_target_update_timer -= delta
	var target_stale: bool = _target == null or not is_instance_valid(_target) or (_target.has_method("is_dead") and _target.is_dead())
	if target_stale or _target_update_timer <= 0.0:
		_target = _select_target()
		_target_update_timer = TARGET_UPDATE_INTERVAL
	if _target == null or not is_instance_valid(_target):
		return
	var actual_target: Vector3 = _target.global_position
	var actual_dist := global_position.distance_to(actual_target)
	# Shocked / Frozen suppress contact damage. Bats can still drift toward the
	# player visually (movement is gated separately via status_mult below), but
	# the bite swing doesn't connect.
	var can_attack: bool = _status == null or _status.can_attack()
	if can_attack and _attack_cooldown <= 0.0 and actual_dist <= contact_radius:
		_attack()

	var move_target: Vector3
	if _attack_cooldown > 0.0:
		var away_x := global_position.x - actual_target.x
		var away_z := global_position.z - actual_target.z
		var away_len := sqrt(away_x * away_x + away_z * away_z)
		if away_len < 0.5:
			away_x = 1.0
			away_z = 0.0
			away_len = 1.0
		move_target = global_position + Vector3(away_x / away_len * 5.0, 2.0, away_z / away_len * 5.0)
	else:
		var horiz_dx := actual_target.x - global_position.x
		var horiz_dz := actual_target.z - global_position.z
		var horiz_dist := sqrt(horiz_dx * horiz_dx + horiz_dz * horiz_dz)
		var span: float = max(swoop_far - swoop_near, 0.001)
		var t: float = clamp((horiz_dist - swoop_near) / span, 0.0, 1.0)
		var hover_offset: float = t * hover_height
		move_target = actual_target + Vector3(0, hover_offset, 0)

	var diff := move_target - global_position
	var dist := diff.length()
	if dist < 0.0001:
		return
	var horiz_sq := diff.x * diff.x + diff.z * diff.z
	if horiz_sq > 0.0001:
		look_at(move_target, Vector3.UP)
	var slow_factor: float = 0.25 if _slow_count > 0 else 1.0
	# Status: Frozen → 0 (full stop), Chill → 0.5x. Stacks with time-bubble slow.
	var status_mult: float = _status.speed_mult() if _status != null else 1.0
	velocity = diff / dist * speed * slow_factor * status_mult
	move_and_slide()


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


func _attack() -> void:
	if _dead or _target == null or not is_instance_valid(_target):
		return
	if _target.has_method("take_damage"):
		if _target.is_in_group("player"):
			_target.take_damage(contact_damage, global_position)
		else:
			# Pass self as attacker so the target's aggro system can lock on.
			_target.take_damage(contact_damage, self)
	_attack_cooldown = attack_cooldown_duration


func take_damage(amount: int, attacker: Node = null) -> void:
	if _dead:
		return
	if not is_friendly and attacker != null and is_instance_valid(attacker) and attacker.is_in_group("friendly_enemy"):
		_aggro_target = attacker
	hp = max(hp - amount, 0)
	_spawn_damage_number(amount)
	if hp <= 0:
		_die()


func _die() -> void:
	if _dead:
		return
	_dead = true
	hp = 0
	died.emit()
	queue_free()


func _spawn_damage_number(amount: int) -> void:
	var dn := Node3D.new()
	dn.set_script(DAMAGE_NUMBER_SCRIPT)
	get_parent().add_child(dn)
	dn.setup(amount, global_position + Vector3(0, 0.7, 0), Color(1.0, 0.7, 0.3))
