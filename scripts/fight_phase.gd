extends Node3D

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy_turret.tscn")
const JUMP_PAD_SCENE := preload("res://scenes/jump_pad.tscn")
const HEALTH_PACK_SCENE := preload("res://scenes/health_pack.tscn")

const GRID_W: int = 15
const GRID_H: int = 15
const CELL_SIZE: float = 2.0
const ARENA_HALF_X: float = float(GRID_W) * CELL_SIZE / 2.0
const ARENA_HALF_Z: float = float(GRID_H) * CELL_SIZE / 2.0
const WALL_HEIGHT: float = 4.0
const WALL_THICK: float = 0.5
const FLOOR_THICK: float = 0.5

@onready var modifiers_root: Node3D = $ModifiersRoot
@onready var spawn_root: Node3D = $SpawnRoot
@onready var hp_label: Label = $UI/HpLabel
@onready var enemy_hp_label: Label = $UI/EnemyHpLabel
@onready var status_label: Label = $UI/StatusLabel
@onready var damage_flash: ColorRect = $UI/DamageFlash

const FLASH_PEAK: float = 0.45
const FLASH_DECAY: float = 2.5

var _arena_root: Node3D
var _player: PlayerController
var _enemies: Array[EnemyTurret] = []
var _ended: bool = false


func _ready() -> void:
	_build_arena()
	_spawn_player()
	_spawn_enemies()
	_spawn_modifiers()
	_refresh_ui()
	status_label.text = "Kill all turrets. WASD move, Space jump, LMB shoot, Esc release mouse."


func _process(delta: float) -> void:
	_refresh_ui()
	if damage_flash != null and damage_flash.color.a > 0.0:
		var c := damage_flash.color
		c.a = max(c.a - FLASH_DECAY * delta, 0.0)
		damage_flash.color = c


func _build_arena() -> void:
	_arena_root = Node3D.new()
	_arena_root.name = "Arena"
	add_child(_arena_root)
	var room: RoomShape = GameState.current_room
	if room == null:
		push_warning("FightPhase: no current room")
		return
	_build_floor(room)
	_build_walls(room)


func _build_floor(room: RoomShape) -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	_arena_root.add_child(body)
	var shape := BoxShape3D.new()
	shape.size = Vector3(CELL_SIZE, FLOOR_THICK, CELL_SIZE)
	var mesh_res := BoxMesh.new()
	mesh_res.size = Vector3(CELL_SIZE, FLOOR_THICK, CELL_SIZE)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.3, 0.35)
	for cell in room.valid_cells():
		var pos := _cell_to_world(cell) + Vector3(0, -FLOOR_THICK / 2.0, 0)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = pos
		body.add_child(col)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh_res
		mi.material_override = mat
		mi.position = pos
		body.add_child(mi)


func _build_walls(room: RoomShape) -> void:
	var body := StaticBody3D.new()
	body.name = "Walls"
	_arena_root.add_child(body)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.4, 0.5)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for cell in room.valid_cells():
		for d in dirs:
			if room.is_valid(cell + d):
				continue
			_add_wall_segment(body, cell, d, mat)


func _add_wall_segment(body: StaticBody3D, cell: Vector2i, dir: Vector2i, mat: Material) -> void:
	var center := _cell_to_world(cell)
	var off := Vector3(float(dir.x) * CELL_SIZE / 2.0, WALL_HEIGHT / 2.0, float(dir.y) * CELL_SIZE / 2.0)
	var pos := center + off
	var size: Vector3
	if dir.x != 0:
		size = Vector3(WALL_THICK, WALL_HEIGHT, CELL_SIZE)
	else:
		size = Vector3(CELL_SIZE, WALL_HEIGHT, WALL_THICK)
	var col := CollisionShape3D.new()
	var col_shape := BoxShape3D.new()
	col_shape.size = size
	col.shape = col_shape
	col.position = pos
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	body.add_child(mi)


func _cell_to_world(cell: Vector2i) -> Vector3:
	var cx := (float(cell.x) + 0.5) * CELL_SIZE - ARENA_HALF_X
	var cz := (float(cell.y) + 0.5) * CELL_SIZE - ARENA_HALF_Z
	return Vector3(cx, 0.0, cz)


func _spawn_player() -> void:
	_player = PLAYER_SCENE.instantiate()
	var room: RoomShape = GameState.current_room
	var spawn_cell: Vector2i = room.player_spawn_cell if room != null else Vector2i(int(GRID_W / 2.0), 2)
	_player.position = _cell_to_world(spawn_cell) + Vector3(0, 1.0, 0)
	var face_cell: Vector2i = _player_facing_cell(room)
	var to_target := _cell_to_world(face_cell) - _player.position
	to_target.y = 0
	if to_target.length_squared() > 0.0001:
		_player.rotation.y = atan2(-to_target.x, -to_target.z)
	spawn_root.add_child(_player)
	_player.died.connect(_on_player_died)
	_player.damaged.connect(_on_player_damaged)


func _on_player_damaged(_amount: int, _source_pos: Vector3) -> void:
	if damage_flash == null:
		return
	var c := damage_flash.color
	c.a = FLASH_PEAK
	damage_flash.color = c


func _player_facing_cell(room: RoomShape) -> Vector2i:
	if not GameState.current_enemy_spawns.is_empty():
		return GameState.current_enemy_spawns[0]
	if room != null:
		return room.enemy_spawn_cell
	return Vector2i(int(GRID_W / 2.0), GRID_H - 3)


func _spawn_enemies() -> void:
	_enemies.clear()
	var room: RoomShape = GameState.current_room
	var spawns: Array[Vector2i] = GameState.current_enemy_spawns.duplicate()
	if spawns.is_empty():
		var fallback: Vector2i = room.enemy_spawn_cell if room != null else Vector2i(int(GRID_W / 2.0), GRID_H - 3)
		spawns.append(fallback)
	for cell in spawns:
		var enemy: EnemyTurret = ENEMY_SCENE.instantiate()
		enemy.position = _cell_to_world(cell)
		spawn_root.add_child(enemy)
		enemy.died.connect(_on_enemy_died)
		_enemies.append(enemy)


func _spawn_modifiers() -> void:
	for mod in GameState.queued_modifiers:
		var cells: Array = mod.get("cells", [])
		var effect_type: int = int(mod.get("type", -1))
		for c in cells:
			var pos := _cell_to_world(c)
			_spawn_one(effect_type, pos)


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
	var alive: int = 0
	for e in _enemies:
		if is_instance_valid(e) and e.hp > 0:
			alive += 1
	enemy_hp_label.text = "Turrets: %d / %d alive" % [alive, _enemies.size()]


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
	for e in _enemies:
		if is_instance_valid(e) and e.hp > 0:
			return
	_ended = true
	status_label.text = "All turrets destroyed — back to cards in 1.5s..."
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.5).timeout
	GameState.end_fight_phase()


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
