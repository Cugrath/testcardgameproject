extends Node3D

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy_turret.tscn")
const JUMP_PAD_SCENE := preload("res://scenes/jump_pad.tscn")
const HEALTH_PACK_SCENE := preload("res://scenes/health_pack.tscn")
const BAT_SCRIPT := preload("res://scripts/enemy_bat.gd")
const AMMO_CRATE_SCRIPT := preload("res://scripts/ammo_crate.gd")
const EXPLOSIVE_BARREL_SCRIPT := preload("res://scripts/explosive_barrel.gd")
const TIME_SLOW_BUBBLE_SCRIPT := preload("res://scripts/time_slow_bubble.gd")
const GRAPPLING_HOOK_ANCHOR_SCRIPT := preload("res://scripts/grappling_hook_anchor.gd")
const DECOY_PLAYER_SCRIPT := preload("res://scripts/decoy_player.gd")

const CELL_SIZE: float = 2.0
const STEP_HEIGHT: float = 1.2
const WALL_MIN_HEIGHT: float = 25.0
const WALL_JUMP_MARGIN: float = 20.0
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
@onready var ui: CanvasLayer = $UI

var _hp_bar: ProgressBar
var _battle_result_label: Label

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
var _current_wave_index: int = -1
var _wave_label: Label
var _turret_cells: Dictionary = {}
var _flash_tween: Tween


func _ready() -> void:
	_build_arena()
	_build_extra_ui()
	_spawn_player()
	_spawn_modifiers()
	_update_enemy_count_label()
	status_label.text = "Kill all enemies. WASD move, Space jump, LMB rifle, RMB shotgun, V melee, Q grapple, Esc release mouse."
	_current_wave_index = 0
	_spawn_wave(0)
	if not _has_alive_hostile():
		await _advance_wave()


func _build_extra_ui() -> void:
	if hp_label != null:
		hp_label.visible = false

	_wave_label = Label.new()
	_wave_label.add_theme_font_size_override("font_size", 56)
	_wave_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_wave_label.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0))
	_wave_label.add_theme_constant_override("outline_size", 12)
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_wave_label.anchor_left = 0.0
	_wave_label.anchor_top = 0.0
	_wave_label.anchor_right = 1.0
	_wave_label.anchor_bottom = 0.0
	_wave_label.offset_top = 60.0
	_wave_label.offset_bottom = 140.0
	_wave_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_label.visible = false
	ui.add_child(_wave_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.show_percentage = false
	_hp_bar.anchor_left = 0.0
	_hp_bar.anchor_top = 0.0
	_hp_bar.anchor_right = 0.0
	_hp_bar.anchor_bottom = 0.0
	_hp_bar.offset_left = 20.0
	_hp_bar.offset_top = 22.0
	_hp_bar.offset_right = 260.0
	_hp_bar.offset_bottom = 44.0
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.25, 0.85, 0.35)
	fill.set_corner_radius_all(2)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.15, 0.15, 0.15, 0.85)
	bg.set_corner_radius_all(2)
	_hp_bar.add_theme_stylebox_override("background", bg)
	ui.add_child(_hp_bar)

	_battle_result_label = Label.new()
	_battle_result_label.add_theme_font_size_override("font_size", 96)
	_battle_result_label.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0))
	_battle_result_label.add_theme_constant_override("outline_size", 16)
	_battle_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_battle_result_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_battle_result_label.anchor_left = 0.0
	_battle_result_label.anchor_top = 0.0
	_battle_result_label.anchor_right = 1.0
	_battle_result_label.anchor_bottom = 1.0
	_battle_result_label.offset_top = -120.0
	_battle_result_label.offset_bottom = -120.0
	_battle_result_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_result_label.visible = false
	ui.add_child(_battle_result_label)


func _show_battle_result(text: String, color: Color) -> void:
	if _battle_result_label == null:
		return
	_battle_result_label.text = text
	_battle_result_label.add_theme_color_override("font_color", color)
	_battle_result_label.visible = true
	if status_label != null:
		status_label.text = ""


func _show_wave_indicator(num: int, total: int) -> void:
	if _wave_label == null:
		return
	if total > 1:
		_wave_label.text = "Wave %d / %d" % [num, total]
	else:
		_wave_label.text = "Wave %d" % num
	_wave_label.modulate = Color(1, 1, 1, 1)
	_wave_label.visible = true
	var tw := create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(_wave_label, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func() -> void: if _wave_label != null: _wave_label.visible = false)


func _has_alive_hostile() -> bool:
	for t in _turrets:
		if is_instance_valid(t) and t.hp > 0:
			return true
	for b in _bats:
		if is_instance_valid(b) and b.hp > 0:
			return true
	return false


func _advance_wave() -> void:
	while true:
		var next_index: int = _current_wave_index + 1
		if next_index >= GameState.current_waves.size():
			_ended = true
			GameState.save_player_stats(_player)
			_show_battle_result("BATTLE WON", Color(1, 0.95, 0.4))
			await get_tree().create_timer(1.5).timeout
			GameState.end_fight_phase()
			return
		_current_wave_index = next_index
		await get_tree().create_timer(1.0).timeout
		if _ended:
			return
		_spawn_wave(next_index)
		if _has_alive_hostile():
			return


## _process intentionally removed; UI is signal-driven and the damage flash
## decay runs via a Tween created in _on_player_damaged.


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
	var heights: int = RoomShape.MAX_CELL_HEIGHT + 1
	var mats: Array[StandardMaterial3D] = []
	var shapes: Array[BoxShape3D] = []
	var meshes: Array[BoxMesh] = []
	var center_ys: PackedFloat32Array = PackedFloat32Array()
	center_ys.resize(heights)
	for h in heights:
		var m := StandardMaterial3D.new()
		var t: float = float(h) / float(maxi(1, RoomShape.MAX_CELL_HEIGHT))
		m.albedo_color = Color(0.3, 0.3, 0.35).lerp(Color(0.5, 0.5, 0.6), t)
		mats.append(m)
		var top_y: float = float(h) * STEP_HEIGHT
		var size_y: float = top_y - FLOOR_BOTTOM_Y
		center_ys[h] = (top_y + FLOOR_BOTTOM_Y) * 0.5
		var box_size := Vector3(CELL_SIZE, size_y, CELL_SIZE)
		var col_shape := BoxShape3D.new()
		col_shape.size = box_size
		shapes.append(col_shape)
		var box_mesh := BoxMesh.new()
		box_mesh.size = box_size
		meshes.append(box_mesh)
	for cell in room.valid_cells():
		var ch: int = clampi(room.cell_height(cell), 0, heights - 1)
		var pos := _cell_xz(cell) + Vector3(0, center_ys[ch], 0)
		var col := CollisionShape3D.new()
		col.shape = shapes[ch]
		col.position = pos
		body.add_child(col)
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[ch]
		mi.material_override = mats[ch]
		mi.position = pos
		body.add_child(mi)


func _build_walls(room: RoomShape) -> void:
	var body := StaticBody3D.new()
	body.name = "Walls"
	_arena_root.add_child(body)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.4, 0.5)
	var wall_height: float = maxf(WALL_MIN_HEIGHT, float(room.max_height()) * STEP_HEIGHT + WALL_JUMP_MARGIN)
	var size_x_aligned := Vector3(WALL_THICK, wall_height, CELL_SIZE)
	var size_z_aligned := Vector3(CELL_SIZE, wall_height, WALL_THICK)
	var shape_x := BoxShape3D.new()
	shape_x.size = size_x_aligned
	var shape_z := BoxShape3D.new()
	shape_z.size = size_z_aligned
	var mesh_x := BoxMesh.new()
	mesh_x.size = size_x_aligned
	var mesh_z := BoxMesh.new()
	mesh_z.size = size_z_aligned
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for cell in room.valid_cells():
		for d in dirs:
			if room.is_valid(cell + d):
				continue
			var x_aligned: bool = d.x != 0
			var shape: BoxShape3D = shape_x if x_aligned else shape_z
			var mesh: BoxMesh = mesh_x if x_aligned else mesh_z
			_add_wall_segment(body, cell, d, mat, shape, mesh, wall_height)


func _add_wall_segment(body: StaticBody3D, cell: Vector2i, dir: Vector2i, mat: Material, shape: BoxShape3D, mesh: BoxMesh, wall_height: float) -> void:
	var center_xz := _cell_xz(cell)
	var off := Vector3(float(dir.x) * CELL_SIZE / 2.0, wall_height / 2.0, float(dir.y) * CELL_SIZE / 2.0)
	var pos := center_xz + off
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = pos
	body.add_child(col)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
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
	_player.hp_changed.connect(_on_player_hp_changed)
	_player.ammo_changed.connect(_on_player_ammo_changed)
	GameState.apply_to_player(_player)


func _on_player_damaged(_amount: int, _source_pos: Vector3) -> void:
	if damage_flash == null:
		return
	var c := damage_flash.color
	c.a = FLASH_PEAK
	damage_flash.color = c
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	var fade_time: float = FLASH_PEAK / FLASH_DECAY
	_flash_tween.tween_property(damage_flash, "color:a", 0.0, fade_time)


func _on_player_hp_changed(p_hp: int, p_max_hp: int) -> void:
	if _hp_bar != null:
		_hp_bar.max_value = max(p_max_hp, 1)
		_hp_bar.value = p_hp


func _on_player_ammo_changed() -> void:
	_update_ammo_ui()


func _player_facing_cell(room: RoomShape) -> Vector2i:
	if not GameState.current_enemy_spawns.is_empty():
		return GameState.current_enemy_spawns[0]
	if not GameState.current_bat_spawns.is_empty():
		return GameState.current_bat_spawns[0]
	if room != null:
		return room.enemy_spawn_cell
	return Vector2i(7, 12)


func _spawn_wave(index: int) -> void:
	if index < 0 or index >= GameState.current_waves.size():
		return
	_turrets.clear()
	_bats.clear()
	var wave: Dictionary = GameState.current_waves[index]
	var turret_cells: Array = wave.get("turret_cells", [])
	var bat_cells: Array = wave.get("bat_cells", [])
	var room: RoomShape = GameState.current_room
	if index == 0 and turret_cells.is_empty() and bat_cells.is_empty() and room != null and room.is_valid(room.enemy_spawn_cell):
		turret_cells = [room.enemy_spawn_cell]
	var converter_cells: Dictionary = _collect_converter_cells()
	for cell in turret_cells:
		if _turret_cells.has(cell):
			var prev = _turret_cells[cell]
			if is_instance_valid(prev):
				prev.queue_free()
			_turret_cells.erase(cell)
		var enemy: EnemyTurret = ENEMY_SCENE.instantiate()
		enemy.position = _cell_to_world(cell)
		var friendly := converter_cells.has(cell)
		if friendly:
			enemy.set_friendly(true)
		spawn_root.add_child(enemy)
		_turret_cells[cell] = enemy
		if not friendly:
			enemy.died.connect(_on_enemy_died)
			_turrets.append(enemy)
	for cell in bat_cells:
		var bat = BAT_SCRIPT.new()
		var jitter := Vector3(randf_range(-0.7, 0.7), randf_range(-0.4, 0.4), randf_range(-0.7, 0.7))
		bat.position = _cell_xz(cell) + Vector3(0, _bat_altitude, 0) + jitter
		var friendly := converter_cells.has(cell)
		if friendly:
			bat.set_friendly(true)
		spawn_root.add_child(bat)
		if not friendly:
			bat.died.connect(_on_enemy_died)
			_bats.append(bat)
	_show_wave_indicator(index + 1, GameState.current_waves.size())
	_update_enemy_count_label()


func _collect_converter_cells() -> Dictionary:
	var d: Dictionary = {}
	for mod in GameState.queued_modifiers:
		if int(mod.get("type", -1)) == CardData.EffectType.ENEMY_CONVERTER:
			for c in mod.get("cells", []):
				d[c] = true
	return d


func _spawn_modifiers() -> void:
	for mod in GameState.queued_modifiers:
		var cells: Array = mod.get("cells", [])
		var effect_type: int = int(mod.get("type", -1))
		var shape_mode: int = int(mod.get("shape_mode", 0))
		if shape_mode == CardData.ShapeMode.LINE and cells.size() > 1:
			_spawn_line(effect_type, cells)
		else:
			for c in cells:
				var pos := _cell_to_world(c)
				_spawn_one(effect_type, pos)


func _spawn_line(effect_type: int, cells: Array) -> void:
	var n: int = cells.size()
	if n < 2:
		if n == 1:
			_spawn_one(effect_type, _cell_to_world(cells[0]))
		return
	var first_world: Vector3 = _cell_to_world(cells[0])
	var last_world: Vector3 = _cell_to_world(cells[n - 1])
	var center: Vector3 = (first_world + last_world) * 0.5
	var step: float = first_world.distance_to(_cell_to_world(cells[1]))
	var span: float = step * float(n - 1) + CELL_SIZE
	var dx: float = last_world.x - first_world.x
	var dz: float = last_world.z - first_world.z
	var rot_y: float = atan2(-dz, dx)
	match effect_type:
		CardData.EffectType.COVER:
			var wall := _make_static_box(Vector3(span, 2.0, 0.4), Color(0.5, 0.3, 0.1))
			wall.position = center + Vector3(0, 1.0, 0)
			wall.rotation.y = rot_y
			modifiers_root.add_child(wall)
		CardData.EffectType.PLATFORM:
			var p := _make_static_box(Vector3(span, 0.4, CELL_SIZE), Color(0.6, 0.6, 0.65))
			p.position = center + Vector3(0, 3.0, 0)
			p.rotation.y = rot_y
			modifiers_root.add_child(p)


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
		CardData.EffectType.EXPLOSIVE_BARREL:
			var b = EXPLOSIVE_BARREL_SCRIPT.new()
			b.position = pos
			modifiers_root.add_child(b)
		CardData.EffectType.TIME_SLOW_BUBBLE:
			var bub = TIME_SLOW_BUBBLE_SCRIPT.new()
			bub.position = pos + Vector3(0, 2.0, 0)
			modifiers_root.add_child(bub)
		CardData.EffectType.GRAPPLING_HOOK:
			var anchor = GRAPPLING_HOOK_ANCHOR_SCRIPT.new()
			anchor.position = pos + Vector3(0, 5.0, 0)
			modifiers_root.add_child(anchor)
		CardData.EffectType.DECOY_PLAYER:
			var d = DECOY_PLAYER_SCRIPT.new()
			d.position = pos
			modifiers_root.add_child(d)
		CardData.EffectType.ENEMY_CONVERTER:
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


func _update_enemy_count_label() -> void:
	if enemy_hp_label == null:
		return
	var turrets_total: int = _turrets.size()
	var bats_total: int = _bats.size()
	var turrets_killed: int = 0
	for t in _turrets:
		if not is_instance_valid(t) or t.hp <= 0:
			turrets_killed += 1
	var bats_killed: int = 0
	for b in _bats:
		if not is_instance_valid(b) or b.hp <= 0:
			bats_killed += 1
	enemy_hp_label.text = "Turrets killed: %d / %d   Bats killed: %d / %d" % [turrets_killed, turrets_total, bats_killed, bats_total]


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
	GameState.save_player_stats(_player)
	_show_battle_result("BATTLE LOST", Color(1, 0.4, 0.4))
	await get_tree().create_timer(2.0).timeout
	GameState.end_fight_phase()


func _on_enemy_died() -> void:
	_update_enemy_count_label()
	if _ended:
		return
	if _has_alive_hostile():
		return
	await _advance_wave()


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
