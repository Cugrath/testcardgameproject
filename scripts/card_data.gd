class_name CardData
extends Resource

enum EffectType {
	JUMP_PAD,
	PLATFORM,
	HEALTH_PACK,
	COVER,
	AMMO_CRATE,
	EXPLOSIVE_BARREL,
	TIME_SLOW_BUBBLE,
	GRAPPLING_HOOK,
	DECOY_PLAYER,
	ENEMY_CONVERTER,
}

enum Rarity { NORMAL, UNCOMMON, RARE, ULTRA_RARE }

enum ShapeMode { SCATTER, LINE }

@export var id: StringName = &""
@export var display_name: String = "Untitled"
@export_multiline var description: String = ""
@export var cost: int = 1
@export var effect_type: EffectType = EffectType.JUMP_PAD
@export var effect_amount: int = 1
@export var rarity: Rarity = Rarity.NORMAL
@export var shape_mode: ShapeMode = ShapeMode.SCATTER
@export var cell_count: int = 1
@export var art: Texture2D


func effect_label() -> String:
	match effect_type:
		EffectType.JUMP_PAD: return "Jump Pad"
		EffectType.PLATFORM: return "Platform"
		EffectType.HEALTH_PACK: return "Health Pack"
		EffectType.COVER: return "Cover"
		EffectType.AMMO_CRATE: return "Ammo"
		EffectType.EXPLOSIVE_BARREL: return "Barrel"
		EffectType.TIME_SLOW_BUBBLE: return "Slow Zone"
		EffectType.GRAPPLING_HOOK: return "Grapple"
		EffectType.DECOY_PLAYER: return "Decoy"
		EffectType.ENEMY_CONVERTER: return "Convert"
	return "?"
