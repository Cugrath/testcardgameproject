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
	# School-upgrade effects (added with the first batch of designed school
	# cards). Each has its own modifier script under scripts/<name>.gd.
	GENERATOR,
	CHANDELIER,
	PLANTER_BOX,
	KITCHEN_ISLAND,
	SPRINKLER,
	PAINT_CAN,
	FLOWER,
	CROCK_POT,
	# Weapon-cards: each replaces one of the player's two weapon slots for the
	# duration of one fight. Slot choice comes from the card-phase weapon
	# picker UI (rifle slot vs shotgun slot). All four are ammo_crate school
	# upgrades.
	NAIL_GUN,        # Construction
	SPRAY_PAINT,     # Decor
	WATERING_CAN,    # Gardening
	BLOW_TORCH,      # Kitchen
}

# Paint color picker choice. Set on cards that have a "Paint" keyword: 0 means
# unset (the player will be prompted to pick a color when the card lands in
# their deck), 1=Purple (existing slow + DoT), 2=Gold (2× money on kill),
# 3=Red (feng shui — speed/attack stack per painted instance).
enum PaintColor { UNSET, PURPLE, GOLD, RED }

enum Rarity { NORMAL, UNCOMMON, RARE, ULTRA_RARE }

enum ShapeMode { SCATTER, LINE }

# Card schools. Basic cards are starters and upgrade into one of the four
# specialist schools. Each non-Basic school will get its own thematic identity
# (effects/visuals); for now placeholder upgrades inherit the base card's
# effect and just carry the school's color + glyph badge.
enum School { BASIC, CONSTRUCTION, DECOR, GARDENING, KITCHEN }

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
@export var school: School = School.BASIC
# Map of School (int) → upgraded card .tres path. Empty = no upgrade. For
# the new Basic-→ specialist flow, jump_pad/cover/platform have 4 entries
# (CONSTRUCTION/DECOR/GARDENING/KITCHEN). ammo_crate/health_pack keep their
# legacy single-upgrade path under the BASIC key.
@export var upgraded_paths: Dictionary = {}
# Keywords mentioned in this card's text. Used by the tooltip system + auto-
# bolding in the description label. Match the canonical names in
# `KeywordRegistry.DESCRIPTIONS` (e.g. "Wet", "Charm", "Cook Up").
@export var keywords: Array[String] = []
@export var is_upgraded: bool = false
# Paint color choice (PaintColor enum). Only meaningful for cards that have a
# "Paint" keyword. UNSET (0) = player hasn't picked yet; the reward / shop
# add-card flow shows a picker UI before the card joins the deck.
@export var paint_color: int = PaintColor.UNSET


func has_upgrades() -> bool:
	return not upgraded_paths.is_empty()


func upgrade_path_for(target_school: int) -> String:
	if upgraded_paths.has(target_school):
		return upgraded_paths[target_school]
	return ""


static func school_name(s: int) -> String:
	match s:
		School.BASIC: return "Basic"
		School.CONSTRUCTION: return "Construction"
		School.DECOR: return "Decor"
		School.GARDENING: return "Gardening"
		School.KITCHEN: return "Kitchen"
	return "?"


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
		EffectType.GENERATOR: return "Generator"
		EffectType.CHANDELIER: return "Chandelier"
		EffectType.PLANTER_BOX: return "Planter"
		EffectType.KITCHEN_ISLAND: return "K. Island"
		EffectType.SPRINKLER: return "Sprinkler"
		EffectType.PAINT_CAN: return "Paint Can"
		EffectType.FLOWER: return "Flower"
		EffectType.CROCK_POT: return "Crock Pot"
		EffectType.NAIL_GUN: return "Nail Gun"
		EffectType.SPRAY_PAINT: return "Spray Paint"
		EffectType.WATERING_CAN: return "Water Can"
		EffectType.BLOW_TORCH: return "Blow Torch"
	return "?"


# Convenience for the paint-card system: true if this card has the Paint
# keyword, meaning it needs a color pick before it can be played.
func is_paint_card() -> bool:
	return keywords.has("Paint")


# Returns the display name with the chosen paint color suffixed (e.g.
# "Spray Paint (Gold)") once the player has picked one. Cards with no paint
# keyword and unset paint cards return the raw display_name unchanged so the
# UI doesn't accidentally annotate non-paint cards.
func paint_display_name() -> String:
	if not is_paint_card() or paint_color == PaintColor.UNSET:
		return display_name
	return "%s (%s)" % [display_name, paint_color_name(paint_color)]


# Static helper for the picker UI + tooltip code. Lives here (rather than
# StatusEffects) so the CardData enum + name strings stay co-located.
static func paint_color_name(pc: int) -> String:
	match pc:
		PaintColor.PURPLE: return "Purple"
		PaintColor.GOLD: return "Gold"
		PaintColor.RED: return "Red"
	return "?"


# Convenience for the weapon-card system: true if playing this card opens
# the weapon-slot picker (rifle vs shotgun) instead of queuing a normal
# arena modifier.
func is_weapon_card() -> bool:
	match effect_type:
		EffectType.NAIL_GUN, EffectType.SPRAY_PAINT, EffectType.WATERING_CAN, EffectType.BLOW_TORCH:
			return true
	return false


# Radius (in world meters) that the spawned modifier affects. Returns 0 for
# cards with no AoE — those skip the preview overlay. Values must mirror the
# 1.5x-scaled radii in the modifier scripts so the in-card preview matches
# the in-world effect.
func aoe_radius() -> float:
	match effect_type:
		EffectType.TIME_SLOW_BUBBLE: return 7.5
		EffectType.DECOY_PLAYER: return 18.0
		EffectType.EXPLOSIVE_BARREL: return 9.0
		EffectType.TESLA_COIL: return 18.0
		EffectType.BLACK_HOLE: return 9.0
		EffectType.BANNER: return 12.0
		EffectType.FLAME_TURRET: return 7.5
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
