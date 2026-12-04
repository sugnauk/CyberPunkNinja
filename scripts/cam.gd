extends Node3D
## Third-person camera on a spring arm. Mouse or right stick to orbit. Speed widens the field
## of view and pulls the camera back; wall-running adds a slight lean (no disorienting spins);
## lock-on steers toward the target; hits punch and zoom the view.

const Game = preload("res://scripts/game.gd")

var target = null          # the player
var yaw := 0.0
var pitch := -0.22
var arm: SpringArm3D
var camera: Camera3D
var base_dist := 4.6
var base_fov := 74.0
var mouse_sens := 0.0024
var pad_sens := 3.2
var lean := 0.0
var wall_push := Vector3.ZERO
var title_pos := Vector3.ZERO
var title_look := Vector3.ZERO


func _ready() -> void:
	arm = SpringArm3D.new()
	arm.spring_length = base_dist
	arm.collision_mask = Game.WORLD
	arm.margin = 0.25
	var sh := SphereShape3D.new()
	sh.radius = 0.3
	arm.shape = sh
	add_child(arm)
	camera = Camera3D.new()
	camera.fov = base_fov
	camera.near = 0.1
	camera.far = 1500.0
	arm.add_child(camera)
	if target != null:
		arm.add_excluded_object(target.get_rid())
		yaw = target.rotation.y


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		yaw -= mm.relative.x * mouse_sens
		pitch = clampf(pitch - mm.relative.y * mouse_sens, -1.25, 0.7)


func _process(delta: float) -> void:
	if target == null:
		return
	if Game.mode == "title":
		var drift := Vector3(sin(Time.get_ticks_msec() / 9000.0) * 2.0, 0, 0)
		global_transform = Transform3D(Basis.looking_at(title_look - title_pos, Vector3.UP), title_pos + drift)
		arm.spring_length = 0.0
		camera.fov = 60.0
		return
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	yaw -= look.x * pad_sens * delta
	pitch = clampf(pitch - look.y * pad_sens * 0.7 * delta, -1.25, 0.7)

	var lt = target.lock_target
	if lt != null and is_instance_valid(lt):
		var to: Vector3 = lt.global_position - target.global_position
		yaw = lerp_angle(yaw, atan2(-to.x, -to.z), clampf(5.0 * delta, 0.0, 1.0))
		var flat := Vector2(to.x, to.z).length()
		var want_pitch := clampf(-atan2(target.global_position.y - lt.global_position.y + 3.0, maxf(flat, 1.0)) * 0.6 - 0.12, -1.0, 0.2)
		pitch = lerpf(pitch, want_pitch, clampf(3.0 * delta, 0.0, 1.0))

	var sp: float = target._hspeed()
	var fast := clampf((sp - 10.0) / 22.0, 0.0, 1.0)
	var pivot: Vector3 = target.global_position + Vector3(0, 1.6, 0)
	# On a wall, hold the camera out from the surface so the building never fills the screen.
	if target.move == 2:
		wall_push = wall_push.lerp(target.wall_n * (2.2 if not target.wall_vertical else 3.0), clampf(6.0 * delta, 0.0, 1.0))
	else:
		wall_push = wall_push.lerp(Vector3.ZERO, clampf(3.0 * delta, 0.0, 1.0))
	pivot += wall_push
	global_position = global_position.lerp(pivot, clampf(20.0 * delta, 0.0, 1.0)) + Game.kick
	Game.kick = Game.kick.lerp(Vector3.ZERO, clampf(14.0 * delta, 0.0, 1.0))

	# A gentle lean while wall-running, toward the open side.
	var want_lean := 0.0
	if target.move == 2:   # M.WALL
		var side: float = target.wall_n.dot(global_transform.basis.x)
		want_lean = -0.07 * signf(side) if not target.wall_vertical else 0.0
	lean = lerpf(lean, want_lean, clampf(4.0 * delta, 0.0, 1.0))
	rotation = Vector3(pitch, yaw, lean)

	arm.spring_length = lerpf(arm.spring_length, base_dist + fast * 1.6 + (1.5 if target.move == 5 else 0.0), clampf(4.0 * delta, 0.0, 1.0))
	camera.fov = lerpf(camera.fov, base_fov + fast * 16.0 - Game.zoom, clampf(8.0 * delta, 0.0, 1.0))
	Game.zoom = move_toward(Game.zoom, 0.0, 22.0 * delta)
	if Game.shake > 0.0:
		camera.h_offset = randf_range(-1.0, 1.0) * Game.shake * 0.25
		camera.v_offset = randf_range(-1.0, 1.0) * Game.shake * 0.25
		Game.shake = maxf(Game.shake - delta * 1.8, 0.0)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
