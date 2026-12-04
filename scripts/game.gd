extends RefCounted
## Shared state for Skyline Ronin: hit-stop, camera shake and punch, the sun, game mode,
## and handles to the main scene, sound and effects.

static var hitstop: int = 0
static var shake: float = 0.0
static var kick: Vector3 = Vector3.ZERO
static var zoom: float = 0.0
static var sun_dir: Vector3 = Vector3.UP   # points TOWARD the sun
static var mode: String = "title"          # "title", "play", "draft" or "over"
static var main = null
static var sfx = null
static var fx = null
static var player = null

const WORLD := 1
const PLAYER := 2
const ENEMY := 4


static func play(sound: String, vol_db: float = 0.0, pitch_var: float = 0.06, pitch: float = 1.0) -> void:
	if sfx != null:
		sfx.play(sound, vol_db, pitch_var, pitch)


static func punch(dir: Vector3, amount: float, zoom_amount: float = 0.0) -> void:
	if dir.length() > 0.001:
		kick += dir.normalized() * amount
	zoom = maxf(zoom, zoom_amount)


static func rumble(weak: float, strong: float, duration: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.size() > 0:
		Input.start_joy_vibration(pads[0], weak, strong, duration)


static func enemies(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group("enemies")
