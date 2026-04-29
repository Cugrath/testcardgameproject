extends Node

const CARD_PHASE_SCENE := preload("res://scenes/card_phase.tscn")
const FIGHT_PHASE_SCENE := preload("res://scenes/fight_phase.tscn")
const REWARD_PHASE_SCRIPT := preload("res://scripts/reward_phase.gd")
const INTRO_PHASE_SCRIPT := preload("res://scripts/intro_phase.gd")
const MAP_PHASE_SCRIPT := preload("res://scripts/map_phase.gd")
const UPGRADE_PHASE_SCRIPT := preload("res://scripts/upgrade_phase.gd")
const PASSIVE_PHASE_SCRIPT := preload("res://scripts/passive_phase.gd")
const REST_PHASE_SCRIPT := preload("res://scripts/rest_phase.gd")
const SHOP_PHASE_SCRIPT := preload("res://scripts/shop_phase.gd")
const GAME_OVER_PHASE_SCRIPT := preload("res://scripts/game_over_phase.gd")

@onready var phase_root: Node = $PhaseRoot

var _current_phase_node: Node = null


func _ready() -> void:
	GameState.phase_changed.connect(_on_phase_changed)
	_swap_phase(GameState.current_phase)


func _on_phase_changed(phase: int) -> void:
	_swap_phase(phase)


func _swap_phase(phase: int) -> void:
	if _current_phase_node != null:
		_current_phase_node.queue_free()
		_current_phase_node = null

	# Shop is the only script-only phase that lives in 3D (walkable shop room),
	# so it gets a Node3D base instead of a Control. Everything else uses Control.
	if phase == GameState.Phase.SHOP:
		var shop := Node3D.new()
		shop.set_script(SHOP_PHASE_SCRIPT)
		_current_phase_node = shop
		phase_root.add_child(shop)
		return

	var script_for_phase: Script = null
	match phase:
		GameState.Phase.REWARD: script_for_phase = REWARD_PHASE_SCRIPT
		GameState.Phase.INTRO: script_for_phase = INTRO_PHASE_SCRIPT
		GameState.Phase.MAP: script_for_phase = MAP_PHASE_SCRIPT
		GameState.Phase.UPGRADE: script_for_phase = UPGRADE_PHASE_SCRIPT
		GameState.Phase.PASSIVE: script_for_phase = PASSIVE_PHASE_SCRIPT
		GameState.Phase.REST: script_for_phase = REST_PHASE_SCRIPT
		GameState.Phase.GAME_OVER: script_for_phase = GAME_OVER_PHASE_SCRIPT

	if script_for_phase != null:
		var node := Control.new()
		node.set_script(script_for_phase)
		_current_phase_node = node
		phase_root.add_child(node)
		return

	var scene: PackedScene
	match phase:
		GameState.Phase.CARD: scene = CARD_PHASE_SCENE
		GameState.Phase.FIGHT: scene = FIGHT_PHASE_SCENE
		_: return

	_current_phase_node = scene.instantiate()
	phase_root.add_child(_current_phase_node)
