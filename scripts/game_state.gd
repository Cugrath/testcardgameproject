extends Node

signal hand_changed
signal energy_changed
signal queue_changed
signal phase_changed(phase: int)
signal room_changed(room: RoomShape)
signal player_stats_changed

enum Phase { CARD, FIGHT, REWARD }

const HAND_SIZE: int = 5
const STARTING_DECK_PATHS: Array[String] = [
	"res://resources/cards/jump_pad.tres",
	"res://resources/cards/cover.tres",
	"res://resources/cards/platform.tres",
	"res://resources/cards/ammo_crate.tres",
	"res://resources/cards/ammo_crate.tres",
	"res://resources/cards/health_pack.tres",
	"res://resources/cards/health_pack.tres",
]
const REWARD_CARD_PATHS: Array[String] = [
	"res://resources/cards/jump_pad.tres",
	"res://resources/cards/platform.tres",
	"res://resources/cards/health_pack.tres",
	"res://resources/cards/cover.tres",
	"res://resources/cards/ammo_crate.tres",
	"res://resources/cards/explosive_barrel.tres",
	"res://resources/cards/time_slow_bubble.tres",
	"res://resources/cards/grappling_hook.tres",
	"res://resources/cards/decoy_player.tres",
	"res://resources/cards/enemy_converter.tres",
]
const REWARD_OPTION_COUNT: int = 3
const RARITY_WEIGHTS: Array[float] = [10.0, 5.0, 2.0, 1.0]

const ROOM_PATHS: Array[String] = [
	"res://resources/rooms/square.tres",
	"res://resources/rooms/wide_hall.tres",
	"res://resources/rooms/l_shape.tres",
	"res://resources/rooms/plus_shape.tres",
	"res://resources/rooms/notched.tres",
	"res://resources/rooms/arena_20.tres",
	"res://resources/rooms/corridors.tres",
	"res://resources/rooms/stadium.tres",
	"res://resources/rooms/h_room.tres",
	"res://resources/rooms/i_room.tres",
	"res://resources/rooms/rounded.tres",
	"res://resources/rooms/pit_arena.tres",
	"res://resources/rooms/coliseum.tres",
]

var current_phase: int = Phase.CARD
var max_energy: int = 3
var energy: int = 3

var draw_pile: Array[CardData] = []
var hand: Array[CardData] = []
var discard_pile: Array[CardData] = []
var queued_modifiers: Array[Dictionary] = []
var current_room: RoomShape
var current_enemy_spawns: Array[Vector2i] = []
var current_bat_spawns: Array[Vector2i] = []
var current_waves: Array = []
var current_reward_options: Array[CardData] = []

var player_hp: int = 100
var player_max_hp: int = 100
var player_rifle_ammo: int = 30
var player_max_rifle_ammo: int = 60
var player_shotgun_ammo: int = 8
var player_max_shotgun_ammo: int = 16

const MIN_TURRETS: int = 1
const MAX_TURRETS: int = 3
const MIN_BAT_CLUSTERS: int = 1
const MAX_BAT_CLUSTERS: int = 2
const MIN_BATS_PER_CLUSTER: int = 1
const MAX_BATS_PER_CLUSTER: int = 3
const MIN_WAVES: int = 1
const MAX_WAVES: int = 3

var _occupied_cells: Array[Vector2i] = []
var _room_pool: Array[RoomShape] = []


func _ready() -> void:
	_load_starting_deck()
	_load_room_pool()
	start_card_phase()


func _load_starting_deck() -> void:
	draw_pile.clear()
	for p in STARTING_DECK_PATHS:
		var res := load(p)
		if res is CardData:
			draw_pile.append(res)
		else:
			push_warning("Missing or invalid card resource: %s" % p)
	draw_pile.shuffle()


func _load_room_pool() -> void:
	_room_pool.clear()
	for p in ROOM_PATHS:
		var res := load(p)
		if res is RoomShape:
			_room_pool.append(res)
		else:
			push_warning("Missing or invalid room resource: %s" % p)


func _pick_random_room() -> RoomShape:
	if _room_pool.is_empty():
		return null
	return _room_pool[randi() % _room_pool.size()]


func _roll_spawns(room: RoomShape) -> void:
	current_enemy_spawns.clear()
	current_bat_spawns.clear()
	current_waves.clear()
	if room == null:
		return
	var wave_count: int = randi_range(MIN_WAVES, MAX_WAVES)
	var used: Dictionary = {}
	for i in wave_count:
		var wave: Dictionary = _roll_wave(room, used)
		for c in wave.get("turret_cells", []):
			used[c] = true
		for c in wave.get("bat_cells", []):
			used[c] = true
		current_waves.append(wave)
	if not current_waves.is_empty():
		var first: Dictionary = current_waves[0]
		current_enemy_spawns = (first.get("turret_cells", []) as Array[Vector2i]).duplicate()
		current_bat_spawns = (first.get("bat_cells", []) as Array[Vector2i]).duplicate()


func _roll_wave(room: RoomShape, used: Dictionary) -> Dictionary:
	var turret_cells: Array[Vector2i] = []
	var bat_cells: Array[Vector2i] = []
	var pool: Array[Vector2i] = []
	for c in room.candidate_enemy_spawns():
		if c == room.player_spawn_cell:
			continue
		if used.has(c):
			continue
		pool.append(c)
	if pool.is_empty():
		return {"turret_cells": turret_cells, "bat_cells": bat_cells}
	# 0 = turrets only, 1 = bats only, 2 = both
	var roll: int = randi() % 3
	var has_turrets: bool = roll != 1
	var has_bats: bool = roll != 0
	if has_turrets:
		var tp := pool.duplicate()
		tp.shuffle()
		var count: int = mini(randi_range(MIN_TURRETS, MAX_TURRETS), tp.size())
		for i in count:
			turret_cells.append(tp[i])
	if has_bats:
		var bp: Array[Vector2i] = []
		for c in pool:
			if not turret_cells.has(c):
				bp.append(c)
		if bp.is_empty():
			bp = pool.duplicate()
		bp.shuffle()
		var cluster_count: int = mini(randi_range(MIN_BAT_CLUSTERS, MAX_BAT_CLUSTERS), bp.size())
		for i in cluster_count:
			var cluster_cell: Vector2i = bp[i]
			var bats_in_cluster: int = randi_range(MIN_BATS_PER_CLUSTER, MAX_BATS_PER_CLUSTER)
			for j in bats_in_cluster:
				bat_cells.append(cluster_cell)
	return {"turret_cells": turret_cells, "bat_cells": bat_cells}


func start_card_phase() -> void:
	current_phase = Phase.CARD
	energy = max_energy
	queued_modifiers.clear()
	_occupied_cells.clear()
	current_room = _pick_random_room()
	_roll_spawns(current_room)
	_discard_hand()
	draw_cards(HAND_SIZE)
	room_changed.emit(current_room)
	energy_changed.emit()
	queue_changed.emit()
	phase_changed.emit(current_phase)


func start_fight_phase() -> void:
	current_phase = Phase.FIGHT
	_discard_hand()
	phase_changed.emit(current_phase)


func end_fight_phase() -> void:
	start_reward_phase()


func start_reward_phase() -> void:
	current_phase = Phase.REWARD
	current_reward_options = roll_reward_options(REWARD_OPTION_COUNT)
	phase_changed.emit(current_phase)


func complete_reward_phase() -> void:
	current_reward_options.clear()
	start_card_phase()


func roll_reward_options(count: int) -> Array[CardData]:
	var pool: Array[CardData] = []
	for p in REWARD_CARD_PATHS:
		var res := load(p)
		if res is CardData:
			pool.append(res)
	var result: Array[CardData] = []
	var available: Array[CardData] = pool.duplicate()
	for i in count:
		if available.is_empty():
			break
		var picked: CardData = _weighted_pick_card(available)
		if picked == null:
			break
		result.append(picked)
		available.erase(picked)
	return result


func _weighted_pick_card(cards: Array[CardData]) -> CardData:
	var total: float = 0.0
	for c in cards:
		total += _rarity_weight(c.rarity)
	if total <= 0.0:
		return null
	var roll: float = randf() * total
	var cum: float = 0.0
	for c in cards:
		cum += _rarity_weight(c.rarity)
		if roll <= cum:
			return c
	return cards[cards.size() - 1]


func _rarity_weight(rarity: int) -> float:
	if rarity < 0 or rarity >= RARITY_WEIGHTS.size():
		return RARITY_WEIGHTS[0]
	return RARITY_WEIGHTS[rarity]


func add_card(card: CardData) -> void:
	if card == null:
		return
	draw_pile.append(card)
	draw_pile.shuffle()


func add_card_to_hand(card: CardData) -> void:
	if card == null:
		return
	hand.append(card)
	hand_changed.emit()


func remove_card(card: CardData) -> bool:
	if card == null:
		return false
	var idx: int = draw_pile.find(card)
	if idx >= 0:
		draw_pile.remove_at(idx)
		return true
	idx = discard_pile.find(card)
	if idx >= 0:
		discard_pile.remove_at(idx)
		return true
	idx = hand.find(card)
	if idx >= 0:
		hand.remove_at(idx)
		return true
	return false


func draw_cards(n: int) -> void:
	for i in n:
		if draw_pile.is_empty():
			_reshuffle_discard()
		if draw_pile.is_empty():
			break
		hand.append(draw_pile.pop_back())
	hand_changed.emit()


func _reshuffle_discard() -> void:
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	draw_pile.shuffle()


func _discard_hand() -> void:
	discard_pile.append_array(hand)
	hand.clear()
	hand_changed.emit()


func play_card(idx: int) -> bool:
	var anchor := _pick_random_empty_cell()
	if anchor.x < 0:
		return false
	return play_card_at(idx, anchor)


func play_card_at(idx: int, anchor: Vector2i, direction: int = 0) -> bool:
	if idx < 0 or idx >= hand.size():
		return false
	var card: CardData = hand[idx]
	if card.cost > energy:
		return false

	var cells: Array[Vector2i] = []
	if card.shape_mode == CardData.ShapeMode.LINE and card.cell_count > 1:
		var dir_vec: Vector2i = direction_vector(direction)
		for i in card.cell_count:
			cells.append(anchor + dir_vec * i)
		for c in cells:
			if not _is_cell_playable(c):
				return false
		energy -= card.cost
		for c in cells:
			_occupied_cells.append(c)
	else:
		if not _is_cell_playable(anchor):
			return false
		energy -= card.cost
		cells.append(anchor)
		_occupied_cells.append(anchor)
		for i in range(1, card.effect_amount):
			var cell := _pick_random_empty_cell()
			if cell.x < 0:
				break
			_occupied_cells.append(cell)
			cells.append(cell)

	queued_modifiers.append({
		"type": card.effect_type,
		"label": card.effect_label(),
		"cells": cells,
		"direction": direction,
		"shape_mode": int(card.shape_mode),
	})
	hand.remove_at(idx)
	discard_pile.append(card)
	energy_changed.emit()
	queue_changed.emit()
	hand_changed.emit()
	return true


func direction_vector(d: int) -> Vector2i:
	match d:
		0: return Vector2i(1, 0)
		1: return Vector2i(1, 1)
		2: return Vector2i(0, 1)
		3: return Vector2i(-1, 1)
		4: return Vector2i(-1, 0)
		5: return Vector2i(-1, -1)
		6: return Vector2i(0, -1)
		7: return Vector2i(1, -1)
	return Vector2i(1, 0)


func _is_cell_playable(cell: Vector2i) -> bool:
	if current_room == null or not current_room.is_valid(cell):
		return false
	return not _occupied_cells.has(cell)


func save_player_stats(player: Node) -> void:
	if player == null:
		return
	var hp_val: int = player.hp
	if hp_val <= 0:
		hp_val = player.max_hp
	player_hp = hp_val
	player_max_hp = player.max_hp
	player_rifle_ammo = player.rifle_ammo
	player_max_rifle_ammo = player.max_rifle_ammo
	player_shotgun_ammo = player.shotgun_ammo
	player_max_shotgun_ammo = player.max_shotgun_ammo
	player_stats_changed.emit()


func apply_to_player(player: Node) -> void:
	if player == null:
		return
	player.max_hp = player_max_hp
	player.hp = player_hp
	player.max_rifle_ammo = player_max_rifle_ammo
	player.rifle_ammo = player_rifle_ammo
	player.max_shotgun_ammo = player_max_shotgun_ammo
	player.shotgun_ammo = player_shotgun_ammo
	if player.has_signal("hp_changed"):
		player.hp_changed.emit(player.hp, player.max_hp)
	if player.has_signal("ammo_changed"):
		player.ammo_changed.emit()


func full_deck() -> Array[CardData]:
	var arr: Array[CardData] = []
	arr.append_array(draw_pile)
	arr.append_array(hand)
	arr.append_array(discard_pile)
	return arr


func _pick_random_empty_cell() -> Vector2i:
	var pool: Array[Vector2i] = []
	if current_room != null:
		for c in current_room.valid_cells():
			if not _occupied_cells.has(c):
				pool.append(c)
	if pool.is_empty():
		return Vector2i(-1, -1)
	return pool[randi() % pool.size()]
