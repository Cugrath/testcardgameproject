class_name RunMap
extends Resource

enum NodeType { FIGHT, ELITE, REST, SHOP, UPGRADE, PASSIVE, BOSS }

# Act-1 defaults; later acts widen the map (more columns, more floors).
const ACT_BASE_COLUMNS: int = 5
const ACT_BASE_MIN_FLOORS: int = 7
const ACT_BASE_MAX_FLOORS: int = 9
const ACT_FLOOR_BUMP_PER_ACT: int = 2  # act 2 = 9-11, act 3 = 11-13
const ACT_COLUMN_BUMP_AT_ACT_2: int = 1
const ENTRY_NODES: int = 3

var floors: int = 8
var columns: int = ACT_BASE_COLUMNS
var nodes: Dictionary = {}  # Vector2i -> NodeType (int)
var edges: Dictionary = {}  # Vector2i -> Array[Vector2i] (next-floor neighbors)


static func generate(act: int = 1) -> RunMap:
	var m := RunMap.new()
	var min_floors: int = ACT_BASE_MIN_FLOORS + (act - 1) * ACT_FLOOR_BUMP_PER_ACT
	var max_floors: int = ACT_BASE_MAX_FLOORS + (act - 1) * ACT_FLOOR_BUMP_PER_ACT
	m.floors = randi_range(min_floors, max_floors)
	m.columns = ACT_BASE_COLUMNS + (ACT_COLUMN_BUMP_AT_ACT_2 if act >= 2 else 0)
	m._generate_layout()
	return m


# Generation: walk N entry-node paths upward floor by floor, allowing column
# shifts of -1/0/+1. Path nodes union together; many can share. After paths
# are computed, assign a NodeType to each node based on floor rules + weights.
func _generate_layout() -> void:
	nodes.clear()
	edges.clear()

	# Floor 0: choose ENTRY_NODES distinct columns.
	var entry_cols: Array[int] = _pick_distinct_columns(ENTRY_NODES)

	# Build paths. Each starting column generates one walk to top.
	# Use a few extra paths so the graph branches more in the middle floors.
	var path_count: int = ENTRY_NODES + 2
	var path_starts: Array[int] = []
	for c in entry_cols:
		path_starts.append(c)
	for i in range(path_count - ENTRY_NODES):
		path_starts.append(entry_cols[i % ENTRY_NODES])

	for start_col in path_starts:
		_walk_path(start_col)

	# Boss floor (top) — always single boss centered.
	@warning_ignore("integer_division")
	var boss_pos := Vector2i(columns / 2, floors - 1)
	nodes[boss_pos] = NodeType.BOSS

	# Connect every floor (floors-2) node to the boss.
	for pos in nodes.keys():
		if pos.y == floors - 2:
			_add_edge(pos, boss_pos)

	# Now assign node types by floor.
	_assign_types(entry_cols)


func _walk_path(start_col: int) -> void:
	var col: int = start_col
	var pos := Vector2i(col, 0)
	if not nodes.has(pos):
		nodes[pos] = NodeType.FIGHT  # placeholder; replaced in _assign_types
	for floor_idx in range(1, floors - 1):
		var choices: Array[int] = []
		if col - 1 >= 0:
			choices.append(col - 1)
		choices.append(col)
		if col + 1 < columns:
			choices.append(col + 1)
		var next_col: int = choices[randi() % choices.size()]
		var next_pos := Vector2i(next_col, floor_idx)
		if not nodes.has(next_pos):
			nodes[next_pos] = NodeType.FIGHT
		_add_edge(pos, next_pos)
		col = next_col
		pos = next_pos


func _add_edge(from: Vector2i, to: Vector2i) -> void:
	if not edges.has(from):
		edges[from] = []
	if not (edges[from] as Array).has(to):
		(edges[from] as Array).append(to)


func _pick_distinct_columns(n: int) -> Array[int]:
	var avail: Array[int] = []
	for c in columns:
		avail.append(c)
	avail.shuffle()
	var result: Array[int] = []
	for i in n:
		if i >= avail.size():
			break
		result.append(avail[i])
	result.sort()
	return result


# Node-type rules:
#   floor 0           : weighted from entry pool (all non-fight, non-elite, non-boss)
#   floor 1           : ALL FIGHT (user-defined invariant: 1st node after pick is a fight)
#   floor floors-2    : ALL REST (StS pre-boss recovery)
#   floor floors-1    : BOSS (set elsewhere)
#   middle floors     : weighted random with per-floor constraints
# SHOP is no longer in the map pool — shop access is offered as a button on the
# reward screen after every fight instead. The NodeType.SHOP enum entry stays
# for save/numbering stability, but no map ever generates it.
const ENTRY_TYPES: Array[int] = [
	int(NodeType.REST),
	int(NodeType.UPGRADE),
	int(NodeType.PASSIVE),
]
const MIDDLE_WEIGHTS: Dictionary = {
	int(NodeType.FIGHT): 51,  # absorbs the 6 weight that used to go to SHOP
	int(NodeType.ELITE): 10,
	int(NodeType.REST): 8,
	int(NodeType.UPGRADE): 16,
	int(NodeType.PASSIVE): 15,
}


func _assign_types(entry_cols: Array[int]) -> void:
	# Floor 0: assign one of ENTRY_TYPES per entry node, forcing variety so the
	# 3 starter choices don't trivially collapse to the same type.
	var entry_pool: Array[int] = ENTRY_TYPES.duplicate()
	entry_pool.shuffle()
	var i: int = 0
	for col in entry_cols:
		var pos := Vector2i(col, 0)
		var t: int = entry_pool[i % entry_pool.size()]
		nodes[pos] = t
		i += 1

	# Floor 1: all fights.
	for pos in nodes.keys():
		if pos.y == 1:
			nodes[pos] = NodeType.FIGHT

	# Floor floors-2: all rest.
	if floors >= 3:
		for pos in nodes.keys():
			if pos.y == floors - 2:
				nodes[pos] = NodeType.REST

	# Middle floors (2 .. floors-3): weighted random with constraints.
	if floors > 4:
		for pos in nodes.keys():
			if pos.y < 2 or pos.y > floors - 3:
				continue
			var t: int = _weighted_pick_middle()
			# No back-to-back rest stops via predecessor check.
			if t == int(NodeType.REST):
				if _has_predecessor_of_type(pos, t):
					t = int(NodeType.FIGHT)
			# No elites on floor 2 (give the player a ramp before the first elite).
			if t == int(NodeType.ELITE) and pos.y < 4:
				t = int(NodeType.FIGHT)
			nodes[pos] = t


func _has_predecessor_of_type(pos: Vector2i, t: int) -> bool:
	for from in edges.keys():
		if (edges[from] as Array).has(pos) and nodes.has(from):
			if int(nodes[from]) == t:
				return true
	return false


func _weighted_pick_middle() -> int:
	var total: int = 0
	for k in MIDDLE_WEIGHTS.keys():
		total += int(MIDDLE_WEIGHTS[k])
	var roll: int = randi() % maxi(total, 1)
	var cum: int = 0
	for k in MIDDLE_WEIGHTS.keys():
		cum += int(MIDDLE_WEIGHTS[k])
		if roll < cum:
			return int(k)
	return int(NodeType.FIGHT)


func neighbors(from: Vector2i) -> Array:
	if not edges.has(from):
		return []
	return edges[from]


func nodes_on_floor(f: int) -> Array:
	var out: Array = []
	for pos in nodes.keys():
		if pos.y == f:
			out.append(pos)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	return out


func is_terminal(pos: Vector2i) -> bool:
	return pos.y == floors - 1


func type_at(pos: Vector2i) -> int:
	if not nodes.has(pos):
		return -1
	return int(nodes[pos])
