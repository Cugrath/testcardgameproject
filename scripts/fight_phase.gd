extends Node3D

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy_turret.tscn")
const JUMP_PAD_SCENE := preload("res://scenes/jump_pad.tscn")
const HEALTH_PACK_SCENE := preload("res://scenes/health_pack.tscn")
const BAT_SCRIPT := preload("res://scripts/enemy_bat.gd")
const AMMO_CRATE_SCRIPT := preload("res://scripts/ammo_crate.gd")

const CELL_SIZE: float = 2.0
const STEP_HEIGHT: float = 1.2
const WALL_MIN_HEIGHT: float = 4.0
const WALL_JUMP_MARGIN: float = 6.5
const WALL_THICK: float = 0.5
const FLOOR_BOTTOM_Y: float = -1.0
const BAT_ALTITUDE_OFFSET: float = 6.0

@onready var modifiers_root: Node3D = $ModifiersRoot
@onready var spawn_root: Node3D = $SpawnRoot
@onready var hp_label: Label = $UI/HpLabel
@onready var enemy_hp_label: Label = $UI/EnemyHpLabel
@onready var status_label: Label = $UI/StatusLabel
@onready var damage_flash: ColorRect = $UI/DamageFlash
@onready var rifle_bar: ProgressBar = $UI/AmmoPanel/RifleBar
@onready var rifle_label: Label = $UI/AmmoPanel/RifleLabel
@onready var shotgun_bar: ProgressBar = $UI/AmmoPanel/ShotgunBar
@onready var shotgun_label: Label = $UI/AmmoPanel/ShotgunLabel

const FLASH_PEAK: float = 0.45
const FLASH_DECAY: float = 2.5

var _arena_root: Node3D
var _player: PlayerController
var _turrets: Array[EnemyTurret] = []
var _bats: Array = []
var _bat_altitude: float = 6.0
var _arena_half_x: float = 15.0
var _arena_half_z: float = 15.0
var _ended: bool = false


func _ready() -> void:
	_build_arena()
	_spawn_player()
	_spawn_enemies()
	_spawn_bats()
	_spawn_modifiers()
	_refresh_ui()
	status_label.text = "Kill all enemies. WASD move, Space jump, LMB rifle, RMB shotgun, V melee, Esc release mouse."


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
	_arena_half_x = float(room.width()) * CELL_SIZE / 2.0
	_arena_half_z = float(room.height()) * CELL_SIZE / 2.0
	_bat_altitude = float(room.max_height()) * STEP_HEIGHT + BAT_ALTITUDE_OFFSET
	_build_floor(room)
	_build_walls(room)


func _build_floor(room: RoomShape) -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	_arena_root.add_child(body)
	var mats: Array[StandardMaterial3D] = []
	for h in (RoomShape.MAX_CELL_HEIGHT + 1):
		var m := StandardMaterial3D.new()
		var t: float = float(h) / float(maxi(1, RoomShape.MAX_CELL_HEIGHT))
		m.albedo_color = Color(0.3, 0.3, 0.35).lerp(Color(0.5, 0.5, 0.6), t)
		mats.append(m)
	for cell in room.valid_cells():
		var ch: int = room.cell_height(cell)
		var top_y: float = float(ch) * STEP_HEIGHT
		var size_y: float = top_y - FLOOR_BOTTOM_Y
		var center_y: float = (top_y + FLOOR_BOTTOM_Y) * 0.5
		var box_size := Vector3(CELL_SIZE, size_y, CELL_SIZE)
		var pos := _cell_xz(cell) + Vector3(0, center_y, 0)
		var col := CollisionShape3D.new()
		var col_shape := BoxShape3D.new()
		col_shape.size = box_size
		col.shape = col_shape
		col.position = pos
		body.add_child(col)
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = box_size
		mi.mesh = box
		mi.material_override = mats[clampi(ch, 0, mats.size() - 1)]
		mi.position = pos
		body.add_child(mi)


func _build_walls(room: RoomShape) -> void:
	var body := StaticBody3D.new()
	body.name = "Walls"
	_arena_root.add_child(body)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.4, 0.5)
	var wall_height: float = maxf(WALL_MIN_HEIGHT, float(room.max_height()) * STEP_HEIGHT + WALL_JUMP_MARGIN)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for cell in room.valid_cells():
		for d in dirs:
			if room.is_valid(cell + d):
				continue
			_add_wall_segment(body, cell, d, mat, wall_height)


func _add_wall_segment(body: StaticBody3D, cell: Vector2i, dir: Vector2i, mat: Material, wall_height: float) -> void:
	var center_xz := _cell_xz(cell)
	var off := Vector3(float(dir.x) * CELL_SIZE / 2.0, wall_height / 2.0, float(dir.y) * CELL_SIZE / 2.0)
	var pos := center_xz + off
	var size: Vector3
	if dir.x != 0:
		size = Vector3(WALL_THICK, wall_height, CELL_SIZE)
	else:
		size = Vector3(CELL_SIZE, wall_height, WALL_THICK)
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


func _cell_xz(cell: Vector2i) -> Vector3:
	var cx := (float(cell.x) + 0.5) * CELL_SIZE - _arena_half_x
	var cz := (float(cell.y) + 0.5) * CELL_SIZE - _arena_half_z
	return Vector3(cx, 0.0, cz)


func _cell_to_world(cell: Vector2i) -> Vector3:
	var room: RoomShape = GameState.current_room
	var top_y: float = 0.0
	if room != null and room.is_valid(cell):
		top_y = float(room.cell_height(cell)) * STEP_HEIGHT
	return _cell_xz(cell) + Vector3(0, top_y, 0)


func _spawn_player() -> void:
	_player = PLAYER_SCENE.instantiate()
	var room: RoomShape = GameState.current_room
	var spawn_cell: Vector2i = room.player_spawn_cell if room != null else Vector2i(7, 2)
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
	if not GameState.current_bat_spawns.is_empty():
		return GameState.current_bat_spawns[0]
	if room != null:
		return room.enemy_spawn_cell
	return Vector2i(7, 12)


func _spawn_enemies() -> void:
	_turrets.clear()
	var room: RoomShape = GameState.current_room
	var spawns: Array[Vector2i] = GameState.current_enemy_spawns.duplicate()
	if spawns.is_empty() and GameState.current_bat_spawns.is_empty() and room != null and room.is_valid(room.enemy_spawn_cell):
		spawns.append(room.enemy_spawn_cell)
	for cell in spawns:
		var enemy: EnemyTurret = ENEMY_SCENE.instantiate()
		enemy.position = _cell_to_world(cell)
		spawn_root.add_child(enemy)
		enemy.died.connect(_on_enemy_died)
		_turrets.append(enemy)


func _spawn_bats() -> void:
	_bats.clear()
	for cell in GameState.current_bat_spawns:
		var bat = BAT_SCRIPT.new()
		bat.position = _cell_xz(cell) + Vector3(0, _bat_altitude, 0)
		spawn_root.add_child(bat)
		bat.died.connect(_on_enemy_died)
		_bats.append(bat)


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
			var crate = AMMO_CRATE_SCRIPT.new()
			crate.crate_type = randi() % 3
			crate.position = pos + Vector3(0, 0.5, 0)
			modifiers_root.add_child(crate)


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
		_update_ammo_ui()
	var turrets_alive: int = 0
	for t in _turrets:
		if is_instance_valid(t) and t.hp > 0:
			turrets_alive += 1
	var bats_alive: int = 0
	for b in _bats:
		if is_instance_valid(b) and b.hp > 0:
			bats_alive += 1
	enemy_hp_label.text = "Turrets: %d / %d   Bats: %d / %d" % [turrets_alive, _turrets.size(), bats_alive, _bats.size()]


func _update_ammo_ui() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if rifle_bar != null:
		rifle_bar.max_value = _player.max_rifle_ammo
		rifle_bar.value = _player.rifle_ammo
	if rifle_label != null:
		rifle_label.text = "Rifle  %d / %d" % [_player.rifle_ammo, _player.max_rifle_ammo]
	if shotgun_bar != null:
		shotgun_bar.max_value = _player.max_shotgun_ammo
		shotgun_bar.value = _player.shotgun_ammo
	if shotgun_label != null:
		shotgun_label.text = "Shotgun  %d / %d" % [_player.shotgun_ammo, _player.max_shotgun_ammo]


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
	for t in _turrets:
		if is_instance_valid(t) and t.hp > 0:
			return
	for b in _bats:
		if is_instance_valid(b) and b.hp > 0:
			return
	_ended = true
	status_label.text = "All enemies destroyed — back to cards in 1.5s..."
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.5).timeout
	GameState.end_fight_phase()


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
