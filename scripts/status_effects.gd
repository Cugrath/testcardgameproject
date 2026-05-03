class_name StatusEffects
extends RefCounted

# Central registry for the per-enemy status framework. Statuses are stored on
# enemies as `Dictionary[int kind → float remaining_seconds]`. Apply via
# `enemy.apply_status(kind)` — it sets remaining to DEFAULT_DURATION (or
# refreshes if already present). Each enemy ticks remaining every physics
# frame and removes the entry when it reaches zero. The icons component
# (`status_icons.gd`) renders a small floating glyph per active status above
# the enemy head.

# Wire each enemy's behavior to gate on `has_status(SHOCK)` / `has_status(FROZEN)`
# / `chill_speed_mult()`. Wet on its own is inert — it gates Shock/Frozen
# application (per design: only Wet enemies can be Shocked or Frozen).

enum Kind { WET, SHOCKED, CHILL, FROZEN, CHARM, PURPLE_PAINT, GOLD_PAINT, RED_PAINT, HEAT }

const DEFAULT_DURATION: float = 4.0
const CHILL_SPEED_MULT: float = 0.5
# Slow applied while the PURPLE_PAINT status is active. Stacks with Chill —
# the slowest of all active speed-affecting statuses wins (see status_component
# .speed_mult).
const PURPLE_PAINT_SPEED_MULT: float = 0.6
# Convenience for older references.
const SHOCK_APPLY_DAMAGE: int = 10
# DoT tick cadence (used by StatusComponent for the status_tick signal).
const DOT_INTERVAL: float = 1.0


# Per-status one-shot apply damage. Fired the FIRST time a status lands on
# an enemy (StatusComponent.status_applied signal); subsequent refreshes via
# status_refreshed do NOT re-deal damage. Function-form (instead of a
# Dictionary const) sidesteps a Godot 4 parse-resolution quirk where
# external static const Dictionaries can't be looked up by class_name.
static func apply_damage_for(kind: int) -> int:
	match kind:
		Kind.SHOCKED: return 10
	return 0


# Per-status damage-over-time. While the status is active, StatusComponent
# fires status_tick(kind, dmg) once every DOT_INTERVAL seconds. Multiple
# refreshes don't stack — the rate is per-status-on-enemy, not per source,
# so two overlapping paint puddles don't double-tick the enemy.
static func dot_damage_for(kind: int) -> int:
	match kind:
		Kind.PURPLE_PAINT: return 2
		Kind.HEAT: return 4
	return 0

# Per-status visual glyph (floats above enemy head). Single Unicode char so it
# renders in the default font without asset work.
const GLYPH := {
	Kind.WET: "~",
	Kind.SHOCKED: "⚡",
	Kind.CHILL: "❄",
	Kind.FROZEN: "❅",
	Kind.CHARM: "♥",
	Kind.PURPLE_PAINT: "●",
	Kind.GOLD_PAINT: "$",
	Kind.RED_PAINT: "◆",
	Kind.HEAT: "♨",
}

const COLOR := {
	Kind.WET: Color(0.40, 0.75, 1.00),
	Kind.SHOCKED: Color(1.00, 0.95, 0.30),
	Kind.CHILL: Color(0.65, 0.95, 1.00),
	Kind.FROZEN: Color(0.85, 0.95, 1.00),
	Kind.CHARM: Color(1.00, 0.55, 0.85),
	Kind.PURPLE_PAINT: Color(0.65, 0.30, 0.95),
	Kind.GOLD_PAINT: Color(1.00, 0.85, 0.30),
	Kind.RED_PAINT: Color(0.95, 0.25, 0.30),
	Kind.HEAT: Color(1.00, 0.55, 0.20),
}

const DISPLAY_NAME := {
	Kind.WET: "Wet",
	Kind.SHOCKED: "Shocked",
	Kind.CHILL: "Chill",
	Kind.FROZEN: "Frozen",
	Kind.CHARM: "Charm",
	Kind.PURPLE_PAINT: "Purple Paint",
	Kind.GOLD_PAINT: "Gold Paint",
	Kind.RED_PAINT: "Red Paint",
	Kind.HEAT: "Heat",
}


# Maps a paint color picker choice (PaintColor enum) to the corresponding
# status. Centralized so paint_surface / paint_can / future Spray Paint
# weapon all hand back the same answer.
static func status_for_paint_color(paint_color: int) -> int:
	match paint_color:
		1: return Kind.PURPLE_PAINT
		2: return Kind.GOLD_PAINT
		3: return Kind.RED_PAINT
	return Kind.PURPLE_PAINT


# Display color for a paint choice. UI uses this for color swatches.
static func color_for_paint_choice(paint_color: int) -> Color:
	match paint_color:
		1: return Color(0.65, 0.30, 0.95)
		2: return Color(1.00, 0.85, 0.30)
		3: return Color(0.95, 0.25, 0.30)
	return Color(1, 1, 1)


# Statuses that require the target to already be Wet to apply. If you call
# `apply_status(SHOCKED)` on a dry enemy it silently no-ops (per design A).
const WET_GATED: Array = [Kind.SHOCKED, Kind.FROZEN]


# Whether this status is permanent (no countdown). Charm flips faction so it
# stays on the unit indefinitely. Paint statuses tick down like any debuff.
const PERMANENT: Array = [Kind.CHARM]


static func glyph_for(kind: int) -> String:
	if GLYPH.has(kind):
		return GLYPH[kind]
	return "?"


static func color_for(kind: int) -> Color:
	if COLOR.has(kind):
		return COLOR[kind]
	return Color(1, 1, 1)


static func display_name(kind: int) -> String:
	if DISPLAY_NAME.has(kind):
		return DISPLAY_NAME[kind]
	return "?"


static func is_permanent(kind: int) -> bool:
	return PERMANENT.has(kind)


static func requires_wet(kind: int) -> bool:
	return WET_GATED.has(kind)
