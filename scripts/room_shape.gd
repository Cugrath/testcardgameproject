class_name RoomShape
extends Resource

const MAX_GRID_W: int = 50
const MAX_GRID_H: int = 50
const MAX_CELL_HEIGHT: int = 2

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var layout: String = ""
@export var player_spawn_cell: Vector2i = Vector2i(7, 2)
@export var enemy_spawn_cell: Vector2i = Vector2i(7, 12)
@export var enemy_spawn_candidates: Array[Vector2i] = []

var _valid_cache: Array[Vector2i] = []
var _valid_set: Dictionary = {}
var _height_map: Dictionary = {}
var _max_height_cache: int = 0
var _width: int = 0
var _height: int = 0
var _built: bool = false


func valid_cells() -> Array[Vector2i]:
	if not _built:
		_build_cache()
	return _valid_cache


func candidate_enemy_spawns() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in enemy_spawn_candidates:
		if is_valid(c):
			out.append(c)
	if out.is_empty() and is_valid(enemy_spawn_cell):
		out.append(enemy_spawn_cell)
	return out


func is_valid(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= MAX_GRID_W or cell.y >= MAX_GRID_H:
		return false
	if not _built:
		_build_cache()
	return _valid_set.has(cell)


func cell_height(cell: Vector2i) -> int:
	if not _built:
		_build_cache()
	return int(_height_map.get(cell, 0))


func max_height() -> int:
	if not _built:
		_build_cache()
	return _max_height_cache


func width() -> int:
	if not _built:
		_build_cache()
	return _width


func height() -> int:
	if not _built:
		_build_cache()
	return _height


func _build_cache() -> void:
	_built = true
	_valid_cache.clear()
	_valid_set.clear()
	_height_map.clear()
	_max_height_cache = 0
	_width = 0
	_height = 0
	var lines := layout.split("\n")
	while not lines.is_empty():
		var last_idx: int = lines.size() - 1
		if lines[last_idx].strip_edges().is_empty():
			lines.remove_at(last_idx)
		else:
			break
	var rows: int = mini(lines.size(), MAX_GRID_H)
	_height = rows
	for y in rows:
		var line: String = lines[y]
		var w: int = mini(line.length(), MAX_GRID_W)
		if w > _width:
			_width = w
		for x in w:
			var ch := line.substr(x, 1)
			var cell_h: int = -1
			if ch == "#" or ch == "0":
				cell_h = 0
			elif ch == "1":
				cell_h = 1
			elif ch == "2":
				cell_h = 2
			if cell_h >= 0:
				var c := Vector2i(x, y)
				_valid_cache.append(c)
				_valid_set[c] = true
				_height_map[c] = cell_h
				if cell_h > _max_height_cache:
					_max_height_cache = cell_h
	if _width == 0:
		_width = 1
	if _height == 0:
		_height = 1
