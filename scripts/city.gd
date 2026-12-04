extends Node3D
## Builds the Kagaribi district: a sunset plaza ringed by towers with alleys between them,
## a traditional dojo, an elevated rail bridge, neon, billboards, a futuristic torii and a
## distant skyline. Buildings are laid out for traversal: tall faces for vertical runs,
## narrow alleys for wall-to-wall jumps, long walls for horizontal runs.

const Game = preload("res://scripts/game.gd")
const Body = preload("res://scripts/body.gd")

const SUN_ELEVATION := 11.0
var web := false
var spawn_points: Array = []
var beacon_pos := Vector3(0, 0, 0)

const BUILDING_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 wall_col : source_color = vec3(0.16, 0.16, 0.19);
uniform vec3 win_dark : source_color = vec3(0.05, 0.06, 0.09);
uniform vec3 win_warm : source_color = vec3(1.0, 0.72, 0.4);
uniform vec3 win_cool : source_color = vec3(0.35, 0.85, 1.0);
uniform float seed = 0.0;
varying vec3 wp;
varying vec3 wn;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 col = wall_col;
	float rough = 0.7;
	float metal = 0.1;
	vec3 emit = vec3(0.0);
	if (abs(wn.y) < 0.5) {
		float u = abs(wn.x) > abs(wn.z) ? wp.z : wp.x;
		// Fade the window grid to its average where it gets too fine to draw cleanly
		// (far away or at grazing angles), so towers don't shimmer.
		float detail = max(fwidth(u / 2.6), fwidth(wp.y / 3.4));
		float fade = smoothstep(0.18, 0.5, detail);
		// Glass seen edge-on mirrors the sunset in bright stripes: fade it out at steep angles too.
		vec3 to_cam = normalize(CAMERA_POSITION_WORLD - wp);
		fade = max(fade, smoothstep(0.75, 0.95, 1.0 - abs(dot(wn, to_cam))));
		vec2 cell = vec2(floor(u / 2.6), floor(wp.y / 3.4));
		vec2 f = vec2(fract(u / 2.6), fract(wp.y / 3.4));
		bool win = f.x > 0.15 && f.x < 0.85 && f.y > 0.3 && f.y < 0.82 && wp.y > 2.0;
		if (win) {
			float h = hash(cell + floor(wn.xz * 3.0));
			col = win_dark;
			rough = 0.22;
			metal = 0.3;
			if (h > 0.82) { emit = win_warm * 1.6; }
			else if (h > 0.74) { emit = win_cool * 1.4; }
		}
		col = mix(col, mix(wall_col, win_dark, 0.35), fade);
		rough = mix(rough, 0.8, fade);
		metal = mix(metal, 0.0, fade);
		emit = mix(emit, win_warm * 0.12 + win_cool * 0.06, fade);
		// floor bands
		if (fract(wp.y / 13.6) < 0.04) { col *= 0.6; }
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit;
}
"""

var building_shader: Shader


func build() -> void:
	web = OS.has_feature("web")
	building_shader = Shader.new()
	building_shader.code = BUILDING_SHADER
	_environment()
	_ground()
	_buildings()
	_dojo()
	_rail()
	_props()
	_skyline()


# ---------------- light ----------------
func _environment() -> void:
	var e := deg_to_rad(SUN_ELEVATION)
	var h := Vector3(-0.85, 0, -0.52).normalized()
	Game.sun_dir = (h * cos(e) + Vector3.UP * sin(e)).normalized()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.17, 0.12, 0.33)
	sm.sky_horizon_color = Color(1.0, 0.5, 0.3)
	sm.sky_curve = 0.1
	sm.ground_horizon_color = Color(0.9, 0.45, 0.32)
	sm.ground_bottom_color = Color(0.12, 0.08, 0.14)
	sm.sun_angle_max = 14.0
	sm.sun_curve = 0.06
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.34, 0.6)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.95, 0.55, 0.42)
	env.fog_density = 0.0028
	env.fog_sun_scatter = 0.6
	if not web:
		env.ssao_enabled = true
		env.ssao_radius = 1.5
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.004
		env.volumetric_fog_albedo = Color(1.0, 0.82, 0.7)
		env.volumetric_fog_anisotropy = 0.75
		env.volumetric_fog_length = 120.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.66, 0.42)
	sun.light_energy = 1.3 if web else 2.0
	sun.shadow_enabled = true
	# The sun grazes the tower faces at this low angle; extra bias stops striped shadow acne.
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 2.5
	sun.directional_shadow_max_distance = 140.0
	sun.light_volumetric_fog_energy = 2.5
	add_child(sun)
	sun.global_transform = Transform3D(Basis.looking_at(-Game.sun_dir, Vector3.UP), Vector3.ZERO)


# ---------------- helpers ----------------
func solid(size: Vector3, pos: Vector3, m: Material, rot_y: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Game.WORLD
	body.collision_mask = 0
	add_child(body)
	body.position = pos
	body.rotation.y = rot_y
	var mi := MeshInstance3D.new()
	mi.mesh = Body.box(size)
	mi.material_override = m
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	return body


func deco(mesh: Mesh, pos: Vector3, m: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	add_child(mi)
	mi.position = pos
	mi.rotation = rot
	return mi


func _bmat(seed: float, tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = building_shader
	m.set_shader_parameter("seed", seed)
	m.set_shader_parameter("wall_col", tint)
	return m


## A tower: x0..x1, z0..z1 footprint, height h. Adds neon edges and a roof rim.
func tower(x0: float, x1: float, z0: float, z1: float, h: float, neon: Color, seed: float) -> void:
	var size := Vector3(x1 - x0, h, z1 - z0)
	var c := Vector3((x0 + x1) * 0.5, h * 0.5, (z0 + z1) * 0.5)
	var tint := Color(0.14, 0.14, 0.17).lerp(Color(0.22, 0.2, 0.22), fmod(seed * 0.37, 1.0))
	solid(size, c, _bmat(seed, tint))
	var n := Body.glow(neon, 3.5)
	# Vertical neon on two corners and horizontal bands: they trace running lines.
	for corner in [Vector3(x0, 0, z0), Vector3(x1, 0, z1)]:
		deco(Body.box(Vector3(0.12, h, 0.12)), Vector3(corner.x, h * 0.5, corner.z), n)
	var y := 9.0
	while y < h - 2.0:
		deco(Body.box(Vector3(size.x + 0.1, 0.1, 0.1)), Vector3(c.x, y, z0 - 0.02), n)
		deco(Body.box(Vector3(size.x + 0.1, 0.1, 0.1)), Vector3(c.x, y, z1 + 0.02), n)
		y += 17.0
	solid(Vector3(size.x + 0.6, 0.6, size.z + 0.6), Vector3(c.x, h + 0.3, c.z), Body.mat(Color(0.1, 0.1, 0.12), 0.5, 0.4))


# ---------------- layout ----------------
func _ground() -> void:
	var asphalt := Body.mat(Color(0.09, 0.09, 0.11), 0.35, 0.2)
	solid(Vector3(240, 1, 240), Vector3(0, -0.5, 0), asphalt)
	# The plaza: pale stone that catches the sunset.
	var stone := Body.mat(Color(0.5, 0.46, 0.44), 0.25, 0.1)
	deco(Body.box(Vector3(56, 0.06, 56)), Vector3(0, 0.03, 0), stone)
	var line := Body.glow(Color(1.0, 0.25, 0.55), 2.5)
	for i in 4:
		var r := 8.0 + i * 6.0
		deco(Body.box(Vector3(r * 2.0, 0.07, 0.12)), Vector3(0, 0.04, -r), line)
		deco(Body.box(Vector3(r * 2.0, 0.07, 0.12)), Vector3(0, 0.04, r), line)
		deco(Body.box(Vector3(0.12, 0.07, r * 2.0)), Vector3(-r, 0.04, 0), line)
		deco(Body.box(Vector3(0.12, 0.07, r * 2.0)), Vector3(r, 0.04, 0), line)


func _buildings() -> void:
	var pink := Color(1.0, 0.2, 0.55)
	var cyan := Color(0.2, 0.9, 1.0)
	var amber := Color(1.0, 0.6, 0.15)
	# West row: alleys 6 m wide between towers.
	tower(-46, -31, -32, -12, 46, cyan, 1.0)
	tower(-46, -31, -6, 12, 28, pink, 2.0)
	tower(-46, -31, 18, 36, 62, amber, 3.0)
	# North row
	tower(-30, -10, -48, -33, 38, pink, 4.0)
	tower(-4, 16, -48, -33, 72, cyan, 5.0)
	tower(22, 40, -48, -33, 30, amber, 6.0)
	# East row
	tower(31, 46, -28, -8, 52, pink, 7.0)
	tower(31, 46, -2, 10, 24, cyan, 8.0)
	tower(31, 46, 16, 32, 40, pink, 9.0)
	# South row
	tower(-28, -8, 33, 48, 34, cyan, 10.0)
	tower(-2, 18, 33, 48, 56, amber, 11.0)
	# Alley mouths: where enemies pour into the plaza.
	spawn_points = [
		Vector3(-28, 0.5, -9), Vector3(-28, 0.5, 15), Vector3(-7, 0.5, -30), Vector3(19, 0.5, -30),
		Vector3(28, 0.5, -5), Vector3(28, 0.5, 13), Vector3(-5, 0.5, 30), Vector3(24, 0.5, 30),
	]
	# Billboards: angled panels on tower faces give odd launch angles.
	var bb := [[Vector3(-30.6, 18, 2), 0.0, pink], [Vector3(30.6, 16, 4), PI, cyan], [Vector3(6, 22, -32.6), PI * 0.5, amber]]
	for b in bb:
		var p: Vector3 = b[0]
		solid(Vector3(0.4, 7, 11), p, Body.glow(b[2], 1.2), b[1])


func _dojo() -> void:
	# A traditional dojo in the south-east courtyard: low eaves to run along, a sweeping roof.
	var c := Vector3(22, 0, 20)
	var wood := Body.mat(Color(0.32, 0.2, 0.14), 0.8)
	var paper := Body.glow(Color(1.0, 0.85, 0.65), 0.8)
	var roof := Body.mat(Color(0.12, 0.12, 0.14), 0.5, 0.3)
	solid(Vector3(14, 0.8, 10), c + Vector3(0, 0.4, 0), Body.mat(Color(0.45, 0.42, 0.4), 0.8))
	solid(Vector3(12, 5, 8), c + Vector3(0, 3.3, 0), wood)
	deco(Body.box(Vector3(10, 3, 0.1)), c + Vector3(0, 3.0, -4.06), paper)
	deco(Body.box(Vector3(10, 3, 0.1)), c + Vector3(0, 3.0, 4.06), paper)
	var r1 := PrismMesh.new()
	r1.size = Vector3(17, 3.2, 12)
	deco(r1, c + Vector3(0, 7.4, 0), roof)
	solid(Vector3(16, 0.4, 11), c + Vector3(0, 5.9, 0), roof)
	var lantern := Body.glow(Color(1.0, 0.45, 0.2), 3.0)
	for x in [-6.5, 6.5]:
		deco(Body.box(Vector3(0.4, 0.6, 0.4)), c + Vector3(x, 5.2, -5.2), lantern)


func _rail() -> void:
	# Elevated rail line crossing the plaza at 20 m: a horizontal running route.
	var steel := Body.mat(Color(0.2, 0.21, 0.24), 0.4, 0.7)
	solid(Vector3(64, 1.2, 4.5), Vector3(0, 20, 2), steel)
	solid(Vector3(64, 1.4, 0.3), Vector3(0, 21.3, -0.1), steel)
	solid(Vector3(64, 1.4, 0.3), Vector3(0, 21.3, 4.1), steel)
	for x in [-24.0, 0.0, 24.0]:
		solid(Vector3(1.6, 19.4, 1.6), Vector3(x, 9.7, 2), steel)
	var rail_neon := Body.glow(Color(0.2, 0.9, 1.0), 3.0)
	deco(Body.box(Vector3(64, 0.08, 0.08)), Vector3(0, 19.35, -0.25), rail_neon)
	deco(Body.box(Vector3(64, 0.08, 0.08)), Vector3(0, 19.35, 4.25), rail_neon)


func _props() -> void:
	# Futuristic torii at the plaza's heart: the encounter beacon.
	var red := Body.mat(Color(0.75, 0.1, 0.12), 0.3, 0.5)
	var neon := Body.glow(Color(1.0, 0.25, 0.3), 3.5)
	solid(Vector3(0.7, 9, 0.7), Vector3(-4, 4.5, -10), red)
	solid(Vector3(0.7, 9, 0.7), Vector3(4, 4.5, -10), red)
	solid(Vector3(11, 0.6, 1.0), Vector3(0, 9.2, -10), red)
	solid(Vector3(9, 0.4, 0.5), Vector3(0, 7.5, -10), red)
	deco(Body.box(Vector3(11.2, 0.1, 1.05)), Vector3(0, 8.85, -10), neon)
	beacon_pos = Vector3(0, 0, -6)
	# Cover pillars and planters in the plaza.
	var concrete := Body.mat(Color(0.35, 0.34, 0.36), 0.6)
	for p in [Vector3(-14, 0, -14), Vector3(14, 0, -14), Vector3(-14, 0, 14), Vector3(14, 0, 14)]:
		solid(Vector3(2, 6, 2), p + Vector3(0, 3, 0), concrete)
		deco(Body.box(Vector3(2.05, 0.15, 2.05)), p + Vector3(0, 5.2, 0), Body.glow(Color(0.2, 0.9, 1.0), 2.5))
	var leaf := Body.mat(Color(0.25, 0.4, 0.2), 0.8)
	for p in [Vector3(-8, 0, 20), Vector3(9, 0, -22), Vector3(-20, 0, -4)]:
		solid(Vector3(3, 0.9, 3), p + Vector3(0, 0.45, 0), concrete)
		var s := SphereMesh.new()
		s.radius = 1.6
		s.height = 2.4
		s.radial_segments = 7
		s.rings = 3
		deco(s, p + Vector3(0, 2.4, 0), leaf)
	# District boundary
	for b in [[Vector3(0, 30, 60), Vector3(130, 60, 1)], [Vector3(0, 30, -60), Vector3(130, 60, 1)], [Vector3(60, 30, 0), Vector3(1, 60, 130)], [Vector3(-60, 30, 0), Vector3(1, 60, 130)]]:
		var body := StaticBody3D.new()
		body.collision_layer = Game.WORLD
		add_child(body)
		body.position = b[0]
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = b[1]
		cs.shape = sh
		body.add_child(cs)


func _skyline() -> void:
	# Distant towers on every side so the city fills the horizon, and a pagoda against the sun.
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var far_mat := _bmat(99.0, Color(0.12, 0.11, 0.15))
	for i in 70:
		var ang := rng.randf() * TAU
		var d := rng.randf_range(80.0, 240.0)
		var w := rng.randf_range(10.0, 26.0)
		var hgt := rng.randf_range(30.0, 150.0) * (1.0 if d > 110.0 else 0.6)
		var p := Vector3(cos(ang) * d, hgt * 0.5, sin(ang) * d)
		deco(Body.box(Vector3(w, hgt, rng.randf_range(10.0, 26.0))), p, far_mat, Vector3(0, rng.randf() * PI, 0))
	var toward := Vector3(Game.sun_dir.x, 0, Game.sun_dir.z).normalized()
	var pg := toward * 170.0 + toward.cross(Vector3.UP) * 30.0
	var dark := Body.mat(Color(0.08, 0.06, 0.08), 0.6)
	for i in 7:
		var tier := 7 - i
		deco(Body.box(Vector3(6.0 + tier * 3.0, 6.0, 6.0 + tier * 3.0)), pg + Vector3(0, 4.0 + i * 9.0, 0), dark)
		deco(Body.box(Vector3(9.0 + tier * 3.6, 0.8, 9.0 + tier * 3.6)), pg + Vector3(0, 7.5 + i * 9.0, 0), dark)
	deco(Body.box(Vector3(0.8, 18, 0.8)), pg + Vector3(0, 74, 0), dark)
