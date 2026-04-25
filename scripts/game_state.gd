extends Node

signal hand_changed
signal energy_changed
signal queue_changed
signal phase_changed(phase: int)

enum Phase { CARD, FIGHT }

const HAND_SIZE: int = 5
const GRID_SIZE: int = 5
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

var current_phase: int = Phase.CARD
var max_energy: int = 3
var energy: int = 3

var draw_pile: Array[CardData] = []
var hand: Array[CardData] = []
var discard_pile: Array[CardData] = []
var queued_modifiers: Array[Dictionary] = []

var _occupied_cells: Array[Vector2i] = []


func _ready() -> void:
	_load_starting_deck()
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


func start_card_phase() -> void:
	current_phase = Phase.CARD
	energy = max_energy
	queued_modifiers.clear()
	_occupied_cells.clear()
	_discard_hand()
	draw_cards(HAND_SIZE)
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
	if idx < 0 or idx >= hand.size():
		return false
	var card: CardData = hand[idx]
	if card.cost > energy:
		return false
	energy -= card.cost

	var cells: Array[Vector2i] = []
	for i in card.effect_amount:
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


func _pick_random_empty_cell() -> Vector2i:
	var available: Array[Vector2i] = []
	for x in GRID_SIZE:
		for y in GRID_SIZE:
			var c := Vector2i(x, y)
			if not _occupied_cells.has(c):
				available.append(c)
	if available.is_empty():
		return Vector2i(-1, -1)
	return available[randi() % available.size()]
