class_name EnemyTurret
extends StaticBody3D

signal died
signal hp_changed(hp: int, max_hp: int)

@export var max_hp: int = 50
@export var fire_interval: float = 1.5
@export var damage: int = 12
@export var sight_range: float = 30.0

var hp: int
var _fire_timer: float = 0.0
var _player: Node3D
var _dead: bool = false


func _ready() -> void:
	hp = max_hp
	add_to_group("enemy")
	hp_changed.emit(hp, max_hp)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return

	var diff := _player.global_position - global_position
	diff.y = 0.0
	if diff.length() > 0.05:
		look_at(global_position + diff, Vector3.UP)

	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = fire_interval
		_try_shoot_player()


const TRACER_SCRIPT := preload("res://scripts/tracer.gd")
const TURRET_TRACER_COLOR := Color(1.0, 0.2, 0.2)


func _try_shoot_player() -> void:
	if _player == null:
		return
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 1.4, 0)
	var to := _player.global_position + Vector3(0, 0.8, 0)
	if from.distance_to(to) > sight_range:
		return
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self]
	var result := space.intersect_ray(query)
	var hit_point := to
	if result and result.has("collider"):
		hit_point = result.position
		if result.collider == _player:
			_player.take_damage(damage)
	_spawn_tracer(from, hit_point, TURRET_TRACER_COLOR)


func _spawn_tracer(from: Vector3, to: Vector3, color: Color) -> void:
	var tracer := Node3D.new()
	tracer.set_script(TRACER_SCRIPT)
	get_parent().add_child(tracer)
	tracer.setup(from, to, color)


func take_damage(amount: int) -> void:
	if _dead:
		return
	hp = max(hp - amount, 0)
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		_dead = true
		died.emit()
