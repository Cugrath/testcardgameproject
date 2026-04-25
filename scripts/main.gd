extends Node

const CARD_PHASE_SCENE := preload("res://scenes/card_phase.tscn")
const FIGHT_PHASE_SCENE := preload("res://scenes/fight_phase.tscn")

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

	var scene: PackedScene
	match phase:
		GameState.Phase.CARD: scene = CARD_PHASE_SCENE
		GameState.Phase.FIGHT: scene = FIGHT_PHASE_SCENE
		_: return

	_current_phase_node = scene.instantiate()
	phase_root.add_child(_current_phase_node)
