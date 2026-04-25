extends Area3D

@export var launch_velocity: float = 14.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body is CharacterBody3D:
		body.velocity.y = launch_velocity
