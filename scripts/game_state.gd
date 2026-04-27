extends Node

signal hand_changed
signal energy_changed
signal queue_changed
signal phase_changed(phase: int)
signal room_changed(room: RoomShape)

enum Phase { CARD, FIGHT }

const HAND_SIZE: int = 5
const STARTING_DECK_PATHS: Array[String] = [
	"res://resources/cards/jump_pad.tres",
	"res://resources/cards/jump_pad.tres",
	"res://resources/cards/platform.tres",
	"res://resources/cards/platform.tres",
	"res://resources/cards/platform.tres",
	"res://resources/cards/health_pack.tres",
	"res://resources/cards/cover.tres",
	"res://resources/cards/cover.tres",
	"res://resources/cards/ammo_crate.tres",
	"res://resources/cards/ammo_crate.tres",
]
const ROOM_PATHS: Array[String] = [
	"res://resources/rooms/square.tres",
	"res://resources/rooms/wide_hall.tres",
	"res://resources/rooms/l_shape.tres",
	"res://resources/rooms/plus_shape.tres",
	"res://resources/rooms/notched.tres",
	"res://resources/rooms/arena_20.tres",
	"res://resources/rooms/corridors.tres",
	"res://resources/rooms/stadium.tres",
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

const MIN_TURRETS: int = 1
const MAX_TURRETS: int = 3
const MIN_BATS: int = 1
const MAX_BATS: int = 6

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
	if room == null:
		return
	var pool: Array[Vector2i] = []
	for c in room.candidate_enemy_spawns():
		if c != room.player_spawn_cell:
			pool.append(c)
	if pool.is_empty():
		return
	# 0 = turrets only, 1 = bats only, 2 = both
	var roll: int = randi() % 3
	var has_turrets: bool = roll != 1
	var has_bats: bool = roll != 0
	if has_turrets:
		var tp := pool.duplicate()
		tp.shuffle()
		var count: int = mini(randi_range(MIN_TURRETS, MAX_TURRETS), tp.size())
		for i in count:
			current_enemy_spawns.append(tp[i])
	if has_bats:
		var bp: Array[Vector2i] = []
		for c in pool:
			if not current_enemy_spawns.has(c):
				bp.append(c)
		if bp.is_empty():
			bp = pool.duplicate()
		bp.shuffle()
		var count: int = mini(randi_range(MIN_BATS, MAX_BATS), bp.size())
		for i in count:
			current_bat_spawns.append(bp[i])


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
	start_card_phase()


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


func play_card_at(idx: int, anchor: Vector2i) -> bool:
	if idx < 0 or idx >= hand.size():
		return false
	if not _is_cell_playable(anchor):
		return false
	var card: CardData = hand[idx]
	if card.cost > energy:
		return false
	energy -= card.cost

	var cells: Array[Vector2i] = []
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
	})
	hand.remove_at(idx)
	discard_pile.append(card)
	energy_changed.emit()
	queue_changed.emit()
	hand_changed.emit()
	return true


func _is_cell_playable(cell: Vector2i) -> bool:
	if current_room == null or not current_room.is_valid(cell):
		return false
	return not _occupied_cells.has(cell)


func _pick_random_empty_cell() -> Vector2i:
	var pool: Array[Vector2i] = []
	if current_room != null:
		for c in current_room.valid_cells():
			if not _occupied_cells.has(c):
				pool.append(c)
	if pool.is_empty():
		return Vector2i(-1, -1)
	return pool[randi() % pool.size()]
