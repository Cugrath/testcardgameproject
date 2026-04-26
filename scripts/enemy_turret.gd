class_name EnemyTurret
extends StaticBody3D

signal died
signal hp_changed(hp: int, max_hp: int)

enum State { COOLDOWN, CHARGING }

@export var max_hp: int = 50
@export var fire_interval: float = 0.5
@export var charge_time: float = 1.5
@export var aim_speed: float = 0.5
@export var damage: int = 12
@export var sight_range: float = 30.0

const TRACER_SCRIPT := preload("res://scripts/tracer.gd")
const TURRET_TRACER_COLOR := Color(1.0, 0.2, 0.2)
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

var hp: int
var _player: Node3D
var _dead: bool = false
var _state: int = State.COOLDOWN
var _state_timer: float = 0.0
var _warning_beam: MeshInstance3D
var _warning_mat: StandardMaterial3D


func _ready() -> void:
	hp = max_hp
	_state_timer = fire_interval
	add_to_group("enemy")
	hp_changed.emit(hp, max_hp)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return

	_aim_at_player(delta)

	_state_timer -= delta
	match _state:
		State.COOLDOWN:
			if _state_timer <= 0.0:
				_begin_charge()
		State.CHARGING:
			_update_warning_beam()
			if _state_timer <= 0.0:
				_fire_laser()


func _aim_at_player(delta: float) -> void:
	var diff := _player.global_position - global_position
	diff.y = 0.0
	if diff.length_squared() < 0.0001:
		return
	var target_yaw := atan2(-diff.x, -diff.z)
	var current_yaw := rotation.y
	var delta_yaw := wrapf(target_yaw - current_yaw, -PI, PI)
	var step := aim_speed * delta
	if absf(delta_yaw) > step:
		delta_yaw = signf(delta_yaw) * step
	rotation.y = current_yaw + delta_yaw


func _begin_charge() -> void:
	_state = State.CHARGING
	_state_timer = charge_time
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
	var from := _muzzle_pos()
	var hit_point := _visual_endpoint()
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
	var from := _muzzle_pos()
	var dmg_hit := _raycast_aim(false)
	if dmg_hit and dmg_hit.has("collider") and dmg_hit.collider == _player and _player.has_method("take_damage"):
		_player.take_damage(damage)
	_spawn_shot_beam(from, _visual_endpoint())
	_clear_warning_beam()
	_state = State.COOLDOWN
	_state_timer = fire_interval


func _raycast_aim(exclude_player: bool) -> Dictionary:
	var from := _muzzle_pos()
	var dir := -global_transform.basis.z
	var endpoint := from + dir * sight_range
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, endpoint)
	if exclude_player and _player != null:
		query.exclude = [self, _player]
	else:
		query.exclude = [self]
	return space.intersect_ray(query)


func _visual_endpoint() -> Vector3:
	var hit := _raycast_aim(true)
	if hit and hit.has("position"):
		return hit.position
	return _muzzle_pos() + (-global_transform.basis.z) * sight_range


func _muzzle_pos() -> Vector3:
	return global_position + Vector3(0, MUZZLE_HEIGHT, 0)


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


func take_damage(amount: int) -> void:
	if _dead:
		return
	hp = max(hp - amount, 0)
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		_dead = true
		_clear_warning_beam()
		died.emit()
