extends Node3D

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy_turret.tscn")
const JUMP_PAD_SCENE := preload("res://scenes/jump_pad.tscn")
const HEALTH_PACK_SCENE := preload("res://scenes/health_pack.tscn")

const GRID_SIZE: int = 5
const ARENA_HALF: float = 10.0
const CELL_SIZE: float = 4.0  # 20m / 5 cells

@onready var modifiers_root: Node3D = $ModifiersRoot
@onready var spawn_root: Node3D = $SpawnRoot
@onready var hp_label: Label = $UI/HpLabel
@onready var enemy_hp_label: Label = $UI/EnemyHpLabel
@onready var status_label: Label = $UI/StatusLabel

var _player: PlayerController
var _enemy: EnemyTurret
var _ended: bool = false


func _ready() -> void:
	_spawn_player()
	_spawn_enemy()
	_spawn_modifiers()
	_refresh_ui()
	status_label.text = "Kill the turret. WASD move, Space jump, LMB shoot, Esc release mouse."


func _process(_delta: float) -> void:
	_refresh_ui()


func _spawn_player() -> void:
	_player = PLAYER_SCENE.instantiate()
	_player.position = Vector3(0, 1.0, -7)
	_player.rotation.y = PI
	spawn_root.add_child(_player)
	_player.died.connect(_on_player_died)


func _spawn_enemy() -> void:
	_enemy = ENEMY_SCENE.instantiate()
	_enemy.position = Vector3(0, 0.0, 7)
	spawn_root.add_child(_enemy)
	_enemy.died.connect(_on_enemy_died)


func _spawn_modifiers() -> void:
	for mod in GameState.queued_modifiers:
		var cells: Array = mod.get("cells", [])
		var effect_type: int = int(mod.get("type", -1))
		for c in cells:
			var pos := _cell_to_world(c)
			_spawn_one(effect_type, pos)


func _cell_to_world(cell: Vector2i) -> Vector3:
	var cx := float(cell.x) * CELL_SIZE - ARENA_HALF + CELL_SIZE / 2.0
	var cz := float(cell.y) * CELL_SIZE - ARENA_HALF + CELL_SIZE / 2.0
	return Vector3(cx, 0.0, cz)


func _spawn_one(effect_type: int, pos: Vector3) -> void:
	match effect_type:
		CardData.EffectType.JUMP_PAD:
			var jp := JUMP_PAD_SCENE.instantiate()
			jp.position = pos
			modifiers_root.add_child(jp)
		CardData.EffectType.PLATFORM:
			var p := _make_platform()
			p.position = pos + Vector3(0, 3.0, 0)
			modifiers_root.add_child(p)
		CardData.EffectType.HEALTH_PACK:
			var hp := HEALTH_PACK_SCENE.instantiate()
			hp.position = pos + Vector3(0, 0.5, 0)
			modifiers_root.add_child(hp)
		CardData.EffectType.COVER:
			var c := _make_cover()
			c.position = pos + Vector3(0, 1.0, 0)
			modifiers_root.add_child(c)
		CardData.EffectType.AMMO_CRATE:
			pass


func _make_platform() -> StaticBody3D:
	return _make_static_box(Vector3(3, 0.4, 3), Color(0.6, 0.6, 0.65))


func _make_cover() -> StaticBody3D:
	return _make_static_box(Vector3(2.5, 2, 0.4), Color(0.5, 0.3, 0.1))


func _make_static_box(size: Vector3, color: Color) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	sb.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	sb.add_child(mesh)
	return sb


func _refresh_ui() -> void:
	if _player and is_instance_valid(_player):
		hp_label.text = "HP: %d / %d" % [_player.hp, _player.max_hp]
	if _enemy and is_instance_valid(_enemy):
		enemy_hp_label.text = "Turret HP: %d / %d" % [_enemy.hp, _enemy.max_hp]


func _on_player_died() -> void:
	if _ended:
		return
	_ended = true
	status_label.text = "You died — back to cards in 2s..."
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(2.0).timeout
	GameState.end_fight_phase()


func _on_enemy_died() -> void:
	if _ended:
		return
	_ended = true
	status_label.text = "Turret destroyed — back to cards in 1.5s..."
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.5).timeout
	GameState.end_fight_phase()


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
