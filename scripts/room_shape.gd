class_name RoomShape
extends Resource

const MAX_GRID_W: int = 50
const MAX_GRID_H: int = 50
const MIN_CELL_HEIGHT: int = -1
const MAX_CELL_HEIGHT: int = 4

enum CellKind { FLAT, SLOPE, STAIR }
enum SlopeDir { N, E, S, W }  # N = -Z (top of layout), E = +X, S = +Z (bottom of layout), W = -X

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var layout: String = ""
@export var player_spawn_cell: Vector2i = Vector2i(7, 2)
@export var enemy_spawn_cell: Vector2i = Vector2i(7, 12)
@export var enemy_spawn_candidates: Array[Vector2i] = []

var _valid_cache: Array[Vector2i] = []
var _valid_set: Dictionary = {}
var _height_map: Dictionary = {}
var _base_height_map: Dictionary = {}
var _kind_map: Dictionary = {}
var _slope_dir_map: Dictionary = {}
var _max_height_cache: int = 0
var _min_height_cache: int = 0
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
		if is_valid(c) and cell_kind(c) == CellKind.FLAT:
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
	# Returns the TOP height of the cell — same as height for flat cells, the
	# upper edge for slope/stair cells. Used by spawn placement and modulate.
	if not _built:
		_build_cache()
	return int(_height_map.get(cell, 0))


func cell_base_height(cell: Vector2i) -> int:
	if not _built:
		_build_cache()
	return int(_base_height_map.get(cell, _height_map.get(cell, 0)))


func cell_top_height(cell: Vector2i) -> int:
	return cell_height(cell)


func cell_kind(cell: Vector2i) -> int:
	if not _built:
		_build_cache()
	return int(_kind_map.get(cell, CellKind.FLAT))


func cell_slope_dir(cell: Vector2i) -> int:
	if not _built:
		_build_cache()
	return int(_slope_dir_map.get(cell, SlopeDir.E))


func max_height() -> int:
	if not _built:
		_build_cache()
	return _max_height_cache


func min_height() -> int:
	if not _built:
		_build_cache()
	return _min_height_cache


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
	_base_height_map.clear()
	_kind_map.clear()
	_slope_dir_map.clear()
	_max_height_cache = 0
	_min_height_cache = 0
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
	# Pass 1: collect flat heights and stash slope/stair chars for pass 2.
	var pending_ramps: Array = []  # Array of {cell, kind, dir}
	for y in rows:
		var line: String = lines[y]
		var w: int = mini(line.length(), MAX_GRID_W)
		if w > _width:
			_width = w
		for x in w:
			var ch := line.substr(x, 1)
			var c := Vector2i(x, y)
			var flat_h: int = 9999
			var ramp_dir: int = -1
			var ramp_kind: int = -1
			match ch:
				"#", "0":
					flat_h = 0
				"1":
					flat_h = 1
				"2":
					flat_h = 2
				"3":
					flat_h = 3
				"4":
					flat_h = 4
				"-":
					flat_h = -1
				"^":
					ramp_kind = CellKind.SLOPE
					ramp_dir = SlopeDir.N
				">":
					ramp_kind = CellKind.SLOPE
					ramp_dir = SlopeDir.E
				"v":
					ramp_kind = CellKind.SLOPE
					ramp_dir = SlopeDir.S
				"<":
					ramp_kind = CellKind.SLOPE
					ramp_dir = SlopeDir.W
				"N":
					ramp_kind = CellKind.STAIR
					ramp_dir = SlopeDir.N
				"E":
					ramp_kind = CellKind.STAIR
					ramp_dir = SlopeDir.E
				"S":
					ramp_kind = CellKind.STAIR
					ramp_dir = SlopeDir.S
				"W":
					ramp_kind = CellKind.STAIR
					ramp_dir = SlopeDir.W
				_:
					continue  # void or unknown
			_valid_cache.append(c)
			_valid_set[c] = true
			if flat_h != 9999:
				_kind_map[c] = CellKind.FLAT
				_height_map[c] = flat_h
				_base_height_map[c] = flat_h
				if flat_h > _max_height_cache:
					_max_height_cache = flat_h
				if flat_h < _min_height_cache:
					_min_height_cache = flat_h
			else:
				_kind_map[c] = ramp_kind
				_slope_dir_map[c] = ramp_dir
				pending_ramps.append({"cell": c, "dir": ramp_dir})
	# Pass 2: resolve ramp base/top from neighbor heights.
	for entry in pending_ramps:
		var cell: Vector2i = entry["cell"]
		var dir: int = entry["dir"]
		var low_neighbor: Vector2i
		var high_neighbor: Vector2i
		match dir:
			SlopeDir.N:
				high_neighbor = cell + Vector2i(0, -1)
				low_neighbor = cell + Vector2i(0, 1)
			SlopeDir.E:
				high_neighbor = cell + Vector2i(1, 0)
				low_neighbor = cell + Vector2i(-1, 0)
			SlopeDir.S:
				high_neighbor = cell + Vector2i(0, 1)
				low_neighbor = cell + Vector2i(0, -1)
			SlopeDir.W:
				high_neighbor = cell + Vector2i(-1, 0)
				low_neighbor = cell + Vector2i(1, 0)
		var have_low: bool = _height_map.has(low_neighbor) and int(_kind_map.get(low_neighbor, -1)) == CellKind.FLAT
		var have_high: bool = _height_map.has(high_neighbor) and int(_kind_map.get(high_neighbor, -1)) == CellKind.FLAT
		var base: int = 0
		var top: int = 1
		if have_low and have_high:
			base = int(_height_map[low_neighbor])
			top = int(_height_map[high_neighbor])
		elif have_low:
			base = int(_height_map[low_neighbor])
			top = base + 1
		elif have_high:
			top = int(_height_map[high_neighbor])
			base = top - 1
		else:
			push_warning("RoomShape '%s': ramp at %s has no flat neighbor on either end; defaulting to 0→1." % [str(id), str(cell)])
		if top - base != 1:
			push_warning("RoomShape '%s': ramp at %s rises by %d (expected 1); clamping." % [str(id), str(cell), top - base])
			top = base + 1
		_base_height_map[cell] = base
		_height_map[cell] = top
		if top > _max_height_cache:
			_max_height_cache = top
		if base < _min_height_cache:
			_min_height_cache = base
	if _width == 0:
		_width = 1
	if _height == 0:
		_height = 1
