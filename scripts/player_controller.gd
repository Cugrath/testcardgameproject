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
@export var melee_range: float = 1.0
@export var melee_radius: float = 0.6
@export var melee_cooldown: float = 1.0
@export var knockback_speed: float = 6.0
@export var knockback_lockout: float = 0.18
@export var jump_cut_multiplier: float = 0.5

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


func _ready() -> void:
	hp = max_hp
	rifle_ammo = starting_rifle_ammo
	shotgun_ammo = starting_shotgun_ammo
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hp_changed.emit(hp, max_hp)
	ammo_changed.emit()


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

	var grounded := is_on_floor()
	if grounded:
		_jumps_used = 0
	else:
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("jump") and _jumps_used < max_jumps:
		velocity.y = jump_velocity
		_jumps_used += 1
	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= jump_cut_multiplier

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Input.is_action_pressed("shoot") and _rifle_timer <= 0.0:
			_fire_rifle()
		if Input.is_action_pressed("shotgun") and _shotgun_timer <= 0.0:
			_fire_shotgun()

	if _knockback_timer <= 0.0:
		var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	move_and_slide()


func _fire_rifle() -> void:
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
	for i in shotgun_pellets:
		var theta := randf() * TAU
		var r := tan(half_angle) * sqrt(randf())
		var dir := (forward + right * cos(theta) * r + up * sin(theta) * r).normalized()
		var hit_point := _hitscan(aim_from, dir, shotgun_damage_per_pellet)
		var tracer_from := aim_from + forward * 0.3
		_spawn_tracer(tracer_from, hit_point, SHOTGUN_TRACER_COLOR, 0.05, 0.1, 4.0)


func _hitscan(from: Vector3, dir: Vector3, damage: int) -> Vector3:
	var space := get_world_3d().direct_space_state
	var endpoint := from + dir * SHOT_RANGE
	var query := PhysicsRayQueryParameters3D.create(from, endpoint)
	query.exclude = [self]
	query.collide_with_areas = true
	var result := space.intersect_ray(query)
	if result and result.has("collider"):
		var hit = result.collider
		if hit != null and hit.has_method("take_damage"):
			hit.take_damage(damage)
		return result.position
	return endpoint


func _melee() -> void:
	if _melee_timer > 0.0:
		return
	_melee_timer = melee_cooldown
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var endpoint := origin + forward * melee_range
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = melee_radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis(), endpoint)
	params.exclude = [self]
	params.collide_with_bodies = true
	params.collide_with_areas = true
	var hits := space.intersect_shape(params, 8)
	var seen: Dictionary = {}
	for h in hits:
		var c = h.get("collider")
		if c == null or seen.has(c):
			continue
		seen[c] = true
		if c.has_method("take_damage"):
			c.take_damage(melee_damage)
	_spawn_tracer(origin, endpoint, MELEE_TRACER_COLOR, MELEE_TRACER_THICK, MELEE_TRACER_LIFETIME, MELEE_TRACER_ENERGY)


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
