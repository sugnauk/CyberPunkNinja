extends Control
## HUD: crosshair, health, momentum (Flow / Surge / Overdrive), dash charges, combo, waves,
## lock-on target, upgrade draft cards, title screen, banners, flashes and a debug readout.

const Game = preload("res://scripts/game.gd")

var player = null
var main = null
var show_help := false
var show_debug := false
var title_font: Font
var shown_mom := 0.0

const INK := Color(0.95, 0.97, 1.0)
const QUIET := Color(0.85, 0.9, 1.0, 0.65)
const CYAN := Color(0.35, 0.95, 1.0)
const PINK := Color(1.0, 0.25, 0.6)
const AMBER := Color(1.0, 0.65, 0.2)
const RARITY := {"Common": Color(0.8, 0.85, 0.9), "Uncommon": Color(0.4, 1.0, 0.55), "Rare": Color(0.35, 0.7, 1.0), "Legendary": Color(1.0, 0.65, 0.2)}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Rajdhani", "Orbitron", "Eurostile", "DejaVu Sans", "Liberation Sans", "Arial", "sans-serif"])
	sf.font_weight = 700
	title_font = sf


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_help"):
		show_help = not show_help
	if Input.is_action_just_pressed("toggle_debug"):
		show_debug = not show_debug
	shown_mom = lerpf(shown_mom, player.momentum, clampf(10.0 * delta, 0.0, 1.0))
	queue_redraw()


func _bar(pos: Vector2, w: float, h: float, ratio: float, col: Color) -> void:
	draw_rect(Rect2(pos - Vector2(2, 2), Vector2(w + 4, h + 4)), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(pos, Vector2(w * clampf(ratio, 0.0, 1.0), h)), col)


func _text(pos: Vector2, s: String, size: int = 16, col: Color = INK, font: Font = null) -> void:
	var f := font if font != null else ThemeDB.fallback_font
	draw_string(f, pos + Vector2(1, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.6 * col.a))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _centered(y: float, s: String, size: int, col: Color, font: Font = null, cx: float = -1.0) -> void:
	var f := font if font != null else ThemeDB.fallback_font
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := (get_viewport_rect().size.x - w) * 0.5 if cx < 0.0 else cx - w * 0.5
	_text(Vector2(x, y), s, size, col, font)


func _draw() -> void:
	if player == null:
		return
	var vs := get_viewport_rect().size

	if main.flash_a > 0.0:
		var fc: Color = main.flash_color
		draw_rect(Rect2(Vector2.ZERO, vs), Color(fc.r, fc.g, fc.b, main.flash_a))

	if Game.mode == "title" or main.title_a > 0.0:
		var a: float = main.title_a
		draw_rect(Rect2(0, vs.y * 0.6, vs.x, vs.y * 0.4), Color(0.02, 0.0, 0.05, 0.4 * a))
		_centered(vs.y * 0.72, "SKYLINE RONIN", 72, Color(0.95, 0.98, 1.0, a), title_font)
		_centered(vs.y * 0.72 + 38, "Run the walls.  Fall like lightning.", 20, Color(0.4, 0.95, 1.0, 0.9 * a), title_font)
		if Game.mode == "title":
			var blink := 0.55 + 0.45 * sin(Time.get_ticks_msec() / 450.0)
			_centered(vs.y * 0.9, "Press any button", 18, Color(1, 1, 1, blink))
			return

	# Crosshair
	var c := vs * 0.5
	draw_circle(c, 2.5, Color(1, 1, 1, 0.8))
	if player.lock_target != null:
		draw_arc(c, 10.0, 0, TAU, 24, Color(1.0, 0.3, 0.5, 0.9), 2.0)

	# Health
	var hp_w: float = 260.0 * player.max_hp / 100.0
	_bar(Vector2(28, 28), hp_w, 10, player.hp / player.max_hp, Color(0.95, 0.2, 0.35))

	# Momentum, with its tier
	var tier: int = player.tier()
	var tier_col: Color = [QUIET, CYAN, AMBER, PINK][tier]
	var tier_name: String = ["", "FLOW", "SURGE", "OVERDRIVE"][tier]
	_bar(Vector2(28, 46), 260, 7, shown_mom / 100.0, tier_col)
	for mark in [34.0, 67.0]:
		draw_rect(Rect2(28 + 260 * mark / 100.0, 46, 2, 7), Color(0, 0, 0, 0.7))
	if tier > 0:
		_text(Vector2(296, 55), "%s  x%.2f" % [tier_name, player._dmg_mult()], 15, tier_col, title_font)

	# Dash charges
	var max_d: int = 1 + int(player.up.dashes)
	for i in max_d:
		var p := Vector2(36 + i * 22, 72)
		var on: bool = i < player.dashes or player.move == 0
		draw_colored_polygon(PackedVector2Array([p + Vector2(-7, 0), p + Vector2(0, -6), p + Vector2(7, 0), p + Vector2(0, 6)]), CYAN if on else Color(1, 1, 1, 0.18))

	# Combo
	if player.combo_count >= 2:
		var cs := 22 + mini(player.combo_count, 30)
		_text(Vector2(vs.x - 200, vs.y * 0.42), "%d HITS" % player.combo_count, cs, Color(1.0, 0.85, 0.4, clampf(player.combo_timer, 0.0, 1.0)), title_font)

	# Encounter status
	var status: String = main.status_text()
	if status != "":
		_centered(34, status, 20, INK, title_font)

	# Lock-on target bars
	var t = player.lock_target
	if t != null and is_instance_valid(t):
		var w := 260.0
		var x := (vs.x - w) * 0.5
		_bar(Vector2(x, 52), w, 6, t.hp / t.max_hp, Color(0.95, 0.25, 0.3))
		_bar(Vector2(x + 30, 62), w - 60, 4, t.posture / t.max_posture, CYAN if not t.is_broken() else AMBER)
		_centered(84, String(t.kind).capitalize(), 14, QUIET)

	if main.event_frames > 0:
		var ea := clampf(main.event_frames / 20.0, 0.0, 1.0)
		_centered(vs.y * 0.32, main.event_text, 28, Color(CYAN.r, CYAN.g, CYAN.b, ea), title_font)

	if main.banner_t > 0.0:
		var bl: float = main.banner_len
		var bt: float = bl - main.banner_t
		var ba := clampf(minf(bt / 0.5, main.banner_t / 0.7), 0.0, 1.0)
		draw_rect(Rect2(0, vs.y * 0.4, vs.x, 116), Color(0, 0, 0, 0.45 * ba))
		var bc: Color = main.banner_color
		_centered(vs.y * 0.4 + 70, main.banner_text, 58, Color(bc.r, bc.g, bc.b, ba), title_font)
		if main.banner_sub != "":
			_centered(vs.y * 0.4 + 100, main.banner_sub, 18, Color(0.9, 0.95, 1.0, 0.85 * ba), title_font)

	var hint: String = main.hint_text()
	if hint != "":
		_centered(vs.y * 0.78, hint, 18, INK)

	# Upgrade draft
	if Game.mode == "draft":
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.0, 0.06, 0.55))
		_centered(vs.y * 0.24, "CHOOSE AN UPGRADE", 34, INK, title_font)
		var cards: Array = main.draft
		var cw := 260.0
		var gap := 30.0
		var total := cards.size() * cw + (cards.size() - 1) * gap
		var x0 := (vs.x - total) * 0.5
		for i in cards.size():
			var u: Dictionary = cards[i]
			var rc: Color = RARITY.get(u.rarity, INK)
			var r := Rect2(x0 + i * (cw + gap), vs.y * 0.32, cw, 230)
			draw_rect(r, Color(0.05, 0.05, 0.1, 0.9))
			draw_rect(r, rc, false, 2.0)
			_text(r.position + Vector2(18, 32), "%d" % (i + 1), 22, rc, title_font)
			_text(r.position + Vector2(18, 76), String(u.name), 24, INK, title_font)
			_text(r.position + Vector2(18, 100), String(u.rarity), 14, rc)
			var words: PackedStringArray = String(u.desc).split(" ")
			var line := ""
			var ly := 140.0
			for wd in words:
				if (line + " " + wd).length() > 26:
					_text(r.position + Vector2(18, ly), line, 16, QUIET)
					ly += 22.0
					line = wd
				else:
					line = wd if line == "" else line + " " + wd
			_text(r.position + Vector2(18, ly), line, 16, QUIET)
		_centered(vs.y * 0.32 + 270, "Keys 1-3 or d-pad left / up / right", 15, QUIET)

	if show_debug:
		_text(Vector2(28, vs.y - 40), player.state_text(), 16, CYAN)
	else:
		_text(Vector2(28, vs.y - 22), "H  controls   ·   F2  debug   ·   Esc  free the mouse", 13, QUIET)

	if show_help:
		var lines := [
			"Move  WASD / left stick      Look  mouse / right stick",
			"Jump  Space / A   (into a wall to wall-run; jump again to wall-jump)",
			"Dash  Shift / B   (one in the air; walls and the ground refill it)",
			"Slide  Ctrl or C / L3   (while running)",
			"Attack  LMB / X   (in the air with a target ahead: zip strike)",
			"Heavy  RMB or E / Y   (in the air: dive attack)",
			"Parry  Q / LB   (tap just before a hit; also returns bolts)",
			"Lock on  Tab / R3",
		]
		var y0 := vs.y - 70 - lines.size() * 20
		draw_rect(Rect2(20, y0 - 24, 560, lines.size() * 20 + 18), Color(0, 0, 0, 0.45))
		for i in lines.size():
			_text(Vector2(32, y0 + i * 20), lines[i], 14, INK)
