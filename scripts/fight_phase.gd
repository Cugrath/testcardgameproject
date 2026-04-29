extends Node3D

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy_turret.tscn")
const JUMP_PAD_SCENE := preload("res://scenes/jump_pad.tscn")
const HEALTH_PACK_SCENE := preload("res://scenes/health_pack.tscn")
const BAT_SCRIPT := preload("res://scripts/enemy_bat.gd")
const CRAWLER_SCRIPT := preload("res://scripts/enemy_crawler.gd")
const AMMO_CRATE_SCRIPT := preload("res://scripts/ammo_crate.gd")
const EXPLOSIVE_BARREL_SCRIPT := preload("res://scripts/explosive_barrel.gd")
const TIME_SLOW_BUBBLE_SCRIPT := preload("res://scripts/time_slow_bubble.gd")
const GRAPPLING_HOOK_ANCHOR_SCRIPT := preload("res://scripts/grappling_hook_anchor.gd")
const DECOY_PLAYER_SCRIPT := preload("res://scripts/decoy_player.gd")
const TESLA_COIL_SCRIPT := preload("res://scripts/tesla_coil.gd")
const FLAME_TURRET_SCRIPT := preload("res://scripts/flame_turret.gd")
const VICTORY_SEQUENCE_SCRIPT := preload("res://scripts/victory_sequence.gd")
const BOSS_DRONE_SCRIPT := preload("res://scripts/boss_drone.gd")
const HEAL_TURRET_SCRIPT := preload("res://scripts/heal_turret.gd")
const BLACK_HOLE_SCRIPT := preload("res://scripts/black_hole.gd")
const BANNER_SCRIPT := preload("res://scripts/banner.gd")
const AMMO_PICKUP_SCRIPT := preload("res://scripts/ammo_pickup.gd")
# 70% rifle / 30% shotgun on enemy drop.
const AMMO_PICKUP_SHOTGUN_CHANCE: float = 0.30
# Per-kind drop chance. Bats are weak so they drop less; turrets/crawlers drop
# at a flat 30%. Boss always drops.
const AMMO_DROP_CHANCE_TURRET: float = 0.30
const AMMO_DROP_CHANCE_CRAWLER: float = 0.30
const AMMO_DROP_CHANCE_BAT: float = 0.10
const AMMO_DROP_CHANCE_BOSS: float = 1.0

const CELL_SIZE: float = 2.0
const STEP_HEIGHT: float = 1.2
const WALL_MIN_HEIGHT: float = 25.0
const WALL_JUMP_MARGIN: float = 20.0
const WALL_THICK: float = 0.5
const FLOOR_BOTTOM_Y: float = -2.0
const BAT_ALTITUDE_OFFSET: float = 6.0
const STAIR_STEPS_PER_CELL: int = 4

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

var _arena_root: NavigationRegion3D
var _player: PlayerController
var _turrets: Array[EnemyTurret] = []
var _bats: Array = []
var _crawlers: Array = []
var _boss: Node3D  # set when is_boss_fight; tracked separately for win check
# Cumulative stack offsets across all waves so a wave-2 cover stacks on top of
# a wave-1 platform on the same cell.
var _stack_offsets: Dictionary = {}
var _bat_altitude: float = 6.0
var _arena_half_x: float = 15.0
var _arena_half_z: float = 15.0
var _ended: bool = false
var _current_wave_index: int = -1
var _wave_label: Label
var _turret_cells: Dictionary = {}
var _flash_tween: Tween
# Track which enemies are elites for gold rewards.
var _elite_set: Dictionary = {}  # instance_id -> true


func _ready() -> void:
	_build_arena()
	_build_extra_ui()
	_spawn_player()
	_spawn_modifiers_for_wave(0)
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
	for c in _crawlers:
		if is_instance_valid(c) and c.hp > 0:
			return true
	if _boss != null and is_instance_valid(_boss) and not _boss.is_dead():
		return true
	return false


func _advance_wave() -> void:
	while true:
		var next_index: int = _current_wave_index + 1
		if next_index >= GameState.current_waves.size():
			_ended = true
			# Per-fight base gold (elite multiplier + boss flat bonus on top).
			var base_gold: int = GameState.GOLD_PER_FIGHT_BASE
			if GameState.is_elite_fight:
				base_gold = int(round(base_gold * GameState.GOLD_ELITE_FIGHT_MULT))
			if GameState.is_boss_fight:
				base_gold += GameState.GOLD_BOSS_FIGHT_BASE
			GameState.add_gold(base_gold)
			GameState.grenade_launcher_active = false  # consumable: 1 fight only
			GameState.tesla_rifle_active = false
			GameState.flamethrower_active = false
			GameState.save_player_stats(_player)
			# Full rapture on every win — slow-mo, light pillar, sparkles, ascent.
			var seq := VICTORY_SEQUENCE_SCRIPT.new() as Node
			add_child(seq)
			await seq.run(_player, modifiers_root, _battle_result_label, true)
			seq.queue_free()
			GameState.end_fight_phase()
			return
		_current_wave_index = next_index
		await get_tree().create_timer(1.0).timeout
		if _ended:
			return
		# Spawn this wave's modifiers (cards the player tagged for wave N).
		# Earlier waves' mods stay in the world from when they were spawned.
		_spawn_modifiers_for_wave(next_index)
		_spawn_wave(next_index)
		if _has_alive_hostile():
			return


## _process intentionally removed; UI is signal-driven and the damage flash
## decay runs via a Tween created in _on_player_damaged.


func _build_arena() -> void:
	_arena_root = NavigationRegion3D.new()
	_arena_root.name = "Arena"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.4
	nav_mesh.agent_height = 0.9
	nav_mesh.agent_max_climb = 1.3
	nav_mesh.agent_max_slope = 50.0
	nav_mesh.cell_size = 0.25
	# Match the navigation map's default cell_height (0.25) so the bake
	# doesn't warn about rasterization mismatch.
	nav_mesh.cell_height = 0.25
	# Parse static colliders directly instead of GPU meshes (avoids the
	# expensive RenderingServer round-trip during runtime bake). Uses the
	# setter method instead of property assignment because the property
	# accessor name varies across Godot 4.x point releases.
	nav_mesh.set_parsed_geometry_type(NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS)
	_arena_root.navigation_mesh = nav_mesh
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
	# Synchronous bake so crawlers spawn with a valid navmesh; otherwise
	# they sit still until the threaded bake finishes a few frames later.
	_arena_root.bake_navigation_mesh(false)


func _build_floor(room: RoomShape) -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	_arena_root.add_child(body)
	var min_h: int = RoomShape.MIN_CELL_HEIGHT
	var max_h: int = RoomShape.MAX_CELL_HEIGHT
	var heights: int = max_h - min_h + 1
	var flat_mats: Array[StandardMaterial3D] = []
	var flat_shapes: Array[BoxShape3D] = []
	var flat_meshes: Array[BoxMesh] = []
	var flat_center_ys: PackedFloat32Array = PackedFloat32Array()
	flat_center_ys.resize(heights)
	var arena_tint: Color = GameState.act_arena_tint()
	for i in heights:
		var h: int = min_h + i
		var t: float = float(i) / float(maxi(1, heights - 1))
		var m := StandardMaterial3D.new()
		if h < 0:
			# Pit floor: cool dark cyan tint so it reads as "down".
			m.albedo_color = Color(0.16, 0.20, 0.24) * arena_tint
		else:
			m.albedo_color = Color(0.3, 0.3, 0.35).lerp(Color(0.55, 0.55, 0.62), t) * arena_tint
		flat_mats.append(m)
		var top_y: float = float(h) * STEP_HEIGHT
		var size_y: float = top_y - FLOOR_BOTTOM_Y
		flat_center_ys[i] = (top_y + FLOOR_BOTTOM_Y) * 0.5
		var box_size := Vector3(CELL_SIZE, size_y, CELL_SIZE)
		var col_shape := BoxShape3D.new()
		col_shape.size = box_size
		flat_shapes.append(col_shape)
		var box_mesh := BoxMesh.new()
		box_mesh.size = box_size
		flat_meshes.append(box_mesh)
	var slope_shapes: Dictionary = {}  # key Vector2i(base_h, dir) -> ConvexPolygonShape3D
	var slope_meshes: Dictionary = {}  # key Vector2i(base_h, dir) -> ArrayMesh
	var stair_meshes: Dictionary = {}  # key Vector2i(base_h, dir) -> ArrayMesh
	var slope_mat := StandardMaterial3D.new()
	slope_mat.albedo_color = Color(0.32, 0.40, 0.46) * arena_tint
	var stair_mat := StandardMaterial3D.new()
	stair_mat.albedo_color = Color(0.46, 0.40, 0.32) * arena_tint
	for cell in room.valid_cells():
		var kind: int = room.cell_kind(cell)
		var pos_xz := _cell_xz(cell)
		match kind:
			RoomShape.CellKind.FLAT:
				var ch: int = clampi(room.cell_height(cell), min_h, max_h)
				var idx: int = ch - min_h
				var pos := pos_xz + Vector3(0, flat_center_ys[idx], 0)
				var col := CollisionShape3D.new()
				col.shape = flat_shapes[idx]
				col.position = pos
				body.add_child(col)
				var mi := MeshInstance3D.new()
				mi.mesh = flat_meshes[idx]
				mi.material_override = flat_mats[idx]
				mi.position = pos
				body.add_child(mi)
			RoomShape.CellKind.SLOPE, RoomShape.CellKind.STAIR:
				var base_h: int = clampi(room.cell_base_height(cell), min_h, max_h - 1)
				var dir: int = room.cell_slope_dir(cell)
				var key := Vector2i(base_h, dir)
				if not slope_shapes.has(key):
					slope_shapes[key] = _make_slope_collision(base_h, dir)
				var col2 := CollisionShape3D.new()
				col2.shape = slope_shapes[key]
				col2.position = pos_xz
				body.add_child(col2)
				var mi2 := MeshInstance3D.new()
				if kind == RoomShape.CellKind.STAIR:
					if not stair_meshes.has(key):
						stair_meshes[key] = _make_stair_mesh(base_h, dir)
					mi2.mesh = stair_meshes[key]
					mi2.material_override = stair_mat
				else:
					if not slope_meshes.has(key):
						slope_meshes[key] = _make_slope_mesh(base_h, dir)
					mi2.mesh = slope_meshes[key]
					mi2.material_override = slope_mat
				mi2.position = pos_xz
				body.add_child(mi2)


# Returns the 4 top-corner Y values for a slope cell with the given base
# height (top = base + 1) and rise direction.
# Indices: 0 = NW (-X, -Z), 1 = NE (+X, -Z), 2 = SE (+X, +Z), 3 = SW (-X, +Z).
func _slope_top_corner_ys(base_h: int, dir: int) -> PackedFloat32Array:
	var base_y: float = float(base_h) * STEP_HEIGHT
	var top_y: float = float(base_h + 1) * STEP_HEIGHT
	var ys := PackedFloat32Array([base_y, base_y, base_y, base_y])
	match dir:
		RoomShape.SlopeDir.E:
			ys[1] = top_y
			ys[2] = top_y
		RoomShape.SlopeDir.W:
			ys[0] = top_y
			ys[3] = top_y
		RoomShape.SlopeDir.N:
			ys[0] = top_y
			ys[1] = top_y
		RoomShape.SlopeDir.S:
			ys[2] = top_y
			ys[3] = top_y
	return ys


func _make_slope_collision(base_h: int, dir: int) -> ConvexPolygonShape3D:
	var hx: float = CELL_SIZE * 0.5
	var hz: float = CELL_SIZE * 0.5
	var top_ys := _slope_top_corner_ys(base_h, dir)
	var pts := PackedVector3Array([
		Vector3(-hx, FLOOR_BOTTOM_Y, -hz),
		Vector3(hx, FLOOR_BOTTOM_Y, -hz),
		Vector3(hx, FLOOR_BOTTOM_Y, hz),
		Vector3(-hx, FLOOR_BOTTOM_Y, hz),
		Vector3(-hx, top_ys[0], -hz),
		Vector3(hx, top_ys[1], -hz),
		Vector3(hx, top_ys[2], hz),
		Vector3(-hx, top_ys[3], hz),
	])
	var s := ConvexPolygonShape3D.new()
	s.points = pts
	return s


func _make_slope_mesh(base_h: int, dir: int) -> ArrayMesh:
	var hx: float = CELL_SIZE * 0.5
	var hz: float = CELL_SIZE * 0.5
	var top_ys := _slope_top_corner_ys(base_h, dir)
	var nw_t := Vector3(-hx, top_ys[0], -hz)
	var ne_t := Vector3(hx, top_ys[1], -hz)
	var se_t := Vector3(hx, top_ys[2], hz)
	var sw_t := Vector3(-hx, top_ys[3], hz)
	var nw_b := Vector3(-hx, FLOOR_BOTTOM_Y, -hz)
	var ne_b := Vector3(hx, FLOOR_BOTTOM_Y, -hz)
	var se_b := Vector3(hx, FLOOR_BOTTOM_Y, hz)
	var sw_b := Vector3(-hx, FLOOR_BOTTOM_Y, hz)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Top (slanted), facing up.
	_add_quad(st, nw_t, ne_t, se_t, sw_t)
	# Bottom, facing down (reverse winding).
	_add_quad(st, sw_b, se_b, ne_b, nw_b)
	# North face (-Z), outward normal -Z.
	_add_quad(st, nw_b, ne_b, ne_t, nw_t)
	# East face (+X), outward normal +X.
	_add_quad(st, ne_b, se_b, se_t, ne_t)
	# South face (+Z), outward normal +Z.
	_add_quad(st, se_b, sw_b, sw_t, se_t)
	# West face (-X), outward normal -X.
	_add_quad(st, sw_b, nw_b, nw_t, sw_t)
	st.generate_normals()
	return st.commit()


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


func _add_box(st: SurfaceTool, min_p: Vector3, max_p: Vector3) -> void:
	# 8 corners of the AABB.
	var p000 := Vector3(min_p.x, min_p.y, min_p.z)
	var p100 := Vector3(max_p.x, min_p.y, min_p.z)
	var p110 := Vector3(max_p.x, max_p.y, min_p.z)
	var p010 := Vector3(min_p.x, max_p.y, min_p.z)
	var p001 := Vector3(min_p.x, min_p.y, max_p.z)
	var p101 := Vector3(max_p.x, min_p.y, max_p.z)
	var p111 := Vector3(max_p.x, max_p.y, max_p.z)
	var p011 := Vector3(min_p.x, max_p.y, max_p.z)
	# Top (+Y).
	_add_quad(st, p010, p110, p111, p011)
	# Bottom (-Y).
	_add_quad(st, p001, p101, p100, p000)
	# North (-Z).
	_add_quad(st, p000, p100, p110, p010)
	# East (+X).
	_add_quad(st, p100, p101, p111, p110)
	# South (+Z).
	_add_quad(st, p101, p001, p011, p111)
	# West (-X).
	_add_quad(st, p001, p000, p010, p011)


func _make_stair_mesh(base_h: int, dir: int) -> ArrayMesh:
	var hx: float = CELL_SIZE * 0.5
	var hz: float = CELL_SIZE * 0.5
	var base_y: float = float(base_h) * STEP_HEIGHT
	var rise_per_step: float = STEP_HEIGHT / float(STAIR_STEPS_PER_CELL)
	var depth_per_step: float = CELL_SIZE / float(STAIR_STEPS_PER_CELL)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in STAIR_STEPS_PER_CELL:
		var step_top_y: float = base_y + float(i + 1) * rise_per_step
		var min_p: Vector3
		var max_p: Vector3
		match dir:
			RoomShape.SlopeDir.E:
				min_p = Vector3(-hx + float(i) * depth_per_step, FLOOR_BOTTOM_Y, -hz)
				max_p = Vector3(-hx + float(i + 1) * depth_per_step, step_top_y, hz)
			RoomShape.SlopeDir.W:
				min_p = Vector3(hx - float(i + 1) * depth_per_step, FLOOR_BOTTOM_Y, -hz)
				max_p = Vector3(hx - float(i) * depth_per_step, step_top_y, hz)
			RoomShape.SlopeDir.N:
				min_p = Vector3(-hx, FLOOR_BOTTOM_Y, hz - float(i + 1) * depth_per_step)
				max_p = Vector3(hx, step_top_y, hz - float(i) * depth_per_step)
			RoomShape.SlopeDir.S:
				min_p = Vector3(-hx, FLOOR_BOTTOM_Y, -hz + float(i) * depth_per_step)
				max_p = Vector3(hx, step_top_y, -hz + float(i + 1) * depth_per_step)
		_add_box(st, min_p, max_p)
	st.generate_normals()
	return st.commit()


func _build_walls(room: RoomShape) -> void:
	var body := StaticBody3D.new()
	body.name = "Walls"
	_arena_root.add_child(body)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.4, 0.5) * GameState.act_arena_tint()
	var wall_top_y: float = maxf(WALL_MIN_HEIGHT, float(room.max_height()) * STEP_HEIGHT + WALL_JUMP_MARGIN)
	var wall_size_y: float = wall_top_y - FLOOR_BOTTOM_Y
	var wall_center_y: float = (wall_top_y + FLOOR_BOTTOM_Y) * 0.5
	var size_x_aligned := Vector3(WALL_THICK, wall_size_y, CELL_SIZE)
	var size_z_aligned := Vector3(CELL_SIZE, wall_size_y, WALL_THICK)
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
			_add_wall_segment(body, cell, d, mat, shape, mesh, wall_center_y)


func _add_wall_segment(body: StaticBody3D, cell: Vector2i, dir: Vector2i, mat: Material, shape: BoxShape3D, mesh: BoxMesh, wall_center_y: float) -> void:
	var center_xz := _cell_xz(cell)
	var off := Vector3(float(dir.x) * CELL_SIZE / 2.0, wall_center_y, float(dir.y) * CELL_SIZE / 2.0)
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
	_crawlers.clear()
	# Boss fights replace the entire spawn with a single custom enemy. Wave 0
	# is the only wave for boss fights (game_state pushes one empty wave).
	if GameState.is_boss_fight and index == 0:
		_spawn_boss()
		return
	var wave: Dictionary = GameState.current_waves[index]
	var turret_cells: Array = wave.get("turret_cells", [])
	var bat_cells: Array = wave.get("bat_cells", [])
	var crawler_cells: Array = wave.get("crawler_cells", [])
	var room: RoomShape = GameState.current_room
	if index == 0 and turret_cells.is_empty() and bat_cells.is_empty() and crawler_cells.is_empty() and room != null and room.is_valid(room.enemy_spawn_cell):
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
			_apply_act_scaling(enemy)
			if GameState.is_elite_fight or GameState.is_boss_fight:
				_apply_elite(enemy)
				_elite_set[enemy.get_instance_id()] = true
			enemy.died.connect(_on_hostile_died.bind("turret", enemy))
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
			_apply_act_scaling(bat)
			if GameState.is_elite_fight or GameState.is_boss_fight:
				_apply_elite(bat)
				_elite_set[bat.get_instance_id()] = true
			bat.died.connect(_on_hostile_died.bind("bat", bat))
			_bats.append(bat)
	for cell in crawler_cells:
		var crawler = CRAWLER_SCRIPT.new()
		var jitter2 := Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4))
		crawler.position = _cell_to_world(cell) + Vector3(0, 0.5, 0) + jitter2
		var friendly2 := converter_cells.has(cell)
		if friendly2:
			crawler.set_friendly(true)
		spawn_root.add_child(crawler)
		if not friendly2:
			_apply_act_scaling(crawler)
			if GameState.is_elite_fight or GameState.is_boss_fight:
				_apply_elite(crawler)
				_elite_set[crawler.get_instance_id()] = true
			crawler.died.connect(_on_hostile_died.bind("crawler", crawler))
			_crawlers.append(crawler)
	_show_wave_indicator(index + 1, GameState.current_waves.size())
	_update_enemy_count_label()


func _spawn_boss() -> void:
	# Currently only act 1 has a custom boss; later acts can branch here.
	if GameState.current_act != 1:
		return
	var room: RoomShape = GameState.current_room
	var spawn_cell: Vector2i = room.enemy_spawn_cell if room != null else Vector2i(8, 8)
	var spawn_world: Vector3 = _cell_to_world(spawn_cell)
	var boss = BOSS_DRONE_SCRIPT.new()
	spawn_root.add_child(boss)
	boss.global_position = Vector3(spawn_world.x, BossDrone.HOVER_Y, spawn_world.z)
	boss.died.connect(_on_hostile_died.bind("boss", boss))
	boss.parts_changed.connect(_update_enemy_count_label)
	_boss = boss
	# ENEMY_CONVERTER fallback for boss fights: there's no enemy to flip on the
	# placed cell, so spawn a friendly turret there instead. Gives the card a
	# meaningful boss-fight use (a permanent ally fighting alongside the player).
	var converter_cells: Dictionary = _collect_converter_cells()
	for cell in converter_cells:
		var ally: EnemyTurret = ENEMY_SCENE.instantiate()
		ally.position = _cell_to_world(cell)
		ally.set_friendly(true)
		spawn_root.add_child(ally)
		_turret_cells[cell] = ally
	_show_wave_indicator(1, 1)
	_update_enemy_count_label()


func _collect_converter_cells() -> Dictionary:
	var d: Dictionary = {}
	for mod in GameState.queued_modifiers:
		if int(mod.get("type", -1)) == CardData.EffectType.ENEMY_CONVERTER:
			for c in mod.get("cells", []):
				d[c] = true
	return d


func _spawn_modifiers_for_wave(wave_idx: int) -> void:
	# Spawn only the mods tagged for this wave; the persistent _stack_offsets
	# carries height info from prior waves so a wave-2 cover stacks on top of
	# a wave-1 platform at the same cell.
	for mod in GameState.modifiers_for_wave(wave_idx):
		var cells: Array = mod.get("cells", [])
		var effect_type: int = int(mod.get("type", -1))
		var shape_mode: int = int(mod.get("shape_mode", 0))
		var is_upgraded: bool = bool(mod.get("is_upgraded", false))
		var surface_inc: float = _surface_top_increment(effect_type)
		if shape_mode == CardData.ShapeMode.LINE and cells.size() > 1:
			var max_offset: float = 0.0
			for c in cells:
				max_offset = maxf(max_offset, float(_stack_offsets.get(c, 0.0)))
			_spawn_line(effect_type, cells, max_offset)
			if surface_inc > 0.0:
				# The line mesh's top sits at avg_floor + max_offset + surface_inc.
				# Each cell's new offset is that top minus its own floor, so the
				# next mod stacks correctly even when the line crosses a slope.
				var first_floor: float = _cell_to_world(cells[0]).y
				var last_floor: float = _cell_to_world(cells[cells.size() - 1]).y
				var avg_floor: float = (first_floor + last_floor) * 0.5
				var line_top_y: float = avg_floor + max_offset + surface_inc
				for c in cells:
					var cell_floor: float = _cell_to_world(c).y
					var new_offset: float = line_top_y - cell_floor
					_stack_offsets[c] = maxf(float(_stack_offsets.get(c, 0.0)), new_offset)
		else:
			for c in cells:
				var offset: float = float(_stack_offsets.get(c, 0.0))
				var pos := _cell_to_world(c) + Vector3(0, offset, 0)
				_spawn_one(effect_type, pos, is_upgraded)
				if surface_inc > 0.0:
					_stack_offsets[c] = offset + surface_inc


func _surface_top_increment(effect_type: int) -> float:
	# How far above the spawn surface this mod's "stand-on" top sits. 0 means
	# the mod is a volume effect that doesn't contribute a new stand-on level.
	match effect_type:
		CardData.EffectType.PLATFORM:
			return 3.2  # 3.0 center + 0.2 half-thickness
		CardData.EffectType.COVER:
			return 8.0  # 4.0 center + 4.0 half-height
	return 0.0


func _spawn_line(effect_type: int, cells: Array, stack_y: float = 0.0) -> void:
	var n: int = cells.size()
	if n < 2:
		if n == 1:
			_spawn_one(effect_type, _cell_to_world(cells[0]) + Vector3(0, stack_y, 0))
		return
	var first_world: Vector3 = _cell_to_world(cells[0])
	var last_world: Vector3 = _cell_to_world(cells[n - 1])
	var center: Vector3 = (first_world + last_world) * 0.5
	center.y += stack_y
	var step: float = first_world.distance_to(_cell_to_world(cells[1]))
	var span: float = step * float(n - 1) + CELL_SIZE
	var dx: float = last_world.x - first_world.x
	var dz: float = last_world.z - first_world.z
	var rot_y: float = atan2(-dz, dx)
	match effect_type:
		CardData.EffectType.COVER:
			var wall := _make_static_box(Vector3(span, 8.0, 0.4), Color(0.5, 0.3, 0.1))
			wall.position = center + Vector3(0, 4.0, 0)
			wall.rotation.y = rot_y
			modifiers_root.add_child(wall)
		CardData.EffectType.PLATFORM:
			var p := _make_static_box(Vector3(span, 0.4, CELL_SIZE), Color(0.6, 0.6, 0.65))
			p.position = center + Vector3(0, 3.0, 0)
			p.rotation.y = rot_y
			modifiers_root.add_child(p)


func _spawn_one(effect_type: int, pos: Vector3, is_upgraded: bool = false) -> void:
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
			c.position = pos + Vector3(0, 4.0, 0)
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
		CardData.EffectType.TESLA_COIL:
			var tc = TESLA_COIL_SCRIPT.new()
			tc.chains = is_upgraded
			tc.position = pos
			modifiers_root.add_child(tc)
		CardData.EffectType.HEAL_TURRET:
			var ht = HEAL_TURRET_SCRIPT.new()
			if is_upgraded:
				ht.fire_interval = 4.0
				ht.heal_amount = 35
			ht.position = pos
			modifiers_root.add_child(ht)
		CardData.EffectType.BLACK_HOLE:
			var bh = BLACK_HOLE_SCRIPT.new()
			if is_upgraded:
				bh.radius = 9.0
				bh.pull_strength = 26.0
			bh.position = pos + Vector3(0, 1.0, 0)
			modifiers_root.add_child(bh)
		CardData.EffectType.GRENADE_LAUNCHER:
			GameState.grenade_launcher_active = true
			if is_upgraded:
				GameState.grenade_launcher_damage = 90
				GameState.grenade_launcher_blast_radius = 7.5
			else:
				GameState.grenade_launcher_damage = 60
				GameState.grenade_launcher_blast_radius = 5.0
		CardData.EffectType.TESLA_RIFLE:
			GameState.tesla_rifle_active = true
			if is_upgraded:
				GameState.tesla_rifle_damage = 14
				GameState.tesla_rifle_ammo_per_n_ticks = 7
			else:
				GameState.tesla_rifle_damage = 8
				GameState.tesla_rifle_ammo_per_n_ticks = 5
		CardData.EffectType.FLAME_TURRET:
			var ft = FLAME_TURRET_SCRIPT.new()
			if is_upgraded:
				ft.range_m = 7.0
				ft.tick_damage = 18
			ft.position = pos
			modifiers_root.add_child(ft)
		CardData.EffectType.FLAMETHROWER:
			GameState.flamethrower_active = true
			if is_upgraded:
				GameState.flamethrower_damage = 8
				GameState.flamethrower_range = 11.0
				GameState.flamethrower_ammo_per_n_ticks = 12
			else:
				GameState.flamethrower_damage = 5
				GameState.flamethrower_range = 8.0
				GameState.flamethrower_ammo_per_n_ticks = 8
		CardData.EffectType.BANNER:
			var banner = BANNER_SCRIPT.new()
			if is_upgraded:
				banner.radius = 12.0
				banner.speed_mult = 1.30
				banner.damage_mult = 1.40
				banner.fire_rate_mult = 1.45
			banner.position = pos
			modifiers_root.add_child(banner)
		CardData.EffectType.SCARAB:
			# Spawn a friendly bat at the placed cell. Its set_friendly buffs
			# stats; it joins the friendly_enemy group automatically in _ready.
			var scarab_count: int = 2 if is_upgraded else 1
			for i in scarab_count:
				var scarab_bat = BAT_SCRIPT.new()
				scarab_bat.set_friendly(true)
				var jitter := Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
				scarab_bat.position = pos + Vector3(0, 4.0, 0) + jitter
				spawn_root.add_child(scarab_bat)


func _make_platform() -> StaticBody3D:
	return _make_static_box(Vector3(3, 0.4, 3), Color(0.6, 0.6, 0.65))


func _make_cover() -> StaticBody3D:
	return _make_static_box(Vector3(2.5, 8, 0.4), Color(0.5, 0.3, 0.1))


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
	if _boss != null and is_instance_valid(_boss):
		# Boss fight: show phase + part counts (thrusters in P1, weakspots in P2).
		var phase_label: String = "Phase 1" if _boss._phase == BossDrone.Phase.PHASE_1 else "Phase 2"
		enemy_hp_label.text = "BOSS %s  Thrusters %d/8  Weakspots %d/6" % [phase_label, _boss._thrusters_alive, _boss._weakspots_alive]
		return
	var turrets_total: int = _turrets.size()
	var bats_total: int = _bats.size()
	var crawlers_total: int = _crawlers.size()
	var turrets_killed: int = 0
	for t in _turrets:
		if not is_instance_valid(t) or t.hp <= 0:
			turrets_killed += 1
	var bats_killed: int = 0
	for b in _bats:
		if not is_instance_valid(b) or b.hp <= 0:
			bats_killed += 1
	var crawlers_killed: int = 0
	for c in _crawlers:
		if not is_instance_valid(c) or c.hp <= 0:
			crawlers_killed += 1
	enemy_hp_label.text = "Turrets %d/%d  Bats %d/%d  Crawlers %d/%d" % [turrets_killed, turrets_total, bats_killed, bats_total, crawlers_killed, crawlers_total]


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
	GameState.grenade_launcher_active = false
	GameState.tesla_rifle_active = false
	GameState.flamethrower_active = false
	GameState.save_player_stats(_player)
	_show_battle_result("RUN FAILED", Color(1, 0.4, 0.4))
	await get_tree().create_timer(2.0).timeout
	GameState.start_game_over_phase(false)


func _on_hostile_died(kind: String, who: Node) -> void:
	# Gold reward — bosses use their own constant; enemies in elite fights add
	# the elite bonus.
	var elite: bool = false
	if who != null:
		elite = _elite_set.has(who.get_instance_id())
	var gold_kind: String = kind
	if GameState.is_boss_fight:
		gold_kind = "boss"
	GameState.add_gold(GameState.gold_for_enemy(gold_kind, elite))
	_maybe_drop_ammo_pickup(who, kind)
	_update_enemy_count_label()
	if _ended:
		return
	if _has_alive_hostile():
		return
	await _advance_wave()


func _maybe_drop_ammo_pickup(source: Node, kind: String) -> void:
	if source == null or not is_instance_valid(source):
		return
	var chance: float = 0.0
	if GameState.is_boss_fight:
		chance = AMMO_DROP_CHANCE_BOSS
	else:
		match kind:
			"turret": chance = AMMO_DROP_CHANCE_TURRET
			"crawler": chance = AMMO_DROP_CHANCE_CRAWLER
			"bat": chance = AMMO_DROP_CHANCE_BAT
	if randf() >= chance:
		return
	var pickup = AMMO_PICKUP_SCRIPT.new()
	pickup.kind = AmmoPickup.Kind.SHOTGUN if randf() < AMMO_PICKUP_SHOTGUN_CHANCE else AmmoPickup.Kind.RIFLE
	# Spawn above the dead enemy; the pickup's own floor-sense will keep it
	# from sinking once gravity / motion bring it back down.
	var pos: Vector3 = source.global_position + Vector3(0, 1.0, 0) if "global_position" in source else Vector3.ZERO
	spawn_root.add_child(pickup)
	pickup.global_position = pos


# Backwards-compat shim — anything that still emits `died()` without binding
# falls through here. Elite/boss gold won't apply (kind unknown), so this is
# only a fallback path; the real connections use _on_hostile_died.
func _on_enemy_died() -> void:
	_update_enemy_count_label()
	if _ended:
		return
	if _has_alive_hostile():
		return
	await _advance_wave()


func _apply_elite(enemy: Node) -> void:
	# Stub: red tint + ~50% HP, ~25% speed bumps. Replace with real abilities
	# later. Property accesses are guarded so each enemy only uses what it has.
	if "max_hp" in enemy:
		var bump_mult: float = 2.0 if GameState.is_boss_fight else 1.5
		enemy.max_hp = int(enemy.max_hp * bump_mult)
		if "hp" in enemy:
			enemy.hp = enemy.max_hp
	if "speed" in enemy:
		enemy.speed = enemy.speed * 1.25
	if enemy.has_method("set_elite"):
		enemy.set_elite(true)


# Per-act scaling applied to every spawned enemy — runs BEFORE _apply_elite
# (when applicable) so elite multipliers stack on top of act multipliers.
func _apply_act_scaling(enemy: Node) -> void:
	var hp_mult: float = GameState.act_hp_mult()
	var spd_mult: float = GameState.act_speed_mult()
	if "max_hp" in enemy and hp_mult != 1.0:
		enemy.max_hp = int(round(enemy.max_hp * hp_mult))
		if "hp" in enemy:
			enemy.hp = enemy.max_hp
	if "speed" in enemy and spd_mult != 1.0:
		enemy.speed = enemy.speed * spd_mult
	# Tint: blend albedo of body/eye materials toward the act color. Each
	# enemy already has a tint method we can call; otherwise modulate the node.
	if enemy.has_method("apply_act_tint"):
		enemy.apply_act_tint(GameState.act_enemy_tint())


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
