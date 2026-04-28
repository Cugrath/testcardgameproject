extends Area3D

@export var launch_velocity: float = 14.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	# Only the player gets launched. Otherwise grounded enemies (crawlers)
	# bounce on the same pad forever and stall in place.
	if not body.is_in_group("player"):
		return
	if body is CharacterBody3D:
		body.velocity.y = launch_velocity
