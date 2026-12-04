extends CharacterBody3D
## The ronin. Movement and combat live together here, because movement IS combat:
## wall-running builds momentum, and momentum becomes damage on the ground.
## Times are in seconds unless named *_FRAMES (frames at 60 fps).

const Game = preload("res://scripts/game.gd")
const Body = preload("res://scripts/body.gd")
const TrailScript = preload("res://scripts/trail.gd")

enum M { GROUND, AIR, WALL, SLIDE, DASH, DIVE, ZIP, DEAD }
enum A { NONE, ATTACK, BLOCK, HITSTUN, EXECUTE }

# ---------------- TUNING: movement ----------------
const RUN_SPEED := 10.0
const GROUND_ACCEL := 70.0
const GROUND_DECEL := 60.0
const OVERSPEED_DECAY := 7.0     # how slowly you lose speed above run speed on the ground
const AIR_ACCEL := 22.0
const GRAVITY := 30.0
const JUMP_V := 10.5
const AIR_JUMPS := 1
const COYOTE := 0.12
const JUMP_BUFFER := 0.15
const SLIDE_FRICTION := 4.0
const WALL_MIN_SPEED := 4.5      # horizontal speed needed to catch a wall
const WALL_RUN_SPEED := 13.0     # side wall-runs accelerate toward this
const WALL_STICK := 2.5
const CLIMB_V := 12.5            # vertical wall-run speed
const CLIMB_TIME := 1.0           # about 5 m of climb on a fresh wall
const WALLJUMP_OUT := 8.5
const WALLJUMP_UP := 10.0
const DASH_SPEED := 26.0
const DASH_TIME := 0.16
const DASH_CHARGES := 1
const DIVE_SPEED := 42.0
const ZIP_SPEED := 34.0
const ZIP_RANGE := 18.0

# ---------------- TUNING: momentum ----------------
const MOMENTUM_WALL := 18.0      # per second of fresh wall-running at full speed
const WALL_STALE_TIME := 3.0     # seconds on one wall before it gives nothing
const MOMENTUM_DECAY := 5.0      # per second on the ground, out of combat

# ---------------- TUNING: sword ----------------
const PARRY_FRAMES := 10
const BUFFER_FRAMES := 10
const ATTACKS := {
	"light1": {"startup": 5, "active": 4, "recovery": 12, "dmg": 12.0, "posture": 10.0, "range": 2.6, "arc": 140.0, "lunge": 5.0, "kind": "light", "next": "light2", "dir": 1.0},
	"light2": {"startup": 5, "active": 4, "recovery": 12, "dmg": 12.0, "posture": 10.0, "range": 2.6, "arc": 140.0, "lunge": 5.0, "kind": "light", "next": "light3", "dir": -1.0},
	"light3": {"startup": 7, "active": 6, "recovery": 18, "dmg": 20.0, "posture": 18.0, "range": 3.0, "arc": 220.0, "lunge": 7.0, "kind": "finale", "next": "light1", "dir": 1.0},
	"heavy": {"startup": 13, "active": 6, "recovery": 20, "dmg": 26.0, "posture": 30.0, "range": 3.0, "arc": 170.0, "lunge": 3.0, "kind": "launcher", "next": "light1", "dir": 0.0},
	"air": {"startup": 4, "active": 5, "recovery": 10, "dmg": 14.0, "posture": 12.0, "range": 2.8, "arc": 200.0, "lunge": 0.0, "kind": "light", "next": "air", "dir": 1.0},
}
const IMPACT := {
	"light": {"stop": 3, "shake": 0.1, "punch": 0.2, "zoom": 1.5, "sound": "hit"},
	"finale": {"stop": 6, "shake": 0.22, "punch": 0.45, "zoom": 3.0, "sound": "hit_heavy"},
	"launcher": {"stop": 8, "shake": 0.3, "punch": 0.5, "zoom": 3.5, "sound": "hit_heavy"},
	"zip": {"stop": 7, "shake": 0.25, "punch": 0.6, "zoom": 5.0, "sound": "hit_heavy"},
}

var max_hp := 100.0
var hp := 100.0
var momentum := 0.0
var move: int = M.AIR
var act: int = A.NONE
var t_move := 0.0
var act_frame := 0
var atk := "light1"
var atk_hit: Array = []
var buffer := ""
var buffer_frames := 0
var jump_buffer := 0.0
var coyote := 0.0
var air_jumps := AIR_JUMPS
var dashes := DASH_CHARGES
var dash_dir := Vector3.FORWARD
var dash_carry := 0.0
var wall_n := Vector3.ZERO
var wall_along := Vector3.ZERO
var wall_speed := 0.0
var wall_vertical := false
var climb_t := 0.0
var wall_body = null
var wall_cool := {}          # collider id -> seconds before it can be caught again
var wall_used := {}          # collider id -> seconds spent on it (goes stale, recovers slowly)
var pull_away := 0.0
var fall_from := 0.0
var zip_target = null
var exec_target = null
var lock_target = null
var stun_frames := 0
var invuln := 0.0
var cam = null
var spawn := Vector3.ZERO
var fig: Dictionary
var trail
var scarf
var pre_vel := Vector3.ZERO
var flash_frames := 0
var bob := 0.0
var last_step := 1.0
var combo_count := 0
var combo_timer := 0.0
var kills := 0

# Upgrades (granted between waves)
var up := {"dashes": 0, "air_jumps": 0, "dive_radius": 1.0, "parry_reset": false, "wall_blade": false, "exec_heal": false, "slow_decay": false, "overdrive_wave": false}
var wall_blade_ready := false


func _ready() -> void:
	collision_layer = Game.PLAYER
	collision_mask = Game.WORLD | Game.ENEMY
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50)
	wall_min_slide_angle = deg_to_rad(5)
	fig = Body.ronin(self)
	trail = TrailScript.new()
	trail.color = Color(0.4, 0.95, 1.0)
	add_child(trail)
	scarf = TrailScript.new()
	scarf.color = Color(1.0, 0.2, 0.35)
	scarf.life = 0.35
	add_child(scarf)


# ======================================================================
func _physics_process(delta: float) -> void:
	if Game.mode != "play":
		_animate(delta)
		return
	_read_inputs()
	if Game.hitstop > 0:
		return
	t_move += delta
	invuln = maxf(invuln - delta, 0.0)
	jump_buffer = maxf(jump_buffer - delta, 0.0)
	coyote = maxf(coyote - delta, 0.0)
	combo_timer = maxf(combo_timer - delta, 0.0)
	if combo_timer == 0.0:
		combo_count = 0
	for k in wall_cool.keys():
		wall_cool[k] = maxf(wall_cool[k] - delta, 0.0)
	for k in wall_used.keys():
		if k != _wall_id():
			wall_used[k] = maxf(wall_used[k] - delta * 0.35, 0.0)
	if flash_frames > 0:
		flash_frames -= 1
		if flash_frames == 0:
			Body.unflash(fig)
	_validate_lock()

	var wish := _wish()
	match move:
		M.GROUND:
			_ground(delta, wish)
		M.AIR:
			_air(delta, wish)
		M.WALL:
			_wall(delta, wish)
		M.SLIDE:
			_slide(delta, wish)
		M.DASH:
			_dash(delta)
		M.DIVE:
			_dive(delta)
		M.ZIP:
			_zip(delta)
		M.DEAD:
			velocity = velocity.move_toward(Vector3.ZERO, 30.0 * delta)
			if t_move > 3.0:
				Game.main.on_player_respawn()
			_animate(delta)
			move_and_slide()
			return
	_combat(delta)

	pre_vel = velocity
	move_and_slide()
	_after_move()
	_momentum(delta)
	Game.sfx.speed_amount = clampf((_hspeed() - 8.0) / 22.0, 0.0, 1.0)
	Game.sfx.wall_amount = 1.0 if move == M.WALL else 0.0
	_animate(delta)


# ---------------- input ----------------
func _read_inputs() -> void:
	if Input.is_action_just_pressed("jump"):
		jump_buffer = JUMP_BUFFER
	for a in ["light", "heavy", "dash"]:
		if Input.is_action_just_pressed(a):
			buffer = a
			buffer_frames = BUFFER_FRAMES
	if Input.is_action_just_pressed("lock"):
		_toggle_lock()
	if Game.hitstop == 0 and buffer_frames > 0:
		buffer_frames -= 1
		if buffer_frames == 0:
			buffer = ""


func _consume() -> void:
	buffer = ""
	buffer_frames = 0


## Camera-relative horizontal input; length is the stick's push (0..1).
func _wish() -> Vector3:
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if v == Vector2.ZERO or cam == null:
		return Vector3.ZERO
	var b: Basis = cam.global_transform.basis
	var f := -b.z
	f.y = 0.0
	f = f.normalized()
	var r := b.x
	r.y = 0.0
	r = r.normalized()
	return r * v.x - f * v.y


func _cam_forward() -> Vector3:
	if cam == null:
		return _fwd()
	var f: Vector3 = -cam.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


# ---------------- movement modes ----------------
func _enter(m: int) -> void:
	move = m
	t_move = 0.0


func _ground(delta: float, wish: Vector3) -> void:
	var h := _h()
	var target := wish * RUN_SPEED
	if act == A.ATTACK or act == A.EXECUTE:
		target = Vector3.ZERO
	elif act == A.BLOCK:
		target = wish * 3.0
	if h.length() > RUN_SPEED + 0.5 and wish.length() > 0.3 and act == A.NONE:
		# Above run speed with the stick held: keep momentum, steer, bleed speed slowly.
		var spd := maxf(h.length() - OVERSPEED_DECAY * delta, RUN_SPEED)
		h = h.normalized().slerp(wish.normalized(), clampf(6.0 * delta, 0.0, 1.0)) * spd
	else:
		var rate := GROUND_ACCEL if target.length() > h.length() else GROUND_DECEL
		h = h.move_toward(target, rate * delta)
	_set_h(h)
	if act == A.NONE or act == A.BLOCK:
		_face(lock_target.global_position - global_position if lock_target != null else wish, delta)
	if jump_buffer > 0.0 and act != A.EXECUTE:
		_jump(JUMP_V)
		return
	if Input.is_action_just_pressed("crouch") and h.length() > 6.0 and act == A.NONE:
		_enter(M.SLIDE)
		Game.play("dash", -10.0, 0.05, 0.6)
		Game.fx.dust_ring(global_position, 0.8, 6, Color(0.6, 0.6, 0.7))


func _air(delta: float, wish: Vector3) -> void:
	velocity.y -= GRAVITY * delta
	velocity.y = maxf(velocity.y, -45.0)
	var h := _h()
	if wish.length() > 0.1:
		# Air control steers without slowing you down: momentum is kept.
		var keep := maxf(h.length(), RUN_SPEED * 0.8)
		h += wish * AIR_ACCEL * delta
		if h.length() > keep:
			h = h.normalized() * keep
	_set_h(h)
	if lock_target != null and act != A.NONE:
		_face(lock_target.global_position - global_position, delta)
	elif h.length() > 1.0:
		_face(h, delta)
	if jump_buffer > 0.0:
		if coyote > 0.0:
			_jump(JUMP_V)
		elif air_jumps > 0:
			air_jumps -= 1
			# Mid-air jump also redirects momentum toward the stick.
			var dir := wish.normalized() if wish.length() > 0.2 else h.normalized()
			_set_h(dir * maxf(h.length(), RUN_SPEED * 0.8))
			_jump(JUMP_V * 0.92)
			Game.fx.motes(global_position, Color(0.4, 0.95, 1.0), 10, 0.5, 0.3)


func _jump(v: float) -> void:
	velocity.y = v
	jump_buffer = 0.0
	coyote = 0.0
	fall_from = global_position.y
	if move == M.SLIDE:
		_set_h(_h() * 1.08)   # slide-jumps carry a little extra speed
	_enter(M.AIR)
	Game.play("jump", -8.0)


func _slide(delta: float, _wish: Vector3) -> void:
	var h := _h()
	h = h.move_toward(Vector3.ZERO, SLIDE_FRICTION * delta)
	_set_h(h)
	if jump_buffer > 0.0:
		_jump(JUMP_V)
		return
	if not Input.is_action_pressed("crouch") or h.length() < 4.0:
		_enter(M.GROUND)


func _start_dash(wish: Vector3) -> void:
	var dir := wish.normalized() if wish.length() > 0.2 else _cam_forward()
	dash_dir = dir
	dash_carry = maxf(_hspeed(), RUN_SPEED)
	if move != M.GROUND and move != M.SLIDE:
		dashes -= 1
	invuln = 0.2
	_enter(M.DASH)
	Game.play("dash", -4.0)
	Game.fx.motes(global_position + Vector3(0, 1, 0), Color(0.4, 0.95, 1.0), 14, 0.5, 0.4)


func _dash(_delta: float) -> void:
	velocity = dash_dir * DASH_SPEED
	velocity.y = 0.0
	_face(dash_dir, 1.0)
	if t_move >= DASH_TIME:
		_set_h(dash_dir * maxf(dash_carry, 15.0))
		velocity.y = 1.5
		_enter(M.GROUND if is_on_floor() else M.AIR)


func _start_dive() -> void:
	# Plunge toward the lock target, or the nearest enemy roughly below and ahead.
	var tgt = lock_target
	if tgt == null:
		tgt = _best_target(28.0, 0.35, true)
	var dir := Vector3.DOWN
	if tgt != null:
		dir = (tgt.global_position - global_position).normalized()
		if dir.y > -0.25:
			dir.y = -0.25
			dir = dir.normalized()
	else:
		dir = (_fwd() * 0.35 + Vector3.DOWN).normalized()
	velocity = dir * DIVE_SPEED
	_enter(M.DIVE)
	act = A.NONE
	Game.play("dive_start", -2.0)
	Game.zoom = 4.0


func _dive(_delta: float) -> void:
	velocity = velocity.normalized() * DIVE_SPEED
	if t_move > 2.5:
		_enter(M.AIR)


func _land_dive() -> void:
	var height := maxf(fall_from - global_position.y, 0.0)
	var power := 1.0 + height / 12.0 + momentum / 60.0
	var radius := minf((3.5 + height * 0.12 + momentum * 0.04) * float(up.dive_radius), 14.0)
	var dmg := 18.0 * power
	var hit := 0
	for e in Game.enemies(get_tree()):
		if not e.is_alive():
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d <= radius:
			var away: Vector3 = e.global_position - global_position
			away.y = 0.0
			e.take_hit(self, dmg * (1.0 - 0.4 * d / radius) * _dmg_mult(), 30.0 * power, "dive", away.normalized() * (10.0 - d * 0.4) + Vector3.UP * (7.0 + power * 2.0))
			hit += 1
	momentum *= 0.5
	Game.hitstop = 6 if hit > 0 else 3
	Game.shake = minf(0.4 + power * 0.15, 1.0)
	Game.punch(Vector3.DOWN, 0.6, 6.0)
	Game.rumble(0.8, 1.0, 0.35)
	Game.play("dive", 2.0, 0.05)
	Game.fx.dust_ring(global_position, radius * 0.6, 40, Color(0.7, 0.7, 0.8))
	Game.fx.spark(global_position + Vector3(0, 0.3, 0), Color(0.4, 0.95, 1.0), 40, 1.6)
	Game.main.shockwave(global_position, radius)
	_enter(M.GROUND)
	act = A.HITSTUN
	stun_frames = 8   # brief landing recovery


func _start_zip(tgt) -> void:
	zip_target = tgt
	_enter(M.ZIP)
	invuln = 0.25
	Game.play("zip", -2.0)


func _zip(_delta: float) -> void:
	if zip_target == null or not is_instance_valid(zip_target) or not zip_target.is_alive():
		_enter(M.AIR)
		return
	var to: Vector3 = zip_target.global_position + Vector3(0, 1.0, 0) - (global_position + Vector3(0, 1.0, 0))
	_face(to, 1.0)
	if to.length() < 1.6 or t_move > 0.6:
		var imp: Dictionary = IMPACT["zip"]
		zip_target.take_hit(self, 20.0 * _dmg_mult(), 16.0, "zip", to.normalized() * 4.0 + Vector3.UP * 5.0)
		_impact(imp, zip_target.global_position + Vector3(0, 1.1, 0), true)
		_count_combo()
		velocity = -to.normalized() * 4.0 + Vector3.UP * 8.0
		dashes = maxi(dashes, 1)
		_enter(M.AIR)
		return
	velocity = to.normalized() * ZIP_SPEED


# ---------------- walls ----------------
func _wall_id() -> int:
	return wall_body.get_instance_id() if wall_body != null and is_instance_valid(wall_body) else 0


func _after_move() -> void:
	if is_on_floor():
		if move == M.DIVE:
			_land_dive()
		elif move == M.AIR or move == M.WALL:
			var fall := fall_from - global_position.y
			if fall > 3.0 or pre_vel.y < -12.0:
				Game.play("land", -6.0)
				Game.fx.dust_ring(global_position, 0.7, 6, Color(0.6, 0.6, 0.7))
			_enter(M.GROUND)
		coyote = COYOTE
		air_jumps = AIR_JUMPS + int(up.air_jumps)
		dashes = DASH_CHARGES + int(up.dashes)
		fall_from = global_position.y
		return
	if move == M.GROUND or move == M.SLIDE:
		_enter(M.AIR)
		fall_from = global_position.y
	if move == M.AIR and act != A.EXECUTE:
		fall_from = maxf(fall_from, global_position.y)
		for i in get_slide_collision_count():
			var c := get_slide_collision(i)
			var n := c.get_normal()
			if absf(n.y) > 0.35:
				continue
			var col = c.get_collider()
			if col == null or not (col is StaticBody3D):
				continue
			var hs := Vector3(pre_vel.x, 0, pre_vel.z)
			if hs.length() < WALL_MIN_SPEED and pre_vel.y < 2.0:
				continue
			if wall_cool.get(col.get_instance_id(), 0.0) > 0.0:
				continue
			_start_wall(Vector3(n.x, 0, n.z).normalized(), col, hs)
			break


func _start_wall(n: Vector3, col, hs: Vector3) -> void:
	if wall_body == null or not is_instance_valid(wall_body) or wall_body != col:
		wall_used[col.get_instance_id()] = wall_used.get(col.get_instance_id(), 0.0)
	wall_body = col
	wall_n = n
	var into := hs.normalized().dot(-n) if hs.length() > 0.1 else 1.0
	wall_vertical = into > 0.8
	if wall_vertical:
		# A stale wall gives a shorter climb, so chained climbs can't scale forever.
		var fresh := 1.0 - clampf(float(wall_used.get(col.get_instance_id(), 0.0)) / WALL_STALE_TIME, 0.0, 1.0)
		climb_t = CLIMB_TIME * maxf(fresh, 0.2)
		wall_along = Vector3.ZERO
		wall_speed = 0.0
		velocity = Vector3.UP * CLIMB_V
	else:
		wall_along = (hs - n * hs.dot(n)).normalized()
		wall_speed = maxf(hs.length(), 9.0)
		velocity.y = maxf(velocity.y, 1.5)
	air_jumps = AIR_JUMPS + int(up.air_jumps)
	dashes = DASH_CHARGES + int(up.dashes)
	pull_away = 0.0
	_enter(M.WALL)
	if up.wall_blade:
		wall_blade_ready = true
	Game.play("land", -14.0, 0.1, 1.6)


func _wall(delta: float, wish: Vector3) -> void:
	var id := _wall_id()
	wall_used[id] = wall_used.get(id, 0.0) + delta
	if wall_vertical:
		climb_t -= delta
		var k := clampf(climb_t / CLIMB_TIME, 0.0, 1.0)
		velocity = Vector3.UP * lerpf(-4.0, CLIMB_V, k) - wall_n * WALL_STICK
		_face(-wall_n, 1.0)
		# Push sideways along the wall to turn a climb into a side run.
		var side := wish - wall_n * wish.dot(wall_n)
		if side.length() > 0.6 and climb_t > 0.0:
			wall_vertical = false
			wall_along = side.normalized()
			wall_speed = 9.0
		elif climb_t < -0.7:
			_detach(3.0)
			return
	else:
		wall_speed = move_toward(wall_speed, maxf(WALL_RUN_SPEED, wall_speed - 2.0 * delta), 6.0 * delta)
		# Gravity creeps in the longer you stay: no timer, you just start to sink.
		var g := 1.5 + maxf(t_move - 1.4, 0.0) * 9.0
		velocity.y = maxf(velocity.y - g * delta, -9.0)
		var h := wall_along * wall_speed - wall_n * WALL_STICK
		velocity.x = h.x
		velocity.z = h.z
		_face(wall_along, 1.0)
	# Leaving: jump off, drop with crouch, or hold away from the wall.
	if jump_buffer > 0.0:
		_wall_jump(wish)
		return
	if Input.is_action_just_pressed("crouch"):
		_detach(2.0)
		return
	if wish.dot(wall_n) > 0.6:
		pull_away += delta
		if pull_away > 0.15:
			_detach(4.0)
			return
	else:
		pull_away = 0.0
	if not _wall_probe():
		if not wall_vertical and _corner_wrap():
			return
		_detach(0.0)


func _wall_probe() -> bool:
	var space := get_world_3d().direct_space_state
	for hgt in [0.6, 1.3]:
		var from := global_position + Vector3(0, hgt, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from - wall_n * 0.9, Game.WORLD)
		if not space.intersect_ray(q).is_empty():
			return true
	return false


## Running off the end of a wall at an outside corner: swing round onto the next face.
func _corner_wrap() -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 1.0, 0) + wall_along * 0.9 - wall_n * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from - wall_along * 1.6, Game.WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	var nn: Vector3 = hit.normal
	nn.y = 0.0
	if nn.length() < 0.5 or absf(nn.normalized().dot(wall_n)) > 0.3:
		return false
	var old_n := wall_n
	wall_n = nn.normalized()
	wall_along = -old_n
	global_position = Vector3(hit.position.x, global_position.y, hit.position.z) + wall_n * 0.45
	wall_body = hit.collider
	momentum = minf(momentum + 4.0, 100.0)   # corners reward clean lines
	return true


func _wall_jump(wish: Vector3) -> void:
	var out := wall_n * WALLJUMP_OUT
	var carry := wall_along * wall_speed * 0.9
	if wall_vertical:
		# Kick back off a climb toward the stick (or straight back).
		var dir := wish.normalized() if wish.length() > 0.3 and wish.dot(wall_n) > -0.2 else wall_n
		carry = dir * 6.0
	velocity = out + carry + Vector3.UP * WALLJUMP_UP
	jump_buffer = 0.0
	var id := _wall_id()
	wall_cool[id] = 0.35
	var fresh := 1.0 - clampf(float(wall_used.get(id, 0.0)) / WALL_STALE_TIME, 0.0, 1.0)
	momentum = minf(momentum + 10.0 * fresh + 2.0, 100.0)
	fall_from = global_position.y
	_enter(M.AIR)
	Game.play("walljump", -4.0)
	Game.fx.spark(global_position + Vector3(0, 1, 0) - wall_n * 0.3, Color(0.4, 0.95, 1.0), 10, 0.6)


func _detach(push: float) -> void:
	velocity += wall_n * push
	wall_cool[_wall_id()] = 0.3
	fall_from = global_position.y
	_enter(M.AIR)


# ---------------- momentum ----------------
func _momentum(delta: float) -> void:
	match move:
		M.WALL:
			var fresh := 1.0 - clampf(float(wall_used.get(_wall_id(), 0.0)) / WALL_STALE_TIME, 0.0, 1.0)
			momentum += MOMENTUM_WALL * delta * fresh * clampf(_hspeed() / 12.0 + (0.6 if wall_vertical else 0.0), 0.3, 1.4)
		M.AIR, M.DASH:
			if _hspeed() > 14.0:
				momentum += 2.0 * delta
		M.GROUND, M.SLIDE:
			var near := _enemy_near(14.0)
			var decay := MOMENTUM_DECAY * (1.0 if not near else 0.4) * (0.5 if up.slow_decay else 1.0)
			momentum -= decay * delta
	momentum = clampf(momentum, 0.0, 100.0)


func _dmg_mult() -> float:
	return 1.0 + momentum / 120.0


func tier() -> int:
	if momentum >= 67.0:
		return 3
	if momentum >= 34.0:
		return 2
	return 1 if momentum > 5.0 else 0


# ---------------- combat ----------------
func _combat(delta: float) -> void:
	match act:
		A.NONE:
			_try_buffer()
			if act == A.NONE and Input.is_action_pressed("block") and (move == M.GROUND or move == M.AIR):
				act = A.BLOCK
				act_frame = 0
		A.ATTACK:
			_attack_step(delta)
		A.BLOCK:
			act_frame += 1
			if not Input.is_action_pressed("block"):
				act = A.NONE
			else:
				_try_buffer()
		A.HITSTUN:
			stun_frames -= 1
			if stun_frames <= 0:
				act = A.NONE
		A.EXECUTE:
			_execute_step()


func _try_buffer() -> void:
	if buffer == "":
		return
	var wish := _wish()
	match buffer:
		"dash":
			if move == M.DIVE or move == M.ZIP or move == M.DASH:
				return
			if move == M.GROUND or move == M.SLIDE or dashes > 0:
				_consume()
				act = A.NONE
				_start_dash(wish)
		"light":
			if move == M.DIVE or move == M.ZIP or move == M.DASH:
				return
			var ex = _execute_target()
			if ex != null:
				_consume()
				_start_execute(ex)
				return
			if move == M.AIR or move == M.WALL:
				var tgt = lock_target if lock_target != null else _best_target(ZIP_RANGE, 0.55, false)
				if tgt != null and global_position.distance_to(tgt.global_position) > 3.0:
					_consume()
					act = A.NONE
					_start_zip(tgt)
					return
				if move == M.WALL:
					return
				_consume()
				_start_attack("air")
				return
			_consume()
			_start_attack(atk if act == A.ATTACK else "light1")
		"heavy":
			if move == M.AIR or move == M.WALL:
				if move == M.DIVE or global_position.y < 2.0:
					return
				_consume()
				_start_dive()
				return
			if move == M.GROUND or move == M.SLIDE:
				_consume()
				_start_attack("heavy")


func _start_attack(key: String) -> void:
	atk = key
	atk_hit.clear()
	act = A.ATTACK
	act_frame = 0
	if move == M.SLIDE:
		_enter(M.GROUND)
	if key == "air":
		velocity.y = maxf(velocity.y, 2.5)   # a little hang time for aerial strings


func _attack_step(delta: float) -> void:
	act_frame += 1
	var a: Dictionary = ATTACKS[atk]
	var s: int = a.startup
	var ac: int = a.active
	var rc: int = a.recovery
	if act_frame == s - 1:
		Game.play("swing_heavy" if a.kind != "light" else "swing", -5.0)
	if move == M.GROUND:
		if act_frame <= s:
			var tgt = lock_target if lock_target != null else _best_target(5.0, 0.2, false)
			if tgt != null:
				_face(tgt.global_position - global_position, delta * 0.8)
			else:
				_face(_wish(), delta * 0.8)
			_set_h(_fwd() * float(a.lunge))
		elif act_frame <= s + ac:
			_set_h(_fwd() * float(a.lunge) * 0.6)
		else:
			_set_h(_h().move_toward(Vector3.ZERO, GROUND_DECEL * delta))
	if act_frame > s and act_frame <= s + ac:
		_do_hits(a)
	if act_frame > s + ac:
		if buffer == "dash":
			act = A.NONE
			_try_buffer()
			return
		if act_frame >= s + ac + 3 and buffer == "light":
			_consume()
			var nxt: String = a.next
			if move == M.AIR or move == M.WALL:
				nxt = "air"
			_start_attack(nxt)
			return
		if act_frame >= s + ac + 3 and buffer == "heavy" and move == M.GROUND:
			_consume()
			_start_attack("heavy")
			return
	if act_frame >= s + ac + rc:
		act = A.NONE


func _do_hits(a: Dictionary) -> void:
	var any := false
	for e in Game.enemies(get_tree()):
		if atk_hit.has(e) or not e.is_alive():
			continue
		var reach: float = float(a.range) + float(e.radius) - 0.4
		if not _in_arc(e.global_position, reach, float(a.arc)):
			continue
		if absf(e.global_position.y - global_position.y) > 2.5:
			continue
		atk_hit.append(e)
		var mult := _dmg_mult()
		if wall_blade_ready:
			mult *= 1.5
		var knock := _fwd() * (6.0 if a.kind == "finale" else 2.5)
		if a.kind == "launcher":
			knock = _fwd() * 1.5 + Vector3.UP * 11.0
		var res: String = e.take_hit(self, float(a.dmg) * mult, float(a.posture), String(a.kind), knock)
		if res == "none":
			continue
		any = true
		_impact(IMPACT[a.kind], e.global_position + Vector3(0, 1.1 * float(e.size_scale), 0), a.kind != "light")
		_count_combo()
		momentum = minf(momentum + 1.5, 100.0)
	if any:
		wall_blade_ready = false


func _impact(imp: Dictionary, pos: Vector3, heavy: bool) -> void:
	Game.hitstop = maxi(Game.hitstop, int(imp.stop))
	Game.shake = maxf(Game.shake, float(imp.shake))
	Game.punch(_fwd(), float(imp.punch), float(imp.zoom))
	Game.rumble(0.3 if not heavy else 0.6, 0.2 if not heavy else 0.7, 0.12)
	Game.play(String(imp.sound), -1.0 if not heavy else 1.0)
	Game.fx.spark(pos, Color(0.45, 0.95, 1.0), 18 if heavy else 10, 1.3 if heavy else 1.0)
	Game.fx.slash(pos, _fwd(), Color(0.5, 0.95, 1.0), 2.8 if heavy else 1.8)
	if momentum >= 67.0:
		Game.fx.motes(pos, Color(1.0, 0.3, 0.6), 10, 0.8, 0.3)


func _count_combo() -> void:
	combo_count += 1
	combo_timer = 2.2


func _execute_target():
	for e in Game.enemies(get_tree()):
		if e.is_broken() and global_position.distance_to(e.global_position) < 2.6 + float(e.radius):
			return e
	return null


func _start_execute(e) -> void:
	exec_target = e
	e.begin_execute()
	act = A.EXECUTE
	act_frame = 0
	var to: Vector3 = e.global_position - global_position
	_face(to, 1.0)
	invuln = 0.8
	Game.zoom = 8.0
	Game.play("swing_heavy", 0.0)


func _execute_step() -> void:
	act_frame += 1
	if move == M.GROUND:
		_set_h(_fwd() * (3.0 if act_frame < 10 else 0.0))
	if act_frame == 12 and exec_target != null and is_instance_valid(exec_target):
		var p: Vector3 = exec_target.global_position + Vector3(0, 1.2 * float(exec_target.size_scale), 0)
		exec_target.execute(90.0 * _dmg_mult())
		Game.hitstop = 14
		Game.shake = 0.55
		Game.punch(_fwd(), 1.2, 10.0)
		Game.rumble(1.0, 1.0, 0.4)
		Game.play("execute", 3.0, 0.0)
		Game.fx.spark(p, Color(0.5, 1.0, 1.0), 50, 1.6)
		Game.fx.slash(p, _fwd(), Color(0.7, 1.0, 1.0), 4.2)
		Game.main.flash(Color(0.6, 0.95, 1.0), 0.22)
		Game.main.slowmo(0.3, 0.3)
		# Executions recharge traversal and feed momentum.
		momentum = minf(momentum + 15.0, 100.0)
		dashes = DASH_CHARGES + int(up.dashes)
		air_jumps = AIR_JUMPS + int(up.air_jumps)
		if up.exec_heal:
			hp = minf(hp + 15.0, max_hp)
		_count_combo()
	if act_frame >= 34:
		act = A.NONE


## Called by enemies and bolts. Returns "none", "dodged", "parry", "block" or "hit".
func take_hit(attacker, dmg: float, perilous: bool) -> String:
	if move == M.DEAD or Game.mode != "play":
		return "none"
	if invuln > 0.0 or move == M.DASH or move == M.ZIP:
		return "dodged"
	var to: Vector3 = attacker.global_position - global_position
	to.y = 0.0
	var facing := to.length() < 0.1 or _fwd().angle_to(to.normalized()) < deg_to_rad(110.0)
	if act == A.BLOCK and facing and not perilous:
		if act_frame <= PARRY_FRAMES:
			if attacker.has_method("on_parried"):
				attacker.on_parried(self)
			Game.hitstop = 8
			Game.shake = 0.15
			Game.punch(to, 0.3, 2.5)
			Game.rumble(0.3, 0.6, 0.15)
			Game.play("parry", 1.0, 0.05)
			var spot := global_position + Vector3(0, 1.2, 0) + to.normalized() * 0.6
			Game.fx.spark(spot, Color(0.6, 1.0, 1.0), 32, 1.4)
			Game.fx.slash(spot, to.cross(Vector3.UP), Color(0.8, 1.0, 1.0), 2.0)
			Game.main.event("Parry")
			momentum = minf(momentum + 6.0, 100.0)
			if up.parry_reset:
				dashes = DASH_CHARGES + int(up.dashes)
				momentum = minf(momentum + 14.0, 100.0)
			return "parry"
		Game.hitstop = 3
		Game.play("block", -3.0)
		Game.fx.spark(global_position + Vector3(0, 1.2, 0) + to.normalized() * 0.5, Color(0.9, 0.95, 1.0), 8)
		hp -= dmg * 0.15
		_set_h(-to.normalized() * 3.0)
		return "block"
	hp -= dmg
	Game.hitstop = 5
	Game.shake = 0.35
	Game.punch(-to, 0.6, 0.0)
	Game.rumble(0.8, 0.7, 0.25)
	Game.play("hurt", 0.0)
	Game.fx.spark(global_position + Vector3(0, 1.2, 0), Color(1.0, 0.3, 0.25), 14)
	Game.main.flash(Color(0.9, 0.1, 0.15), 0.18)
	Body.flash(fig, Color(1.0, 0.2, 0.2))
	flash_frames = 4
	momentum = maxf(momentum - 10.0, 0.0)
	combo_count = 0
	if hp <= 0.0:
		_die()
		return "hit"
	if move == M.WALL:
		_detach(4.0)
	if move == M.GROUND:
		_set_h(-to.normalized() * 5.0)
	act = A.HITSTUN
	stun_frames = 14
	return "hit"


func _die() -> void:
	hp = 0.0
	lock_target = null
	act = A.NONE
	_enter(M.DEAD)
	Game.fx.dissolve(global_position, 1.8, Color(0.4, 0.95, 1.0), 60)
	Game.play("death", 0.0, 0.0)
	Game.main.on_player_death()


func respawn(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	hp = max_hp
	momentum = 0.0
	act = A.NONE
	_enter(M.AIR)


func is_alive() -> bool:
	return move != M.DEAD


func is_airborne() -> bool:
	return move == M.AIR or move == M.WALL or move == M.DASH or move == M.DIVE or move == M.ZIP


# ---------------- targeting ----------------
func _best_target(max_d: float, min_dot: float, below: bool):
	var best = null
	var best_score := -1.0
	var look := _cam_forward()
	if cam != null:
		look = -cam.global_transform.basis.z
	for e in Game.enemies(get_tree()):
		if not e.is_alive():
			continue
		var to: Vector3 = e.global_position + Vector3(0, 1, 0) - (global_position + Vector3(0, 1, 0))
		var d := to.length()
		if d > max_d or d < 0.5:
			continue
		var flat := Vector3(to.x, 0, to.z).normalized()
		var dotv := flat.dot(Vector3(look.x, 0, look.z).normalized())
		if dotv < min_dot:
			continue
		if below and to.y > 0.5:
			continue
		var score := dotv * 2.0 - d / max_d
		if score > best_score:
			best_score = score
			best = e
	return best


func _toggle_lock() -> void:
	if lock_target != null:
		lock_target = null
		return
	lock_target = _best_target(30.0, 0.0, false)


func _validate_lock() -> void:
	if lock_target == null:
		return
	if not is_instance_valid(lock_target) or not lock_target.is_alive() or global_position.distance_to(lock_target.global_position) > 40.0:
		lock_target = null


func _enemy_near(d: float) -> bool:
	for e in Game.enemies(get_tree()):
		if e.is_alive() and global_position.distance_to(e.global_position) < d:
			return true
	return false


# ---------------- helpers ----------------
func _h() -> Vector3:
	return Vector3(velocity.x, 0.0, velocity.z)


func _hspeed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _set_h(v: Vector3) -> void:
	velocity.x = v.x
	velocity.z = v.z


func _fwd() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


func _face(dir: Vector3, delta_or_snap: float) -> void:
	dir.y = 0.0
	if dir.length() < 0.05:
		return
	var tgt := atan2(-dir.x, -dir.z)
	if delta_or_snap >= 1.0:
		rotation.y = tgt
	else:
		rotation.y = lerp_angle(rotation.y, tgt, clampf(20.0 * delta_or_snap, 0.0, 1.0))


func _in_arc(p: Vector3, reach: float, arc: float) -> bool:
	var to := p - global_position
	to.y = 0.0
	var d := to.length()
	if d > reach + 0.4:
		return false
	if d < 0.7:
		return true
	return rad_to_deg(_fwd().angle_to(to / d)) <= arc * 0.5


func move_name() -> String:
	return M.keys()[move]


func state_text() -> String:
	var m: String = M.keys()[move]
	var a: String = A.keys()[act]
	return "%s / %s   speed %.1f   momentum %d" % [m.to_lower(), a.to_lower(), _hspeed(), int(momentum)]


# ---------------- procedural animation ----------------
func _sword_pose() -> Vector2:
	var sx := -0.6
	var sy := -0.3
	if act == A.ATTACK:
		var a: Dictionary = ATTACKS[atk]
		var s: int = a.startup
		var ac: int = a.active
		var rc: int = a.recovery
		var side: float = a.dir
		if a.kind == "launcher":
			if act_frame <= s:
				sx = lerpf(-0.6, -1.4, float(act_frame) / s)
			elif act_frame <= s + ac:
				sx = lerpf(-1.4, 2.4, float(act_frame - s) / ac)
			else:
				sx = lerpf(2.4, -0.6, minf(float(act_frame - s - ac) / rc, 1.0))
			sy = 0.0
		else:
			var wide := 2.0 if a.kind == "finale" else 1.7
			if act_frame <= s:
				sy = lerpf(-0.3, -wide * side, float(act_frame) / s)
				sx = 0.05
			elif act_frame <= s + ac:
				sy = lerpf(-wide * side, wide * side, float(act_frame - s) / ac)
				sx = 0.05
			else:
				sy = lerpf(wide * side, -0.3, minf(float(act_frame - s - ac) / rc, 1.0))
	elif act == A.BLOCK:
		sx = 0.9
		sy = 1.0
	elif act == A.EXECUTE:
		sx = 2.2 if act_frame < 10 else -0.4
		sy = 0.0
	elif move == M.DIVE:
		sx = -1.6
		sy = 0.0
	elif move == M.ZIP:
		sx = 0.0
		sy = 0.3
	elif move == M.WALL:
		sx = -0.9
		sy = -0.9
	return Vector2(sx, sy)


var prev_sword := Vector2.ZERO


func _animate(delta: float) -> void:
	var roll: Node3D = fig.roll
	var body: Node3D = fig.body
	var sword: Node3D = fig.sword
	var leg_l: Node3D = fig.leg_l
	var leg_r: Node3D = fig.leg_r
	roll.rotation = Vector3.ZERO
	roll.position = Vector3(0, 0.9, 0)
	body.rotation = Vector3.ZERO
	body.position = Vector3(0, 0.9, 0)
	leg_l.rotation = Vector3.ZERO
	leg_r.rotation = Vector3.ZERO
	var sp := _hspeed()
	match move:
		M.GROUND:
			var k := minf(sp / RUN_SPEED, 1.6)
			bob += sp * delta * 1.9
			body.position.y = 0.9 + absf(sin(bob)) * 0.07 * minf(k, 1.0)
			body.rotation.x = -0.22 * k
			leg_l.rotation.x = sin(bob) * 0.9 * minf(k, 1.0)
			leg_r.rotation.x = -sin(bob) * 0.9 * minf(k, 1.0)
			var sgn := signf(sin(bob))
			if sp > 1.0 and sgn != last_step:
				Game.play("step", -16.0 + 4.0 * minf(k, 1.0), 0.2)
			last_step = sgn
		M.SLIDE:
			roll.position.y = 0.45
			body.rotation.x = 0.5
			leg_l.rotation.x = -1.4
			leg_r.rotation.x = -1.1
		M.AIR:
			body.rotation.x = -0.15
			leg_l.rotation.x = -0.6
			leg_r.rotation.x = 0.3
			if velocity.y > 4.0 and air_jumps < AIR_JUMPS + int(up.air_jumps) and t_move < 0.35:
				roll.rotation.x = -TAU * t_move / 0.35   # flip on the double jump
		M.WALL:
			bob += maxf(wall_speed, 6.0) * delta * 2.0
			leg_l.rotation.x = sin(bob) * 1.0
			leg_r.rotation.x = -sin(bob) * 1.0
			if wall_vertical:
				body.rotation.x = 0.3
			else:
				# Lean off the wall: the body tilts away, feet on the surface.
				var side := wall_n.dot(global_transform.basis.x)
				roll.rotation.z = -0.55 * signf(side)
				body.rotation.x = -0.25
		M.DASH:
			body.rotation.x = -0.6
			leg_l.rotation.x = 0.9
			leg_r.rotation.x = -0.5
		M.DIVE:
			roll.rotation.x = -1.0
			leg_l.rotation.x = 0.4
			leg_r.rotation.x = 0.6
		M.ZIP:
			body.rotation.x = -0.8
			leg_l.rotation.x = 1.0
		M.DEAD:
			roll.visible = false
	roll.visible = move != M.DEAD
	if act == A.HITSTUN:
		body.rotation.x = 0.4
	elif act == A.ATTACK:
		var a: Dictionary = ATTACKS[atk]
		body.rotation.y = _sword_pose().y * 0.3
		if a.kind == "launcher":
			body.rotation.x = 0.25 if act_frame < int(a.startup) else -0.3
	# Armour circuitry burns brighter with momentum.
	var cyan: StandardMaterial3D = fig.cyan
	cyan.emission_energy_multiplier = 2.0 + momentum / 18.0
	var blade: StandardMaterial3D = fig.blade
	blade.emission_energy_multiplier = 4.0 + momentum / 14.0 + (4.0 if wall_blade_ready else 0.0)
	# Sword with sub-stepped trail, and a scarf ribbon whenever you move fast.
	var pose := _sword_pose()
	var swinging := act == A.ATTACK or act == A.EXECUTE or move == M.ZIP
	if swinging and Game.hitstop == 0:
		trail.color = Color(1.0, 0.3, 0.6) if momentum >= 67.0 else Color(0.4, 0.95, 1.0)
		for k2 in 4:
			var p := prev_sword.lerp(pose, float(k2 + 1) / 4.0)
			sword.rotation = Vector3(p.x, p.y, 0.0)
			var pts := Body.blade_points(fig)
			trail.add(pts[0], pts[1])
	sword.rotation = Vector3(pose.x, pose.y, 0.0)
	prev_sword = pose
	if (sp > 12.0 or move == M.WALL or move == M.DASH or move == M.DIVE) and Game.hitstop == 0:
		var nb := global_position + Vector3(0, 1.55, 0) + _fwd() * 0.2
		scarf.add(nb, nb + Vector3(0, -0.12, 0) - _fwd() * 0.1)
