extends Area3D

# Player-only jump pad. Emits player_jumped(body) so derived modifier scripts
# (Sprinkler / Paint Can / Crock Pot / Flower) can hook the bounce event
# without forking jump-pad logic — they instantiate this node as a child and
# connect to the signal.

signal player_jumped(body: Node)

@export var launch_velocity: float = 21.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	# Only the player gets launched. Otherwise grounded enemies (crawlers)
	# bounce on the same pad forever and stall in place.
	if not body.is_in_group("player"):
		return
	if body is CharacterBody3D:
		body.velocity.y = launch_velocity
		player_jumped.emit(body)
