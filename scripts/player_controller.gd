class_name PlayerController
extends CharacterBody3D

signal died
signal hp_changed(hp: int, max_hp: int)

@export var speed: float = 6.0
@export var jump_velocity: float = 7.0
@export var gravity: float = 22.0
@export var mouse_sensitivity: float = 0.003
@export var max_hp: int = 100
@export var damage_per_shot: int = 20

@onready var camera: Camera3D = $Camera3D

var hp: int


func _ready() -> void:
	hp = max_hp
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hp_changed.emit(hp, max_hp)


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera.rotate_x(-event.relative.y * mouse_sensitivity)
		camera.rotation.x = clamp(camera.rotation.x, -PI / 2.0 + 0.05, PI / 2.0 - 0.05)
	elif event.is_action_pressed("shoot") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_shoot()
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	move_and_slide()


const TRACER_SCRIPT := preload("res://scripts/tracer.gd")
const PLAYER_TRACER_COLOR := Color(1.0, 0.95, 0.3)


func _shoot() -> void:
	var space := get_world_3d().direct_space_state
	var aim_from := camera.global_position
	var aim_to := aim_from + -camera.global_transform.basis.z * 100.0
	var query := PhysicsRayQueryParameters3D.create(aim_from, aim_to)
	query.exclude = [self]
	var result := space.intersect_ray(query)
	var hit_point := aim_to
	if result and result.has("collider"):
		hit_point = result.position
		var hit = result.collider
		if hit.has_method("take_damage"):
			hit.take_damage(damage_per_shot)
	# Tracer starts slightly forward of camera so it isn't clipped by near plane.
	var tracer_from := aim_from + -camera.global_transform.basis.z * 0.3
	_spawn_tracer(tracer_from, hit_point, PLAYER_TRACER_COLOR)


func _spawn_tracer(from: Vector3, to: Vector3, color: Color) -> void:
	var tracer := Node3D.new()
	tracer.set_script(TRACER_SCRIPT)
	get_parent().add_child(tracer)
	tracer.setup(from, to, color)


func take_damage(amount: int) -> void:
	if hp <= 0:
		return
	hp = max(hp - amount, 0)
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		died.emit()


func heal(amount: int) -> void:
	hp = min(hp + amount, max_hp)
	hp_changed.emit(hp, max_hp)
