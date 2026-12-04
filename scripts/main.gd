extends Node3D
## Skyline Ronin: sets up the district, the ronin, the camera and HUD, and runs the survival
## encounter: waves of synthetic enemies pour out of the alleys into the plaza, and between
## waves you draft one of three upgrades.

const Game = preload("res://scripts/game.gd")
const Body = preload("res://scripts/body.gd")
const CityScript = preload("res://scripts/city.gd")
const PlayerScript = preload("res://scripts/player.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const CamScript = preload("res://scripts/cam.gd")
const HudScript = preload("res://scripts/hud.gd")
const SfxScript = preload("res://scripts/sfx.gd")
const FxScript = preload("res://scripts/fx.gd")

const WAVES := [
	{"drone": 8},
	{"drone": 12, "spitter": 2},
	{"drone": 12, "hunter": 3, "spitter": 2},
	{"drone": 14, "hunter": 3, "spitter": 3, "juggernaut": 1},
	{"drone": 18, "hunter": 5, "spitter": 4, "juggernaut": 2},
]
const MAX_ALIVE := 22
const UPGRADES := [
	{"id": "dashes", "name": "Twin Thrusters", "desc": "+1 air dash charge.", "rarity": "Uncommon"},
	{"id": "air_jumps", "name": "Grav Step", "desc": "+1 mid-air jump.", "rarity": "Uncommon"},
	{"id": "dive_radius", "name": "Impact Lattice", "desc": "Dive shockwaves are 40% wider.", "rarity": "Common"},
	{"id": "parry_reset", "name": "Counterflow", "desc": "Parries refill your dashes and give a burst of momentum.", "rarity": "Rare"},
	{"id": "wall_blade", "name": "Wall-Edge", "desc": "Touching a wall charges your blade: the next hit deals +50%.", "rarity": "Rare"},
	{"id": "exec_heal", "name": "Siphon", "desc": "Executions restore 15 health.", "rarity": "Uncommon"},
	{"id": "slow_decay", "name": "Flywheel", "desc": "Momentum fades half as fast on the ground.", "rarity": "Common"},
	{"id": "vigor", "name": "Reinforced Chassis", "desc": "+25 max health and a full repair.", "rarity": "Common"},
	{"id": "overdrive", "name": "Overclock", "desc": "Start every wave at Surge momentum.", "rarity": "Legendary"},
]

var city
var player
var cam
var hud
var web := false

# Encounter
var wave := -1            # -1 = not started
var spawn_queue: Array = []
var spawn_timer := 0.0
var wave_break := 0.0
var started_at := 0.0
var victory := false
var draft: Array = []
var taken: Array = []

# Messages read by the HUD
var event_text := ""
var event_frames := 0
var banner_text := ""
var banner_sub := ""
var banner_color := Color(1, 1, 1)
var banner_t := 0.0
var banner_len := 0.0
var flash_color := Color(1, 1, 1)
var flash_a := 0.0
var title_a := 1.0

# Test modes
var showcase_dir := ""
var movetest := false
var sc_frame := 0
var sc_releases: Array = []
var test_log := {}


func _ready() -> void:
	process_priority = -10
	web = OS.has_feature("web")
	Game.main = self
	Game.mode = "title"
	Game.hitstop = 0
	var sfx = SfxScript.new()
	add_child(sfx)
	Game.sfx = sfx
	var fx = FxScript.new()
	add_child(fx)
	Game.fx = fx
	_setup_input()
	city = CityScript.new()
	add_child(city)
	city.build()

	player = PlayerScript.new()
	add_child(player)
	Game.player = player
	player.global_position = Vector3(0, 0.2, 22)
	player.spawn = player.global_position
	player.rotation.y = 0.0

	cam = CamScript.new()
	cam.target = player
	var toward := Vector3(Game.sun_dir.x, 0, Game.sun_dir.z).normalized()
	cam.title_pos = Vector3(14, 3.0, 18)
	cam.title_look = cam.title_pos + toward * 60.0 + Vector3(0, 18.0, 0)
	add_child(cam)
	cam.camera.make_current()
	player.cam = cam

	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HudScript.new()
	hud.player = player
	hud.main = self
	layer.add_child(hud)

	for a in OS.get_cmdline_user_args():
		if a.begins_with("--showcase="):
			showcase_dir = a.trim_prefix("--showcase=")
			DirAccess.make_dir_recursive_absolute(showcase_dir)
			Engine.max_physics_steps_per_frame = 1
		if a == "--movetest":
			movetest = true


func _input(event: InputEvent) -> void:
	if Game.mode == "title":
		var pressed := (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed()
		if pressed and title_a > 0.99:
			_start_game()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.is_pressed() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventKey and event.is_pressed() and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _start_game() -> void:
	Game.mode = "play"
	cam.yaw = PI
	cam.yaw = 0.0
	if not movetest and showcase_dir == "":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.play("wave", -6.0, 0.0, 1.4)
	get_tree().create_timer(1.2).timeout.connect(func(): banner("Kagaribi District", "Sunset  ·  Plaza of the Thousand Lanterns", Color(0.4, 0.95, 1.0), 3.5))


# ======================================================================
func _physics_process(delta: float) -> void:
	if Game.hitstop > 0:
		Game.hitstop -= 1
	if movetest:
		_movetest_step()
	elif showcase_dir != "":
		_showcase_step()
	if Game.mode != "play":
		return
	# Start the encounter by stepping under the torii.
	if wave == -1 and player.global_position.distance_to(city.beacon_pos) < 5.0 and player.is_on_floor():
		_next_wave()
	if wave >= 0 and not victory:
		_run_wave(delta)


func _process(delta: float) -> void:
	if event_frames > 0:
		event_frames -= 1
	if banner_t > 0.0:
		banner_t = maxf(banner_t - delta, 0.0)
	flash_a = maxf(flash_a - delta * 2.5, 0.0)
	if Game.mode != "title":
		title_a = maxf(title_a - delta * 0.9, 0.0)
	if Game.mode == "draft":
		for i in 3:
			if Input.is_action_just_pressed("menu_%d" % (i + 1)) and i < draft.size():
				_take_upgrade(draft[i])
	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()


func status_text() -> String:
	if wave == -1:
		return ""
	if victory:
		return "DISTRICT CLEANSED"
	if wave_break > 0.0:
		return "WAVE %d INCOMING  %.0f" % [wave + 2, ceilf(wave_break)] if wave + 1 < WAVES.size() else ""
	return "WAVE %d / %d   ·   %d HOSTILES" % [wave + 1, WAVES.size(), _alive() + spawn_queue.size()]


func hint_text() -> String:
	if Game.mode == "play" and wave == -1 and title_a < 0.3:
		return "Walk under the torii in the plaza to begin the encounter"
	return ""


# ---------------- encounter ----------------
func _alive() -> int:
	var n := 0
	for e in Game.enemies(get_tree()):
		if e.is_alive():
			n += 1
	return n


func _next_wave() -> void:
	wave += 1
	if wave >= WAVES.size():
		_victory()
		return
	if wave == 0:
		started_at = Time.get_ticks_msec() / 1000.0
	spawn_queue.clear()
	var w: Dictionary = WAVES[wave]
	for k in w.keys():
		for i in int(w[k]):
			spawn_queue.append(k)
	spawn_queue.shuffle()
	# Heavies arrive last, for a crescendo.
	spawn_queue.sort_custom(func(a, b): return a != "juggernaut" and b == "juggernaut")
	spawn_timer = 1.0
	wave_break = 0.0
	if taken.has("overdrive"):
		player.momentum = maxf(player.momentum, 40.0)
	Game.play("wave", 0.0, 0.0)
	Game.sfx.music_on = true
	banner("Wave %d" % (wave + 1), ["They come from the alleys", "Spitters on the rooftops' edge", "Hunters: they leap", "A juggernaut. Parry it.", "Everything"][wave], Color(1.0, 0.3, 0.5), 2.6)


func _run_wave(delta: float) -> void:
	if wave_break < 0.0:
		return   # waiting for the upgrade draft
	if wave_break > 0.0:
		wave_break -= delta
		if wave_break <= 0.0:
			_next_wave()
		return
	if Game.mode == "draft":
		return
	spawn_timer -= delta
	if spawn_queue.size() > 0 and spawn_timer <= 0.0 and _alive() < MAX_ALIVE:
		_spawn(spawn_queue.pop_front())
		spawn_timer = 0.35
	if spawn_queue.is_empty() and _alive() == 0 and Game.mode == "play":
		_wave_cleared()


func _spawn(kind: String) -> void:
	var pts: Array = city.spawn_points.duplicate()
	pts.shuffle()
	var p: Vector3 = pts[0]
	for q in pts:
		if q.distance_to(player.global_position) > 14.0:
			p = q
			break
	var e = EnemyScript.new()
	e.kind = kind
	e.player = player
	add_child(e)
	e.global_position = p + Vector3(randf_range(-1.5, 1.5), 0.2, randf_range(-1.5, 1.5))
	Game.fx.motes(e.global_position + Vector3(0, 1, 0), Color(1.0, 0.3, 0.3), 8, 0.6, 0.5)


func _wave_cleared() -> void:
	Game.sfx.music_on = false
	if wave + 1 >= WAVES.size():
		_victory()
		return
	Game.play("upgrade", -2.0, 0.0)
	banner("Wave %d Cleared" % (wave + 1), "", Color(0.4, 0.95, 1.0), 2.2)
	get_tree().create_timer(1.6).timeout.connect(_open_draft)
	wave_break = -1.0   # held until the draft is taken
	Game.mode = "play"


func _open_draft() -> void:
	var pool: Array = []
	for u in UPGRADES:
		if not taken.has(u.id) or u.id in ["dashes", "air_jumps", "vigor", "dive_radius"]:
			pool.append(u)
	pool.shuffle()
	draft = pool.slice(0, 3)
	Game.mode = "draft"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if showcase_dir == "" and not movetest else Input.mouse_mode


func _take_upgrade(u: Dictionary) -> void:
	taken.append(u.id)
	match String(u.id):
		"dashes":
			player.up.dashes += 1
		"air_jumps":
			player.up.air_jumps += 1
		"dive_radius":
			player.up.dive_radius *= 1.4
		"vigor":
			player.max_hp += 25.0
			player.hp = player.max_hp
		_:
			player.up[u.id] = true
	player.hp = minf(player.hp + 30.0, player.max_hp)
	Game.play("upgrade", 0.0, 0.0)
	Game.fx.motes(player.global_position + Vector3(0, 1, 0), RARITY_COLOR(String(u.rarity)), 30, 1.2, 0.6)
	event(String(u.name))
	draft = []
	Game.mode = "play"
	wave_break = 5.0
	if showcase_dir == "" and not movetest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func RARITY_COLOR(r: String) -> Color:
	match r:
		"Uncommon":
			return Color(0.4, 1.0, 0.55)
		"Rare":
			return Color(0.35, 0.7, 1.0)
		"Legendary":
			return Color(1.0, 0.65, 0.2)
	return Color(0.85, 0.9, 1.0)


func _victory() -> void:
	victory = true
	Game.sfx.music_on = false
	var secs := Time.get_ticks_msec() / 1000.0 - started_at
	Game.play("victory", 2.0, 0.0)
	slowmo(0.3, 1.0)
	banner("District Cleansed", "%d:%02d   ·   %d kills" % [int(secs) / 60, int(secs) % 60, player.kills], Color(1.0, 0.8, 0.4), 6.0)


func on_enemy_killed(_e) -> void:
	player.kills += 1


func on_player_death() -> void:
	Game.sfx.music_on = false
	slowmo(0.3, 0.8)
	banner("Signal Lost", "Rebooting at the plaza edge", Color(1.0, 0.3, 0.4), 2.8)


func on_player_respawn() -> void:
	# Restart the current wave: clear the field, keep your upgrades.
	for e in Game.enemies(get_tree()):
		e.queue_free()
	for b in get_tree().get_nodes_in_group("bolts"):
		b.queue_free()
	player.respawn(player.spawn)
	if wave >= 0 and not victory:
		wave -= 1
		wave_break = 3.0


# ---------------- feedback ----------------
func event(text: String) -> void:
	event_text = text
	event_frames = 60


func banner(text: String, sub: String, color: Color, seconds: float) -> void:
	banner_text = text
	banner_sub = sub
	banner_color = color
	banner_t = seconds
	banner_len = seconds


func flash(color: Color, alpha: float) -> void:
	flash_color = color
	flash_a = maxf(flash_a, alpha)


func slowmo(scale: float = 0.35, seconds: float = 0.15) -> void:
	Engine.time_scale = scale
	get_tree().create_timer(seconds, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)


## An expanding ring of light where a dive lands.
func shockwave(pos: Vector3, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.0
	t.rings = 32
	t.ring_segments = 6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0.6, 2.4, 3.0, 1.0)
	t.material = m
	mi.mesh = t
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos + Vector3(0, 0.15, 0)
	mi.scale = Vector3(0.5, 0.3, 0.5)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 0.3, radius), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(mi.queue_free)


# ---------------- controls ----------------
func _setup_input() -> void:
	_action("move_left", [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_action("move_right", [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_action("move_forward", [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_action("move_back", [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_action("look_left", [_key(KEY_LEFT), _axis(JOY_AXIS_RIGHT_X, -1.0)])
	_action("look_right", [_key(KEY_RIGHT), _axis(JOY_AXIS_RIGHT_X, 1.0)])
	_action("look_up", [_key(KEY_UP), _axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_action("look_down", [_key(KEY_DOWN), _axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_action("jump", [_key(KEY_SPACE), _joy(JOY_BUTTON_A)])
	_action("dash", [_key(KEY_SHIFT), _joy(JOY_BUTTON_B)])
	_action("crouch", [_key(KEY_CTRL), _key(KEY_C), _joy(JOY_BUTTON_LEFT_STICK)])
	_action("light", [_mouse(MOUSE_BUTTON_LEFT), _joy(JOY_BUTTON_X), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_action("heavy", [_mouse(MOUSE_BUTTON_RIGHT), _key(KEY_E), _joy(JOY_BUTTON_Y)])
	_action("block", [_key(KEY_Q), _mouse(MOUSE_BUTTON_XBUTTON1), _joy(JOY_BUTTON_LEFT_SHOULDER), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_action("lock", [_key(KEY_TAB), _mouse(MOUSE_BUTTON_MIDDLE), _joy(JOY_BUTTON_RIGHT_STICK)])
	_action("menu_1", [_key(KEY_1), _joy(JOY_BUTTON_DPAD_LEFT)])
	_action("menu_2", [_key(KEY_2), _joy(JOY_BUTTON_DPAD_UP)])
	_action("menu_3", [_key(KEY_3), _joy(JOY_BUTTON_DPAD_RIGHT)])
	_action("toggle_debug", [_key(KEY_F2)])
	_action("toggle_help", [_key(KEY_H)])
	_action("restart", [_key(KEY_F5)])


func _action(action_name: String, events: Array) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.2)
	for e in events:
		InputMap.action_add_event(action_name, e)


func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	return e


func _mouse(b: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b
	return e


func _joy(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e


func _axis(a: JoyAxis, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	return e


# ---------------- test modes ----------------
func _tap(action: String) -> void:
	Input.action_press(action)
	sc_releases.append(action)


func _hold(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _aim(dir: Vector3) -> void:
	cam.yaw = atan2(-dir.x, -dir.z)
	cam.pitch = -0.2
	cam.rotation = Vector3(cam.pitch, cam.yaw, 0)


func _mark(key: String) -> void:
	if not test_log.has(key):
		test_log[key] = sc_frame
		print("MOVETEST reached %s at frame %d" % [key, sc_frame])


## A scripted movement run that prints what the controller did. Runs headless in CI.
func _movetest_step() -> void:
	for a in sc_releases:
		Input.action_release(a)
	sc_releases.clear()
	sc_frame += 1
	var f := sc_frame
	if f == 5:
		_start_game()
	# Part 1: run at a long wall at an angle, jump into it: side wall-run, then wall-jump, dash, dive.
	if f == 10:
		player.global_position = Vector3(-20, 0.2, 14)
		_aim(Vector3(-0.6, 0, -0.8))
		_hold("move_forward", true)
	if f == 86:
		_tap("jump")
	if f == 150:
		_tap("jump")
	if f == 170:
		_tap("dash")
	if f == 200:
		_hold("move_forward", false)
		_tap("heavy")
	# Part 2: run straight at a wall: vertical run, then kick off.
	if f == 300:
		player.respawn(Vector3(-18, 0.2, 3))
		_aim(Vector3(-1, 0, 0))
		_hold("move_forward", true)
	if f == 357:
		_tap("jump")
	if f == 420:
		_hold("move_forward", false)
		_tap("jump")
	# Part 3: combat. Spawn drones, attack, then dive onto them from the rail bridge.
	if f == 520:
		player.respawn(Vector3(0, 0.2, 12))
		for i in 3:
			var e = EnemyScript.new()
			e.kind = "drone"
			e.player = player
			add_child(e)
			e.global_position = Vector3(-1.0 + i, 0.2, 9.5)
		_aim(Vector3(0, 0, -1))
	if f == 540:
		_tap("light")
	if f == 560:
		_tap("light")
	if f == 580:
		_tap("light")
	if f == 640:
		player.respawn(Vector3(0, 21.5, 2))
	if f == 660:
		_hold("move_forward", true)
		_tap("jump")
	if f == 690:
		_hold("move_forward", false)
		_tap("heavy")
	if f % 10 == 0:
		print("MOVETEST f=%d %s pos=(%.1f, %.1f, %.1f) vy=%.1f" % [f, player.state_text(), player.global_position.x, player.global_position.y, player.global_position.z, player.velocity.y])
	var mv: String = player.move_name()
	_mark(mv)
	if player.act == 1:
		_mark("ATTACK")
	if player.wall_vertical and player.move == 2:
		_mark("WALL_VERTICAL")
	if player.move == 2 and not player.wall_vertical:
		_mark("WALL_SIDE")
	if f == 800:
		print("MOVETEST summary: kills=%d reached=%s" % [player.kills, str(test_log.keys())])
		get_tree().quit()


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(showcase_dir.path_join(shot_name + ".png"))
	print("showcase: saved ", shot_name)


## A scripted sequence that saves screenshots of the key moments.
func _showcase_step() -> void:
	for a in sc_releases:
		Input.action_release(a)
	sc_releases.clear()
	sc_frame += 1
	var f := sc_frame
	match f:
		30:
			_shot("00-title")
		60:
			_start_game()
		70:
			player.global_position = Vector3(-20, 0.2, 14)
			_aim(Vector3(-0.6, 0, -0.8))
			_hold("move_forward", true)
		146:
			_tap("jump")
		176:
			_shot("01-wall-run")
		200:
			_tap("jump")
		212:
			_shot("02-wall-jump")
		225:
			_tap("dash")
		230:
			_shot("03-air-dash")
		260:
			_hold("move_forward", false)
			player.respawn(Vector3(-8, 0.2, 18))
			_aim(Vector3(0.3, 0, -1))
		270:
			_hold("move_forward", true)
			player.global_position = Vector3(-2, 0.2, 12)
			_next_wave()
		320:
			_hold("move_forward", false)
		400:
			_shot("04-wave-one")
		420:
			player.lock_target = player._best_target(30.0, -1.0, false)
			_tap("light")
		429:
			_shot("05-slash")
		440:
			_tap("light")
		455:
			_tap("light")
		470:
			# Leap from high above the swarm and dive into it.
			var c := Vector3.ZERO
			var n := 0
			for e in Game.enemies(get_tree()):
				if e.is_alive():
					c += e.global_position
					n += 1
			if n > 0:
				c /= n
			player.respawn(c + Vector3(0, 16, 9))
			player.velocity = Vector3(0, 4, -3)
			_aim(Vector3(0, 0, -1))
		480:
			cam.pitch = -0.6
			_tap("heavy")
		486:
			_shot("06-dive")
		503:
			_shot("07-dive-impact")
		640:
			player.momentum = 80.0
			_tap("light")
		650:
			_shot("08-overdrive-slash")
		700:
			for e in Game.enemies(get_tree()):
				e.queue_free()
			wave = 2
			spawn_queue.clear()
			for i in 4:
				_spawn("spitter")
			for i in 3:
				_spawn("hunter")
			_spawn("juggernaut")
		800:
			player.respawn(Vector3(-31.0 + 0.5, 6.0, 0))
			_aim(Vector3(0, 0, 1))
		820:
			_shot("09-mixed-enemies")
		900:
			_shot("10-late")
		960:
			_wave_cleared()
		1060:
			_shot("11-upgrade-draft")
		1080:
			_take_upgrade(draft[0])
		1140:
			_shot("12-after-draft")
		1200:
			print("showcase: done")
			get_tree().quit()
