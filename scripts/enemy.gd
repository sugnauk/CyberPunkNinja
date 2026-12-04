extends CharacterBody3D
## Synthetic enemies.
##  drone      - swarms on the ground; weak alone, dangerous in numbers.
##  hunter     - fast; leaps to intercept the player mid-air and on walls.
##  spitter    - keeps its distance and fires plasma bolts, especially at wall-runners.
##  juggernaut - armoured; shrugs off damage until its posture breaks. Parry it.
## Gold flash = normal attack. Red flash + ring = perilous: dodge, don't block.

const Game = preload("res://scripts/game.gd")
const Body = preload("res://scripts/body.gd")
const BoltScript = preload("res://scripts/bolt.gd")

enum S { CHASE, WINDUP, ACTIVE, RECOVER, STAGGER, AIRBORNE, LEAP, BROKEN, EXECUTED, DEAD }

const STATS := {
	"drone": {"hp": 34.0, "posture": 40.0, "speed": 6.0, "radius": 0.4, "scale": 1.0, "reward": 1},
	"hunter": {"hp": 60.0, "posture": 60.0, "speed": 9.0, "radius": 0.45, "scale": 1.0, "reward": 2},
	"spitter": {"hp": 44.0, "posture": 50.0, "speed": 4.5, "radius": 0.45, "scale": 1.1, "reward": 2},
	"juggernaut": {"hp": 380.0, "posture": 160.0, "speed": 3.2, "radius": 0.9, "scale": 1.9, "reward": 6},
}
const MOVES := {
	"swipe": {"windup": 24, "active": 4, "recover": 26, "dmg": 8.0, "range": 1.9, "arc": 100.0, "lunge": 4.0, "perilous": false},
	"lunge": {"windup": 20, "active": 8, "recover": 30, "dmg": 13.0, "range": 2.2, "arc": 70.0, "lunge": 15.0, "perilous": false},
	"spit": {"windup": 32, "active": 1, "recover": 40, "dmg": 10.0, "range": 0.0, "arc": 0.0, "lunge": 0.0, "perilous": false},
	"smash": {"windup": 36, "active": 6, "recover": 34, "dmg": 22.0, "range": 3.2, "arc": 150.0, "lunge": 3.0, "perilous": false},
	"stomp": {"windup": 46, "active": 4, "recover": 46, "dmg": 26.0, "range": 4.5, "arc": 360.0, "lunge": 0.0, "perilous": true},
}

var kind := "drone"
var player = null
var max_hp := 34.0
var hp := 34.0
var max_posture := 40.0
var posture := 0.0
var posture_delay := 0
var speed := 6.0
var radius := 0.4
var size_scale := 1.0
var reward := 1
var state: int = S.CHASE
var frame := 0
var cur: Dictionary = {}
var cur_name := ""
var did_hit := false
var cooldown := 40
var strafe := 1.0
var stagger_len := 10
var flash_frames := 0
var fig: Dictionary
var shape: CollisionShape3D
var warn: Label3D
var anim_t := 0.0
var leap_t := 0.0


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = Game.ENEMY
	collision_mask = Game.WORLD | Game.PLAYER
	var st: Dictionary = STATS[kind]
	max_hp = st.hp
	hp = max_hp
	max_posture = st.posture
	speed = st.speed * randf_range(0.9, 1.1)
	radius = st.radius
	size_scale = st.scale
	reward = st.reward
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * size_scale
	add_child(holder)
	fig = Body.enemy(holder, kind)
	shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36 * size_scale
	cap.height = 1.8 * size_scale
	shape.shape = cap
	shape.position.y = 0.9 * size_scale
	add_child(shape)
	warn = Label3D.new()
	warn.text = "!"
	warn.font_size = 110
	warn.pixel_size = 0.01
	warn.outline_size = 22
	warn.modulate = Color(1.0, 0.15, 0.1)
	warn.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	warn.no_depth_test = true
	warn.position = Vector3(0, 2.4 * size_scale, 0)
	warn.visible = false
	add_child(warn)
	cooldown = randi_range(20, 70)
	strafe = 1.0 if randf() < 0.5 else -1.0
	anim_t = randf() * TAU


func is_alive() -> bool:
	return state != S.DEAD


func is_broken() -> bool:
	return state == S.BROKEN


# ======================================================================
func _physics_process(delta: float) -> void:
	if Game.mode != "play" and Game.mode != "draft":
		return
	if Game.hitstop > 0 or state == S.DEAD:
		return
	frame += 1
	if flash_frames > 0:
		flash_frames -= 1
		if flash_frames == 0 and state != S.BROKEN:
			Body.unflash(fig)
	if posture_delay > 0:
		posture_delay -= 1
	elif state != S.BROKEN:
		posture = maxf(posture - 12.0 * delta, 0.0)

	var to: Vector3 = player.global_position - global_position
	var flat := Vector3(to.x, 0, to.z)
	var dist := flat.length()

	match state:
		S.CHASE:
			_chase(delta, flat, dist, to)
		S.WINDUP:
			if frame < int(cur.windup) - 6:
				_turn(flat, 8.0 * delta)
			_halt(delta)
			if frame >= int(cur.windup):
				warn.visible = false
				did_hit = false
				_enter(S.ACTIVE)
				if cur_name == "spit":
					_fire_bolt()
				elif cur_name == "stomp":
					_stomp_fx()
				else:
					Game.play("enemy_swing", -8.0 if kind == "drone" else -3.0, 0.08, 0.7 if kind == "juggernaut" else 1.0)
		S.ACTIVE:
			_set_h(_fwd() * float(cur.lunge))
			if not did_hit and float(cur.range) > 0.0 and _player_in_arc(float(cur.range), float(cur.arc)):
				did_hit = true
				player.take_hit(self, float(cur.dmg), bool(cur.perilous))
			if frame >= int(cur.active):
				_enter(S.RECOVER)
		S.RECOVER:
			_halt(delta)
			if frame >= int(cur.recover):
				cooldown = randi_range(30, 80) if kind != "juggernaut" else randi_range(20, 50)
				strafe = -strafe
				_enter(S.CHASE)
		S.STAGGER:
			_halt(delta * 0.4)
			if frame >= stagger_len:
				_enter(S.CHASE)
		S.AIRBORNE:
			if is_on_floor() and frame > 8:
				_enter(S.STAGGER)
				stagger_len = 14
		S.LEAP:
			leap_t += delta
			if not did_hit and global_position.distance_to(player.global_position + Vector3(0, 0.6, 0)) < 1.8:
				did_hit = true
				player.take_hit(self, 14.0, false)
			if (is_on_floor() and leap_t > 0.2) or leap_t > 1.6:
				_enter(S.RECOVER)
				cur = MOVES.lunge
				cur_name = "lunge"
		S.BROKEN:
			_halt(delta)
			if frame >= 140:
				posture = max_posture * 0.4
				Body.unflash(fig)
				_enter(S.CHASE)
		S.EXECUTED:
			_halt(delta)
			if frame > 60:
				_enter(S.CHASE)

	if not is_on_floor():
		velocity.y -= 30.0 * delta
	elif state != S.AIRBORNE and state != S.LEAP:
		velocity.y = -0.5
	move_and_slide()
	_animate(delta)


func _chase(delta: float, flat: Vector3, dist: float, to: Vector3) -> void:
	cooldown -= 1
	var dir := flat.normalized() if dist > 0.01 else Vector3.ZERO
	var want := Vector3.ZERO
	var p_air: bool = player.is_airborne()
	match kind:
		"spitter":
			# Keep 10-18 m away; circle.
			var side := Vector3(-dir.z, 0, dir.x) * strafe
			if dist < 10.0:
				want = -dir * speed + side * 2.0
			elif dist > 18.0:
				want = dir * speed
			else:
				want = side * speed * 0.6
		_:
			var stop := 1.6 + radius
			if p_air and kind == "drone":
				stop = 3.5   # drones gather beneath you and wait for you to come down
			if dist > stop:
				want = dir * speed
			else:
				want = Vector3(-dir.z, 0, dir.x) * strafe * 1.5
	want += _separation() * 3.0
	_move(want, delta)
	_turn(flat, 10.0 * delta)
	if cooldown > 0 or not player.is_alive():
		return
	match kind:
		"drone":
			if dist < 2.3 and not p_air:
				_begin("swipe")
		"hunter":
			if p_air and dist < 16.0 and to.y > 1.0 and randf() < 0.08:
				_leap(to)
			elif dist < 3.5 and not p_air:
				_begin("lunge")
			elif dist < 8.0 and dist > 4.0 and randf() < 0.03:
				_begin("lunge")
		"spitter":
			if dist < 30.0 and _has_los():
				_begin("spit")
		"juggernaut":
			if dist < 3.4:
				_begin("stomp" if randf() < 0.3 else "smash")


func _separation() -> Vector3:
	var push := Vector3.ZERO
	for e in Game.enemies(get_tree()):
		if e == self or not e.is_alive():
			continue
		var d: Vector3 = global_position - e.global_position
		d.y = 0.0
		var r: float = radius + float(e.radius) + 0.3
		if d.length() < r and d.length() > 0.001:
			push += d.normalized() * (r - d.length())
	return push


func _begin(move_name: String) -> void:
	cur = MOVES[move_name]
	cur_name = move_name
	_enter(S.WINDUP)
	if cur.perilous:
		warn.visible = true
		Body.flash(fig, Color(1.0, 0.1, 0.05), 2.2)
		Game.play("warn", -4.0, 0.03)
	elif move_name == "spit":
		Body.flash(fig, Color(0.4, 1.0, 0.3), 1.6)
	else:
		Body.flash(fig, Color(1.0, 0.75, 0.2), 1.4)
	flash_frames = 8


func _leap(to: Vector3) -> void:
	# Aim where the player will be in ~0.5 s and jump on a ballistic arc to meet them.
	var t := 0.55
	var aim: Vector3 = player.global_position + player.velocity * t * 0.8 + Vector3(0, 0.4, 0)
	var d := aim - global_position
	velocity = Vector3(d.x / t, (d.y + 0.5 * 30.0 * t * t) / t, d.z / t)
	velocity = velocity.limit_length(30.0)
	leap_t = 0.0
	did_hit = false
	_enter(S.LEAP)
	_turn(Vector3(to.x, 0, to.z), 1.0)
	Body.flash(fig, Color(1.0, 0.75, 0.2), 1.4)
	flash_frames = 6
	Game.play("leap", -4.0)


func _fire_bolt() -> void:
	var b = BoltScript.new()
	b.shooter = self
	b.player = player
	get_parent().add_child(b)
	var from := global_position + Vector3(0, 1.6 * size_scale, 0)
	var aim: Vector3 = player.global_position + Vector3(0, 1.1, 0) + player.velocity * 0.35
	b.global_position = from
	b.dir = (aim - from).normalized()
	Game.play("bolt", -5.0)


func _stomp_fx() -> void:
	Game.shake = maxf(Game.shake, 0.5)
	Game.play("hit_heavy", 2.0, 0.0, 0.6)
	Game.fx.dust_ring(global_position, 3.8, 36, Color(0.6, 0.55, 0.55))
	Game.fx.spark(global_position + Vector3(0, 0.3, 0), Color(1.0, 0.5, 0.2), 24, 1.2)


func _has_los() -> bool:
	var from := global_position + Vector3(0, 1.6, 0)
	var q := PhysicsRayQueryParameters3D.create(from, player.global_position + Vector3(0, 1.0, 0), Game.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ---------------- being hit ----------------
## knock: the velocity to throw this enemy with (launchers and dives pass an upward kick).
func take_hit(_attacker, dmg: float, pdmg: float, hit_kind: String, knock: Vector3) -> String:
	if state == S.DEAD or state == S.EXECUTED:
		return "none"
	var armoured := kind == "juggernaut" and state != S.BROKEN
	if armoured:
		dmg *= 0.3
	elif state == S.BROKEN:
		dmg *= 1.5
	hp -= dmg
	posture += pdmg * (0.6 if armoured else 1.0)
	posture_delay = 80
	Body.flash(fig, Color(1, 1, 1), 2.5)
	flash_frames = 4
	if hp <= 0.0:
		_die(knock)
		return "kill"
	if posture >= max_posture and state != S.BROKEN:
		_break()
		return "break"
	if kind == "juggernaut":
		return "hit"   # armoured: no stagger, no launch
	var interruptible := state == S.CHASE or state == S.RECOVER or state == S.STAGGER or state == S.AIRBORNE or state == S.LEAP
	if interruptible or hit_kind != "light":
		warn.visible = false
		if knock.y > 4.0:
			velocity = knock
			_enter(S.AIRBORNE)
		else:
			_set_h(knock)
			stagger_len = 12 if hit_kind == "light" else 22
			_enter(S.STAGGER)
	return "hit"


func on_parried(_by) -> void:
	posture += 30.0
	posture_delay = 80
	if posture >= max_posture and state != S.BROKEN:
		_break()
	elif state == S.ACTIVE and kind != "juggernaut":
		stagger_len = 24
		_enter(S.STAGGER)


func _break() -> void:
	posture = max_posture
	warn.visible = false
	_enter(S.BROKEN)
	Body.flash(fig, Color(0.5, 1.0, 1.0), 2.2)
	Game.hitstop = maxi(Game.hitstop, 10)
	Game.play("break", 0.0 if kind == "juggernaut" else -6.0, 0.05)
	Game.fx.spark(global_position + Vector3(0, 1.3 * size_scale, 0), Color(0.5, 1.0, 1.0), 30, 1.2)
	if kind == "juggernaut":
		Game.main.event("Posture broken - execute it")


func begin_execute() -> void:
	Body.unflash(fig)
	_enter(S.EXECUTED)


func execute(dmg: float) -> void:
	if kind == "juggernaut":
		hp -= dmg * 2.2
		posture = max_posture * 0.3
		if hp <= 0.0:
			_die(Vector3.UP * 4.0)
		return
	_die(Vector3.UP * 4.0)


func _die(_knock: Vector3) -> void:
	hp = 0.0
	warn.visible = false
	_enter(S.DEAD)
	visible = false
	shape.set_deferred("disabled", true)
	Game.fx.dissolve(global_position, 1.8 * size_scale, Color(1.0, 0.35, 0.3) if kind != "spitter" else Color(0.5, 1.0, 0.4), 30 if kind != "juggernaut" else 90)
	Game.play("die", -6.0 if kind == "drone" else 0.0, 0.1)
	Game.main.on_enemy_killed(self)
	get_tree().create_timer(3.0).timeout.connect(queue_free)


# ---------------- helpers ----------------
func _enter(s: int) -> void:
	state = s
	frame = 0


func _fwd() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


func _set_h(v: Vector3) -> void:
	velocity.x = v.x
	velocity.z = v.z


func _halt(delta: float) -> void:
	_set_h(Vector3(velocity.x, 0, velocity.z).move_toward(Vector3.ZERO, 30.0 * delta))


func _move(v: Vector3, delta: float) -> void:
	_set_h(Vector3(velocity.x, 0, velocity.z).move_toward(v, 30.0 * delta))


func _turn(dir: Vector3, w: float) -> void:
	dir.y = 0.0
	if dir.length() < 0.05:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(w, 0.0, 1.0))


func _player_in_arc(reach: float, arc: float) -> bool:
	var to: Vector3 = player.global_position - global_position
	if absf(to.y) > 2.2 * size_scale:
		return false
	to.y = 0.0
	var d := to.length()
	if d > reach + 0.35:
		return false
	if d < 0.6 * size_scale or arc >= 360.0:
		return true
	return rad_to_deg(_fwd().angle_to(to / d)) <= arc * 0.5


# ---------------- procedural animation ----------------
func _animate(delta: float) -> void:
	var roll: Node3D = fig.roll
	var body: Node3D = fig.body
	var sword: Node3D = fig.sword
	var leg_l: Node3D = fig.leg_l
	var leg_r: Node3D = fig.leg_r
	roll.rotation = Vector3.ZERO
	body.rotation = Vector3.ZERO
	body.position = Vector3(0, 0.9, 0)
	leg_l.rotation = Vector3.ZERO
	leg_r.rotation = Vector3.ZERO
	var sx := -0.8
	var sy := 0.0
	var sp := Vector2(velocity.x, velocity.z).length()
	anim_t += delta * (2.0 + sp * 1.4)
	match state:
		S.CHASE:
			leg_l.rotation.x = sin(anim_t) * minf(sp / 4.0, 1.0) * 0.8
			leg_r.rotation.x = -sin(anim_t) * minf(sp / 4.0, 1.0) * 0.8
			# Unnatural motion: a twitching, jerky head-and-torso.
			body.rotation.z = sin(anim_t * 3.7) * 0.06
			body.rotation.x = 0.25 if kind != "juggernaut" else 0.1
		S.WINDUP:
			var t := clampf(float(frame) / float(cur.windup), 0.0, 1.0)
			sx = lerpf(-0.8, 2.3, t)
			sy = lerpf(0.0, -0.8, t)
			body.rotation.x = lerpf(0.1, -0.3, t)
			if t > 0.75:
				body.position.x = sin(frame * 3.0) * 0.03
		S.ACTIVE:
			sx = 0.1
			sy = 1.4
			body.rotation.x = 0.35
		S.STAGGER, S.AIRBORNE:
			body.rotation.x = -0.5
			leg_l.rotation.x = 0.4
		S.LEAP:
			roll.rotation.x = -0.8
			sx = 1.2
		S.BROKEN:
			body.rotation.x = 0.8
			body.position.y = 0.6
			leg_l.rotation.x = -1.2
		S.EXECUTED:
			body.rotation.x = -0.6
	sword.rotation = Vector3(sx, sy, 0.0)
