class_name KeywordRegistry
extends RefCounted

# Central registry for card-text keywords. Each card stores a list of keyword
# strings (CardData.keywords) and the tooltip system looks them up here for
# display + auto-bolding in card descriptions. Keep canonical names; cards
# that include a keyword in their text should match the spelling exactly.
#
# Keywords come in three buckets:
#   - School identity: Electrify, Powered, Water Source, Paint, Charm,
#     Soil, Plants, Produce, Fruit, Cook Up, Meat, Veggies
#   - Status effects (also rendered as floating icons over enemies):
#     Wet, Shocked, Chill, Frozen
#
# "Charm X" / "Produce X" cards should list the keyword as just "Charm" /
# "Produce"; the X is per-card numeric and shown in the card's own text.

const DESCRIPTIONS: Dictionary = {
	"Electrify": "Powers nearby cards and electrifies nearby water.",
	"Powered": "A bonus effect triggered by Electrifying this card.",
	"Water Source": "Produces water. Water can be Electrified or used to buff Plants.",
	"Paint": "Sticks to enemies or the environment. Effect varies by color.",
	"Charm": "Charms up to X nearby enemies, making them fight for you.",
	"Soil": "Plants can be grown here.",
	"Plants": "Requires Soil to be placed. Can be Watered to receive buffs.",
	"Produce": "Creates up to X Fruit or Veggies at a time.",
	"Fruit": "A healing food consumable. Can be Cooked Up to be improved.",
	"Cook Up": "Improve a Food consumable, adding an additional effect.",
	"Meat": "A food consumable. Grants a temporary Damage Buff.",
	"Veggies": "A food consumable. Grants a temporary Speed Buff.",
	"Wet": "A debuff that makes enemies vulnerable to being Shocked or Frozen.",
	"Shocked": "A debuff that makes enemies unable to attack.",
	"Chill": "A debuff that makes enemies move slower.",
	"Frozen": "A debuff that freezes enemies in place.",
	"Heat": "A debuff that burns enemies for damage over time.",
}


static func description_for(keyword: String) -> String:
	if DESCRIPTIONS.has(keyword):
		return DESCRIPTIONS[keyword]
	return ""


static func is_known(keyword: String) -> bool:
	return DESCRIPTIONS.has(keyword)


static func all_keywords() -> Array:
	return DESCRIPTIONS.keys()
