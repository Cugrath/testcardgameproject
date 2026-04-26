class_name RoomShape
extends Resource

const GRID_W: int = 15
const GRID_H: int = 15

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var layout: String = ""
@export var player_spawn_cell: Vector2i = Vector2i(7, 2)
@export var enemy_spawn_cell: Vector2i = Vector2i(7, 12)
@export var enemy_spawn_candidates: Array[Vector2i] = []

var _valid_cache: Array[Vector2i] = []
var _valid_set: Dictionary = {}


func valid_cells() -> Array[Vector2i]:
	if _valid_cache.is_empty():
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
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
		return false
	if _valid_cache.is_empty():
		_build_cache()
	return _valid_set.has(cell)


func _build_cache() -> void:
	_valid_cache.clear()
	_valid_set.clear()
	var lines := layout.split("\n")
	var h: int = mini(lines.size(), GRID_H)
	for y in h:
		var line: String = lines[y]
		var w: int = mini(line.length(), GRID_W)
		for x in w:
			var ch := line.substr(x, 1)
			if ch == "#":
				var c := Vector2i(x, y)
				_valid_cache.append(c)
				_valid_set[c] = true
