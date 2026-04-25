# testcardgameproject — Session Notes for Claude

This file is auto-loaded at the start of every session. It exists to bring you up to speed on what this project is, what's been built, and where we left off. Keep it current as work progresses.

## Project pitch

Single-player deckbuilding roguelike prototype in **Godot 4.6** (GL Compatibility renderer). The hook is a two-phase loop:

1. **Card phase** — drag cards from hand onto a play zone. Each card queues a 3D arena modifier (jump pad, platform, cover wall, health pack, ammo crate) into a random unused cell of a 5×5 grid preview. Energy gates plays.
2. **Fight phase** — first-person shooter in a 20×20 arena. The 5×5 grid maps to world cells; queued modifiers spawn as real 3D props. Player vs. one stationary enemy turret with hitscan combat.

Loop today: card → fight → card → fight (no rewards, no map, no run structure yet — those are deferred).

Inspirations: Slay-the-Spire-style deckbuilding fused with arena FPS combat where the cards are the level designer.

## How we work together

- User states a mechanic → I ask clarifying questions before building → I implement + test → I summarize next steps.
- Most editor work goes through the **`godot-mcp-pro` MCP server** (execute_editor_script, set_input_action, set_project_setting, etc.). The MCP can drive the editor headlessly.
- **Permission allowlist** is in `.claude/settings.local.json` — covers all `mcp__godot-mcp-pro__*` tools plus standard file ops. User is tired of approving things; don't add new permission prompts unless necessary.
- **Git rules**: never modify global git config. Per-commit identity if needed via `git -c user.email=… -c user.name=…`. Don't commit unless asked.
- **MCP gotcha — `execute_editor_script` doesn't allow nested function defs.** Wraps everything in a single `run()`. Inline all helpers.
- **MCP gotcha — `validate_script` reports false positives** for autoloads ("Identifier not found: GameState"). Code works at runtime; ignore.
- **MCP gotcha — drag simulator can't trigger Godot's drag threshold.** To verify card-play UX, call `GameState.play_card(idx)` directly via `execute_game_script`, or have the user test manually.

## Current state — what's built

### Architecture

- **Autoload `GameState`** (`scripts/game_state.gd`) owns all run state: deck, hand, discard, energy, queued modifiers, phase enum, occupied grid cells. Emits `hand_changed`, `energy_changed`, `queue_changed`, `phase_changed`.
- **`Main`** (`scripts/main.gd`, scene `scenes/main.tscn`) listens to `phase_changed` and swaps in the card_phase or fight_phase scene instance.
- **Cards are Resources** (`extends Resource`, `class_name CardData`). Stored in `resources/cards/*.tres`. Effect kind is an enum; `effect_amount` is generic.

### Files (scripts)

| File | Role |
|---|---|
| `scripts/game_state.gd` | Autoload singleton — deck/hand/discard, energy, queued mods, phase, grid occupancy. HAND_SIZE=5, GRID_SIZE=5, max_energy=3. |
| `scripts/card_data.gd` | `CardData` Resource class. `enum EffectType { JUMP_PAD, PLATFORM, HEALTH_PACK, COVER, AMMO_CRATE }`. |
| `scripts/main.gd` | Phase swapper. |
| `scripts/card_phase.gd` | Card-phase Control. Builds 5×5 grid, refreshes hand, paints queued mod glyphs, Start Fight button. Grid path: `$Layout/PlayZone/Inner/PreviewAspect/PreviewPanel/Grid`. |
| `scripts/card.gd` | `CardView`. PanelContainer with drag. Recursively sets child `mouse_filter = IGNORE` so drag fires from anywhere on the card. |
| `scripts/play_zone.gd` | Drop target. `_drop_data` calls `GameState.play_card(hand_index)`. |
| `scripts/fight_phase.gd` | Fight-phase controller. Maps grid cell `(x,y)` → world `(x*4-8+2, 0, y*4-8+2)`. Spawns player + enemy + modifiers, handles win/lose. |
| `scripts/player_controller.gd` | `PlayerController` (`CharacterBody3D`). WASD + mouse look + Esc toggle + jump + LMB hitscan. Spawns yellow tracer. `damage_per_shot=20`, `max_hp=100`. |
| `scripts/enemy_turret.gd` | `EnemyTurret` (`StaticBody3D`). Faces player, hitscans every `fire_interval` (1.5s default), spawns red tracer ending at first hit (so cover blocks visibly). `max_hp=50`, `damage=12`, `sight_range=30`. |
| `scripts/tracer.gd` | Hitscan visual. Thin emissive box mesh between two world points, fades over `LIFETIME=0.08`. Player tracer: `Color(1.0, 0.95, 0.3)` (yellow). Turret tracer: `Color(1.0, 0.2, 0.2)` (red). |
| `scripts/jump_pad.gd` | Area3D, sets `body.velocity.y = 14` on entry. |
| `scripts/health_pack.gd` | Area3D, calls `body.heal(30)` then `queue_free()`. |

### Files (scenes & resources)

- `scenes/main.tscn` — root scene. Contains `Main` node + UI layer. Set as project main scene.
- `scenes/card_phase.tscn` — Control. Layout: TopBar (Energy/Deck/Discard/Queue labels) → PlayZone (drop target, contains AspectRatioContainer-wrapped 5×5 grid) → HandPanel (centered HBoxContainer) → BottomBar (StartFightButton).
- `scenes/card.tscn` — PanelContainer 140×200. Header has CostLabel + TitleLabel (left-aligned, `font_size=11`, ellipsis trim). ArtRect with placeholder ColorRect. EffectLabel + DescLabel.
- `scenes/fight_phase.tscn` — Node3D. Sun + WorldEnvironment, Arena (Floor + 4 walls, all StaticBody3D with collision), ModifiersRoot, SpawnRoot, UI CanvasLayer (HpLabel, EnemyHpLabel, StatusLabel, Crosshair).
- `scenes/jump_pad.tscn`, `scenes/health_pack.tscn` — modifier scenes.
- `resources/cards/*.tres` — 5 cards: jump_pad, platform, health_pack, cover, ammo_crate. Starter deck (in `game_state.gd`): 2× jump_pad, 3× platform, 1× health_pack, 2× cover, 2× ammo_crate.

### Project settings

- Window: **maximized windowed** (`display/window/size/mode = 2`). Viewport 1920×1080. Stretch mode `canvas_items` / aspect `expand`.
- Autoload: `GameState="*res://scripts/game_state.gd"`.
- Input actions: `move_forward` (W), `move_back` (S), `move_left` (A), `move_right` (D), `jump` (Space), `shoot` (LMB).

## Known issues & quirks

- **Ammo Crate is inert** in fight phase. Card exists, queues a marker on the grid, doesn't do anything when spawned. Wire it up when we add a real ammo system.
- **Tracer visual was test-bumped to 0.5s during dev** — has been **reverted to 0.08s** as of this session end. Don't bump it for "verification" — capture frames at high rate or use a separate test.
- **Owner-tree timing trap (already fixed, but watch for it):** When building a scene via `execute_editor_script`, you must `add_child` a parent BEFORE setting `owner = ed` on its descendants. Setting owner first silently fails to pack children. This bit us when the player fell to y=-8638 because a missing collision wasn't packed.
- **Player default forward is -Z**, but turret is at +Z. `_spawn_player()` sets `_player.rotation.y = PI` so player faces enemy.
- **`mouse_filter = STOP` on root + recursive `IGNORE` on descendants** is the load-bearing pattern that makes the whole card area draggable. Don't blindly add Control children without applying the same pattern.

## Pending / not yet done

- Save/commit the tracer feature (uncommitted as of session end).
- User has not yet manually verified that drag-from-art-area works after the recursive mouse_filter fix.

## Possible next mechanics (not yet chosen)

User picks the order; these are the candidates I've already considered:

1. **Card targeting on grid** — click card, then click a cell, instead of auto-placement. (User signaled "may change to targeted later".)
2. **Real ammo system** — Ammo Crate becomes meaningful. Player gets a magazine + reload, picks up ammo from spawned crates.
3. **Multiple enemies + arena variety** — more than one turret, maybe a melee/charger type.
4. **Encounter rewards & deckbuilding loop** — between fights, offer card picks. Lays foundation for the actual roguelike run.
5. **Card art slots populated** — placeholder shapes per effect type so cards visually distinguish themselves.
6. **Map / run structure** — Slay-the-Spire-style node graph between encounters.

## File map quick reference

```
testcardgameproject/
├── CLAUDE.md                       ← this file
├── project.godot
├── .claude/settings.local.json     ← MCP allowlist
├── .gitignore
├── scenes/
│   ├── main.tscn
│   ├── card_phase.tscn
│   ├── card.tscn
│   ├── fight_phase.tscn
│   ├── jump_pad.tscn
│   └── health_pack.tscn
├── scripts/
│   ├── game_state.gd       (autoload)
│   ├── card_data.gd
│   ├── main.gd
│   ├── card_phase.gd
│   ├── card.gd
│   ├── play_zone.gd
│   ├── fight_phase.gd
│   ├── player_controller.gd
│   ├── enemy_turret.gd
│   ├── tracer.gd
│   ├── jump_pad.gd
│   └── health_pack.gd
└── resources/cards/
    ├── jump_pad.tres
    ├── platform.tres
    ├── health_pack.tres
    ├── cover.tres
    └── ammo_crate.tres
```
