class_name StatusComponent
extends Node3D

# Per-enemy status component. Owns BOTH the active-status state dict and the
# floating glyph icons that render above the enemy head. Add as a child node
# to an enemy; position the component above the body (e.g. y = aim_height +
# offset). The component ticks itself in _process and self-removes expired
# entries, keeping enemy scripts thin (they only need to call apply / has /
# speed_mult).
#
# Emits status_applied(kind) the FIRST time a status lands (fresh apply) so
# the parent enemy can fire one-shot side-effects like Shock's apply-damage
# tick. Subsequent calls to apply() while the status is still active route
# to status_refreshed(kind) instead — they reset the duration but don't
# re-trigger the damage. Hostile DoT fields (paint puddles, electric zones)
# rely on this so the status can sit on the enemy continuously without
# grinding them down on every refresh tick.

signal status_applied(kind: int)
signal status_refreshed(kind: int)
# Fires every DOT_INTERVAL while a status with a DOT_DAMAGE entry is active.
# `dmg` comes straight from StatusEffects.DOT_DAMAGE. Each enemy connects
# this and routes the damage through their own take_damage. The tick is
# per-status-on-enemy, not per-source, so multiple overlapping puddles
# refreshing the same status don't multiply the damage rate.
signal status_tick(kind: int, dmg: int)

const ICON_SPACING_X: float = 0.32
const ICON_FONT_SIZE: int = 36
const ICON_PIXEL_SIZE: float = 0.005

# kind (int) → remaining seconds. Permanent statuses store INF and never tick.
var _remaining: Dictionary = {}
# kind (int) → Label3D node (1:1 with _remaining keys)
var _icons: Dictionary = {}
# Single global DoT timer — every DOT_INTERVAL we emit status_tick once per
# active status with a DoT entry. Single timer (vs per-status timers) keeps
# the tick cadence uniform across multiple DoTs on the same enemy.
var _dot_tick_timer: float = StatusEffects.DOT_INTERVAL


func _process(delta: float) -> void:
	if _remaining.is_empty():
		return
	var expired: Array = []
	for kind in _remaining.keys():
		var t: float = _remaining[kind]
		if t == INF:
			continue
		t -= delta
		if t <= 0.0:
			expired.append(kind)
		else:
			_remaining[kind] = t
	for kind in expired:
		_remove(kind)
	_dot_tick_timer -= delta
	if _dot_tick_timer <= 0.0:
		_dot_tick_timer = StatusEffects.DOT_INTERVAL
		for kind in _remaining.keys():
			var dmg: int = StatusEffects.dot_damage_for(kind)
			if dmg > 0:
				status_tick.emit(kind, dmg)


# Apply a status. Refreshes duration if already present. Returns true if the
# status was applied (false on Wet-gate failure for Shock/Frozen).
#
# Transmutation: applying CHILL to a Wet enemy upgrades to FROZEN and consumes
# the Wet (the water freezes). This is the only way to land Frozen indirectly
# — direct apply(FROZEN) still requires Wet via the gate.
func apply(kind: int) -> bool:
	if kind == StatusEffects.Kind.CHILL and has(StatusEffects.Kind.WET):
		_remove(StatusEffects.Kind.WET)
		return _force_apply(StatusEffects.Kind.FROZEN)
	if StatusEffects.requires_wet(kind) and not has(StatusEffects.Kind.WET):
		# Per design A: Shock/Frozen need a Wet target to land. Calling apply
		# on a dry enemy silently no-ops.
		return false
	return _force_apply(kind)


# Bypasses the Wet gate. Used by `apply()` for both the regular path (after
# the gate passes) and the transmutation path (Chill+Wet → Frozen) where
# the Wet was just consumed.
func _force_apply(kind: int) -> bool:
	var duration: float = INF if StatusEffects.is_permanent(kind) else StatusEffects.DEFAULT_DURATION
	var is_fresh: bool = not _remaining.has(kind)
	_remaining[kind] = duration
	if is_fresh:
		_add_icon(kind)
		status_applied.emit(kind)
	else:
		status_refreshed.emit(kind)
	return true


func remove(kind: int) -> void:
	if _remaining.has(kind):
		_remove(kind)


# "Consume Wet to apply X" pattern — returns true if the entity was Wet
# (which gets removed) and X was force-applied. Returns false if the entity
# wasn't Wet (no-op). Used by Generator and any future electrify source that
# wants Wet → Shocked transmutation. Bypasses the standard apply gate
# because we just removed the Wet that would otherwise gate it.
func consume_wet_apply(kind: int) -> bool:
	if not has(StatusEffects.Kind.WET):
		return false
	_remove(StatusEffects.Kind.WET)
	return _force_apply(kind)


func clear_all() -> void:
	for kind in _remaining.keys():
		_clear_icon(kind)
	_remaining.clear()
	_icons.clear()


func has(kind: int) -> bool:
	return _remaining.has(kind)


# Multiplicative speed factor from any movement-affecting statuses. Frozen
# trumps everything (returns 0.0). Multiple slow statuses stack by taking
# the slowest — currently Chill (0.5×) and Purple Paint (0.6×); a future card
# adding another slow just needs another `min(...)` line.
func speed_mult() -> float:
	if has(StatusEffects.Kind.FROZEN):
		return 0.0
	var mult: float = 1.0
	if has(StatusEffects.Kind.CHILL):
		mult = min(mult, StatusEffects.CHILL_SPEED_MULT)
	if has(StatusEffects.Kind.PURPLE_PAINT):
		mult = min(mult, StatusEffects.PURPLE_PAINT_SPEED_MULT)
	return mult


# Whether the enemy is allowed to fire / bite this frame. Both Shocked and
# Frozen suppress active attacks.
func can_attack() -> bool:
	return not (has(StatusEffects.Kind.SHOCKED) or has(StatusEffects.Kind.FROZEN))


# --- Internal ----------------------------------------------------------------

func _add_icon(kind: int) -> void:
	var lbl := Label3D.new()
	lbl.text = StatusEffects.glyph_for(kind)
	lbl.modulate = StatusEffects.color_for(kind)
	lbl.outline_modulate = Color(0, 0, 0, 1)
	lbl.outline_size = 6
	lbl.font_size = ICON_FONT_SIZE
	lbl.pixel_size = ICON_PIXEL_SIZE
	lbl.shaded = false
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	add_child(lbl)
	_icons[kind] = lbl
	_relayout()


func _remove(kind: int) -> void:
	_remaining.erase(kind)
	_clear_icon(kind)
	_relayout()


func _clear_icon(kind: int) -> void:
	if _icons.has(kind):
		var lbl: Label3D = _icons[kind]
		if is_instance_valid(lbl):
			lbl.queue_free()
		_icons.erase(kind)


# Center the row of icons on the component's local origin so positioning the
# whole row is just a matter of where the parent sets the component's pos.
func _relayout() -> void:
	var n: int = _icons.size()
	if n == 0:
		return
	var keys: Array = _icons.keys()
	keys.sort()
	var total_w: float = ICON_SPACING_X * float(n - 1)
	var start_x: float = -total_w * 0.5
	for i in n:
		var lbl: Label3D = _icons[keys[i]]
		if is_instance_valid(lbl):
			lbl.position = Vector3(start_x + ICON_SPACING_X * float(i), 0, 0)
