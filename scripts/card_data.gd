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
	TESLA_COIL,
	HEAL_TURRET,
	BLACK_HOLE,
	GRENADE_LAUNCHER,
	BANNER,
	SCARAB,
	TESLA_RIFLE,
	FLAME_TURRET,
	FLAMETHROWER,
	ENERGY_BOOST,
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
@export_file("*.tres") var upgraded_path: String = ""
@export var is_upgraded: bool = false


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
		EffectType.TESLA_COIL: return "Tesla"
		EffectType.HEAL_TURRET: return "HealT"
		EffectType.BLACK_HOLE: return "BHole"
		EffectType.GRENADE_LAUNCHER: return "Grnd"
		EffectType.BANNER: return "Banner"
		EffectType.SCARAB: return "Scrb"
		EffectType.TESLA_RIFLE: return "TRifle"
		EffectType.FLAME_TURRET: return "FlmT"
		EffectType.FLAMETHROWER: return "Flame"
		EffectType.ENERGY_BOOST: return "Energy"
	return "?"


# Radius (in world meters) that the spawned modifier affects. Returns 0 for
# cards with no AoE — those skip the preview overlay.
func aoe_radius() -> float:
	match effect_type:
		EffectType.TIME_SLOW_BUBBLE: return 5.0
		EffectType.DECOY_PLAYER: return 12.0
		EffectType.EXPLOSIVE_BARREL: return 6.0
		EffectType.TESLA_COIL: return 12.0
		EffectType.BLACK_HOLE: return 6.0
		EffectType.BANNER: return 8.0
		EffectType.FLAME_TURRET: return 5.0
	return 0.0


# Translucent tint used on the card-preview AoE overlay.
func aoe_color() -> Color:
	match effect_type:
		EffectType.TIME_SLOW_BUBBLE: return Color(0.40, 0.85, 1.00, 0.30)
		EffectType.DECOY_PLAYER: return Color(0.45, 0.65, 1.00, 0.30)
		EffectType.EXPLOSIVE_BARREL: return Color(1.00, 0.55, 0.20, 0.30)
		EffectType.TESLA_COIL: return Color(0.45, 0.85, 1.00, 0.25)
		EffectType.BLACK_HOLE: return Color(0.55, 0.30, 0.95, 0.30)
		EffectType.BANNER: return Color(1.00, 0.85, 0.30, 0.25)
		EffectType.FLAME_TURRET: return Color(1.00, 0.45, 0.10, 0.30)
	return Color(0, 0, 0, 0)
