class_name BlueprintStyle
extends RefCounted

# Single source of truth for the blueprint UI palette + styling helpers.
# White text + thin white lines on deep blueprint blue, with sharp-cornered
# panels meant to evoke a technical drawing. All UI phases (map / card /
# reward / fight HUD / shop overlays) pull from here so the look stays
# consistent and tweakable from one spot.

# --- Palette -----------------------------------------------------------------

const BG: Color = Color(0.05, 0.20, 0.42)            # main blueprint paper blue
const BG_DEEP: Color = Color(0.03, 0.13, 0.30)       # sunken / behind panels
const PANEL: Color = Color(0.07, 0.27, 0.50)         # default panel surface
const PANEL_HIGH: Color = Color(0.11, 0.35, 0.62)    # hover / elevated
const PANEL_LOW: Color = Color(0.04, 0.16, 0.36)     # pressed / recessed

const BORDER: Color = Color(1, 1, 1)                 # blueprint white lines
const BORDER_DIM: Color = Color(1, 1, 1, 0.55)
const BORDER_FAINT: Color = Color(1, 1, 1, 0.25)

const TEXT: Color = Color(0.96, 0.98, 1.0)
const TEXT_MUTED: Color = Color(0.78, 0.86, 0.96)
const TEXT_FAINT: Color = Color(0.55, 0.68, 0.85)

const ACCENT: Color = Color(0.65, 0.90, 1.0)         # cyan highlight
const ACCENT_GOLD: Color = Color(1.0, 0.92, 0.55)    # warm-white for $/gold
const DANGER: Color = Color(1.0, 0.55, 0.55)
const SUCCESS: Color = Color(0.65, 1.0, 0.85)
const DISABLED: Color = Color(0.30, 0.45, 0.65)

const OUTLINE_DARK: Color = Color(0.0, 0.05, 0.12)   # used for HUD outlines over 3D

# Map node-type accents — soft chalk-on-blueprint palette so the legend still
# reads but everything stays inside the blueprint feel.
const NODE_FIGHT: Color = Color(1.00, 0.65, 0.55)
const NODE_ELITE: Color = Color(1.00, 0.80, 0.40)
const NODE_REST: Color = Color(0.55, 1.00, 0.78)
const NODE_SHOP: Color = Color(1.00, 0.92, 0.55)
const NODE_UPGRADE: Color = Color(0.65, 0.90, 1.00)
const NODE_PASSIVE: Color = Color(0.92, 0.72, 1.00)
const NODE_BOSS: Color = Color(1.00, 0.55, 0.78)

# Card-rarity accents (kept distinct but desaturated to fit blueprint).
const RARITY_NORMAL: Color = Color(0.85, 0.92, 1.00)
const RARITY_UNCOMMON: Color = Color(0.55, 1.00, 0.78)
const RARITY_RARE: Color = Color(0.55, 0.85, 1.00)
const RARITY_ULTRA: Color = Color(1.00, 0.65, 0.95)

# Card-school accents + glyphs. School color tints the card body; glyph sits
# in the top-left badge. Choices: triangle = scaffolding/Construction, sparkle
# = Decor, flower = Gardening, hot-springs = Kitchen, bullet = neutral Basic.
const SCHOOL_BASIC: Color = Color(0.92, 0.96, 1.00)
const SCHOOL_CONSTRUCTION: Color = Color(1.00, 0.65, 0.30)
const SCHOOL_DECOR: Color = Color(1.00, 0.55, 0.85)
const SCHOOL_GARDENING: Color = Color(0.55, 1.00, 0.70)
const SCHOOL_KITCHEN: Color = Color(1.00, 0.55, 0.40)

const GRID_SHADER_PATH: String = "res://shaders/blueprint_grid.gdshader"


# --- StyleBox factories ------------------------------------------------------

static func panel_box(bg: Color = PANEL, border: Color = BORDER, radius: int = 2, border_width: int = 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_width)
	s.set_corner_radius_all(radius)
	return s


# A taller-shouldered panel for big modal frames (slightly thicker border).
static func modal_box() -> StyleBoxFlat:
	return panel_box(PANEL, BORDER, 3, 2)


# --- Backgrounds -------------------------------------------------------------

# Full-rect blueprint background with subtle white grid pattern. Drop in
# directly; caller is responsible for parenting + ordering.
static func make_screen_bg() -> ColorRect:
	var bg := ColorRect.new()
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.color = BG
	var shader := load(GRID_SHADER_PATH) as Shader
	if shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		bg.material = mat
	return bg


# --- Button styling ----------------------------------------------------------

static func style_button(btn: Button, accent: Color = BORDER) -> void:
	btn.add_theme_stylebox_override("normal", panel_box(PANEL, accent))
	btn.add_theme_stylebox_override("hover", panel_box(PANEL_HIGH, BORDER))
	btn.add_theme_stylebox_override("pressed", panel_box(PANEL_LOW, ACCENT))
	btn.add_theme_stylebox_override("disabled", panel_box(BG_DEEP, DISABLED, 2, 1))
	btn.add_theme_stylebox_override("focus", panel_box(Color(0, 0, 0, 0), ACCENT, 2, 1))
	btn.add_theme_color_override("font_color", TEXT)
	btn.add_theme_color_override("font_hover_color", BORDER)
	btn.add_theme_color_override("font_pressed_color", ACCENT)
	btn.add_theme_color_override("font_disabled_color", TEXT_FAINT)
	btn.add_theme_color_override("font_focus_color", BORDER)


# Toggle-style buttons (e.g. wave tabs, dev free travel) — pressed state stays
# highlighted instead of just flashing on click.
static func style_toggle_button(btn: Button) -> void:
	style_button(btn)
	# Override pressed/hover so a held-down toggle reads as "active" cyan.
	btn.add_theme_stylebox_override("pressed", panel_box(PANEL_HIGH, ACCENT, 2, 2))


# --- Label styling -----------------------------------------------------------

static func style_label(lbl: Label, color: Color = TEXT, outlined: bool = false) -> void:
	lbl.add_theme_color_override("font_color", color)
	if outlined:
		lbl.add_theme_color_override("font_outline_color", OUTLINE_DARK)
		lbl.add_theme_constant_override("outline_size", 4)


# Apply blueprint styling to a generic PanelContainer (e.g. modals, hand panel).
static func style_panel(p: PanelContainer, bg: Color = PANEL, border: Color = BORDER) -> void:
	p.add_theme_stylebox_override("panel", panel_box(bg, border, 2, 2))


# --- Progress-bar styling ----------------------------------------------------

static func style_progress_bar(bar: ProgressBar, fill_color: Color = TEXT) -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(0)
	bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0.05, 0.12, 0.85)
	bg.set_border_width_all(1)
	bg.border_color = BORDER
	bg.set_corner_radius_all(0)
	bar.add_theme_stylebox_override("background", bg)


# --- Color helpers -----------------------------------------------------------

static func color_for_node_type(t: int) -> Color:
	match t:
		RunMap.NodeType.FIGHT: return NODE_FIGHT
		RunMap.NodeType.ELITE: return NODE_ELITE
		RunMap.NodeType.REST: return NODE_REST
		RunMap.NodeType.SHOP: return NODE_SHOP
		RunMap.NodeType.UPGRADE: return NODE_UPGRADE
		RunMap.NodeType.PASSIVE: return NODE_PASSIVE
		RunMap.NodeType.BOSS: return NODE_BOSS
	return BORDER_DIM


static func color_for_rarity(r: int) -> Color:
	match r:
		CardData.Rarity.NORMAL: return RARITY_NORMAL
		CardData.Rarity.UNCOMMON: return RARITY_UNCOMMON
		CardData.Rarity.RARE: return RARITY_RARE
		CardData.Rarity.ULTRA_RARE: return RARITY_ULTRA
	return RARITY_NORMAL


static func color_for_school(s: int) -> Color:
	match s:
		CardData.School.BASIC: return SCHOOL_BASIC
		CardData.School.CONSTRUCTION: return SCHOOL_CONSTRUCTION
		CardData.School.DECOR: return SCHOOL_DECOR
		CardData.School.GARDENING: return SCHOOL_GARDENING
		CardData.School.KITCHEN: return SCHOOL_KITCHEN
	return SCHOOL_BASIC


static func glyph_for_school(s: int) -> String:
	match s:
		CardData.School.BASIC: return "•"
		CardData.School.CONSTRUCTION: return "▲"
		CardData.School.DECOR: return "✦"
		CardData.School.GARDENING: return "✿"
		CardData.School.KITCHEN: return "♨"
	return "?"
