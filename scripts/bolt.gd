extends Node3D
## A spitter's plasma bolt. Buildings stop it. A perfect parry sends it back faster,
## and a returned bolt tears through any enemy in its path.

const Game = preload("res://scripts/game.gd")
const Body = preload("res://scripts/body.gd")

var dir := Vector3.FORWARD
var speed := 21.0
var shooter = null
var player = null
var dmg := 10.0
var reflected := false
var dodged := false
var life := 3.5
var core: MeshInstance3D
var core_mat: StandardMaterial3D
var light: OmniLight3D


func _ready() -> void:
	add_to_group("bolts")
	core = MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.18, 0.18, 1.1)
	core_mat = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(1.2, 3.0, 0.9)
	core.mesh = b
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	light = OmniLight3D.new()
	light.light_color = Color(0.5, 1.0, 0.4)
	light.light_energy = 2.0
	light.omni_range = 3.5
	add_child(light)


func _physics_process(delta: float) -> void:
	if Game.hitstop > 0:
		return
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if dir.length() > 0.01:
		look_at(global_position + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	var from := global_position
	var to := from + dir * speed * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.WORLD)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		Game.fx.spark(to, Color(0.5, 1.0, 0.4) if not reflected else Color(0.5, 1.0, 1.0), 8, 0.6)
		queue_free()
		return
	global_position = to
	if not reflected:
		if dodged or player == null or not player.is_alive():
			return
		if _seg_dist(from, to, player.global_position + Vector3(0, 1.1, 0)) < 0.6:
			var r: String = player.take_hit(self, dmg, false)
			if r == "dodged":
				dodged = true
			elif r != "parry":
				queue_free()
	else:
		for e in Game.enemies(get_tree()):
			if not e.is_alive():
				continue
			if _seg_dist(from, to, e.global_position + Vector3(0, 1.1 * float(e.size_scale), 0)) < 0.6 + float(e.radius):
				e.take_hit(player, 30.0, 40.0, "finale", dir * 6.0)
				Game.fx.spark(global_position, Color(0.5, 1.0, 1.0), 20, 1.2)
				Game.play("hit_heavy", 0.0)
				Game.main.event("Bolt returned")
				queue_free()
				return


## A perfect parry returns the bolt to its shooter, or to the nearest enemy.
func on_parried(_by) -> void:
	reflected = true
	speed = 34.0
	life = 3.0
	var target = shooter if shooter != null and is_instance_valid(shooter) and shooter.is_alive() else null
	if target == null:
		var bd := 40.0
		for e in Game.enemies(get_tree()):
			if e.is_alive():
				var d: float = global_position.distance_to(e.global_position)
				if d < bd:
					bd = d
					target = e
	if target != null:
		dir = (target.global_position + Vector3(0, 1.1 * float(target.size_scale), 0) - global_position).normalized()
	else:
		dir = -dir
	core_mat.albedo_color = Color(1.2, 3.0, 3.2)
	light.light_color = Color(0.4, 0.95, 1.0)


func _seg_dist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	return (a + ab * t).distance_to(p)
