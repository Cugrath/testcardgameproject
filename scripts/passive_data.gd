class_name PassiveData
extends Resource

# Each passive applies a permanent run-wide buff. Effect is interpreted by the
# consumer (player_controller for combat passives, GameState for run-wide ones).
enum PassiveType {
	MAX_HP_BONUS,
	MAX_RIFLE_AMMO_BONUS,
	MAX_SHOTGUN_AMMO_BONUS,
	MELEE_DAMAGE_BONUS,
	RIFLE_DAMAGE_BONUS,
	MOVE_SPEED_BONUS,
	DASH_COOLDOWN_MULT,
	HAND_SIZE_BONUS,
	MAX_ENERGY_BONUS,
	GOLD_PER_KILL_BONUS,
	START_FULL_HEAL,
	# effect_amount is treated as a multiplier (e.g. 1.4 for +40%) and stacks
	# multiplicatively when acquired more than once.
	ELECTRIC_DAMAGE_MULT,
	FIRE_DAMAGE_MULT,
}

@export var id: StringName = &""
@export var display_name: String = "Untitled Passive"
@export_multiline var description: String = ""
@export var rarity: CardData.Rarity = CardData.Rarity.NORMAL
@export var effect_type: PassiveType = PassiveType.MAX_HP_BONUS
@export var effect_amount: float = 0.0


func summary() -> String:
	return "%s — %s" % [display_name, description]
