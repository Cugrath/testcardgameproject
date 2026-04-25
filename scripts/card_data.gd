class_name CardData
extends Resource

enum EffectType { JUMP_PAD, PLATFORM, HEALTH_PACK, COVER, AMMO_CRATE }

@export var id: StringName = &""
@export var display_name: String = "Untitled"
@export_multiline var description: String = ""
@export var cost: int = 1
@export var effect_type: EffectType = EffectType.JUMP_PAD
@export var effect_amount: int = 1
@export var art: Texture2D


func effect_label() -> String:
	match effect_type:
		EffectType.JUMP_PAD: return "Jump Pad"
		EffectType.PLATFORM: return "Platform"
		EffectType.HEALTH_PACK: return "Health Pack"
		EffectType.COVER: return "Cover"
		EffectType.AMMO_CRATE: return "Ammo"
	return "?"
