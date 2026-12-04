extends RefCounted
## Builds placeholder low-poly models: the cyber ronin and four synthetic enemy types.
## Hierarchy: owner > roll (pivot at the hips) > model > legs + body > sword

static func mat(c: Color, rough: float = 0.6, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


static func box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


static func part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _skeleton(owner_node: Node3D) -> Dictionary:
	var roll := Node3D.new()
	roll.position = Vector3(0, 0.9, 0)
	owner_node.add_child(roll)
	var model := Node3D.new()
	model.position = Vector3(0, -0.9, 0)
	roll.add_child(model)
	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.15, 0.85, 0)
	model.add_child(leg_l)
	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.15, 0.85, 0)
	model.add_child(leg_r)
	var body := Node3D.new()
	body.position = Vector3(0, 0.9, 0)
	model.add_child(body)
	var sword := Node3D.new()
	sword.position = Vector3(0.42, 0.5, -0.2)
	body.add_child(sword)
	return {"roll": roll, "model": model, "body": body, "sword": sword, "leg_l": leg_l, "leg_r": leg_r}


## The cyber ronin: dark ceramic armour, gunmetal joints, a crested kabuto with a visor,
## cyan circuitry and an energy katana.
static func ronin(owner_node: Node3D) -> Dictionary:
	var d := _skeleton(owner_node)
	var armour := mat(Color(0.09, 0.09, 0.11), 0.35, 0.3)
	var plate := mat(Color(0.2, 0.21, 0.25), 0.25, 0.7)
	var cyan := glow(Color(0.2, 0.95, 1.0), 3.0)
	var red := mat(Color(0.7, 0.08, 0.1), 0.5)
	var body: Node3D = d.body
	var leg_l: Node3D = d.leg_l
	var leg_r: Node3D = d.leg_r
	for leg in [leg_l, leg_r]:
		part(leg, box(Vector3(0.18, 0.46, 0.2)), armour, Vector3(0, -0.22, 0))
		part(leg, box(Vector3(0.16, 0.44, 0.18)), plate, Vector3(0, -0.64, 0.02))
		part(leg, box(Vector3(0.04, 0.36, 0.04)), cyan, Vector3(0, -0.62, -0.1))
		part(leg, box(Vector3(0.2, 0.08, 0.3)), armour, Vector3(0, -0.84, -0.05))
	# Torso tapers to a narrow waist: agile, not bulky.
	part(body, box(Vector3(0.36, 0.3, 0.26)), armour, Vector3(0, 0.12, 0))
	part(body, box(Vector3(0.56, 0.42, 0.32)), armour, Vector3(0, 0.5, 0))
	part(body, box(Vector3(0.5, 0.26, 0.06)), plate, Vector3(0, 0.56, -0.17), Vector3(0.12, 0, 0))
	part(body, box(Vector3(0.03, 0.3, 0.02)), cyan, Vector3(0, 0.5, -0.205))
	part(body, box(Vector3(0.2, 0.02, 0.02)), cyan, Vector3(0, 0.38, -0.2))
	# Angled pauldrons
	part(body, box(Vector3(0.3, 0.08, 0.36)), plate, Vector3(-0.36, 0.7, 0), Vector3(0, 0, 0.45))
	part(body, box(Vector3(0.3, 0.08, 0.36)), plate, Vector3(0.36, 0.7, 0), Vector3(0, 0, -0.45))
	part(body, box(Vector3(0.14, 0.5, 0.14)), armour, Vector3(-0.4, 0.42, 0), Vector3(0, 0, 0.15))
	part(body, box(Vector3(0.14, 0.5, 0.14)), armour, Vector3(0.4, 0.42, -0.08), Vector3(-0.4, 0, -0.15))
	part(body, box(Vector3(0.02, 0.34, 0.02)), cyan, Vector3(-0.47, 0.42, -0.04), Vector3(0, 0, 0.15))
	# Waist tassets
	part(body, box(Vector3(0.22, 0.3, 0.05)), plate, Vector3(-0.15, 0.0, -0.15), Vector3(0.2, 0, 0.1))
	part(body, box(Vector3(0.22, 0.3, 0.05)), plate, Vector3(0.15, 0.0, -0.15), Vector3(0.2, 0, -0.1))
	# Kabuto helmet, visor, crest
	part(body, box(Vector3(0.28, 0.26, 0.3)), armour, Vector3(0, 0.88, 0))
	part(body, box(Vector3(0.42, 0.06, 0.38)), plate, Vector3(0, 0.98, 0.02), Vector3(-0.15, 0, 0))
	part(body, box(Vector3(0.24, 0.05, 0.02)), cyan, Vector3(0, 0.88, -0.16))
	part(body, box(Vector3(0.05, 0.3, 0.03)), plate, Vector3(-0.1, 1.12, -0.12), Vector3(0.2, 0, 0.5))
	part(body, box(Vector3(0.05, 0.3, 0.03)), plate, Vector3(0.1, 1.12, -0.12), Vector3(0.2, 0, -0.5))
	part(body, box(Vector3(0.3, 0.06, 0.12)), red, Vector3(0, 0.72, 0.05))
	# Energy katana
	var sword: Node3D = d.sword
	var blade := glow(Color(0.35, 0.95, 1.0), 4.5)
	part(sword, box(Vector3(0.04, 0.05, 1.2)), blade, Vector3(0, 0, -0.72))
	part(sword, box(Vector3(0.06, 0.06, 0.28)), armour, Vector3(0, 0, 0.02))
	part(sword, box(Vector3(0.16, 0.03, 0.16)), plate, Vector3(0, 0, -0.12))
	d["blade"] = blade
	d["cyan"] = cyan
	d["mats"] = [armour, plate]
	return d


## Synthetic enemies. kind: "drone", "hunter", "spitter" or "juggernaut"
static func enemy(owner_node: Node3D, kind: String) -> Dictionary:
	var d := _skeleton(owner_node)
	var shell := mat(Color(0.78, 0.77, 0.72), 0.4, 0.1)
	var flesh := mat(Color(0.35, 0.12, 0.16), 0.7)
	var eye_col := Color(1.0, 0.18, 0.12)
	match kind:
		"hunter":
			shell = mat(Color(0.25, 0.24, 0.27), 0.3, 0.5)
			eye_col = Color(1.0, 0.75, 0.1)
		"spitter":
			shell = mat(Color(0.55, 0.6, 0.5), 0.5)
			eye_col = Color(0.4, 1.0, 0.3)
		"juggernaut":
			shell = mat(Color(0.3, 0.27, 0.24), 0.35, 0.6)
			eye_col = Color(1.0, 0.45, 0.1)
	var eye := glow(eye_col, 4.0)
	var body: Node3D = d.body
	var leg_l: Node3D = d.leg_l
	var leg_r: Node3D = d.leg_r
	var sword: Node3D = d.sword
	match kind:
		"drone":
			# Thin, too-long limbs and a featureless head with a single slit eye.
			for leg in [leg_l, leg_r]:
				part(leg, box(Vector3(0.12, 0.9, 0.12)), shell, Vector3(0, -0.45, 0))
			part(body, box(Vector3(0.4, 0.55, 0.24)), shell, Vector3(0, 0.3, 0))
			part(body, box(Vector3(0.3, 0.18, 0.2)), flesh, Vector3(0, 0.02, 0))
			part(body, box(Vector3(0.24, 0.3, 0.26)), shell, Vector3(0, 0.78, -0.04), Vector3(0.3, 0, 0))
			part(body, box(Vector3(0.18, 0.03, 0.02)), eye, Vector3(0, 0.8, -0.18))
			part(body, box(Vector3(0.14, 0.14, 0.02)), eye, Vector3(0, 0.38, -0.13))   # a glowing core: readable in a crowd
			part(body, box(Vector3(0.09, 0.8, 0.09)), shell, Vector3(-0.3, 0.2, 0), Vector3(0, 0, 0.12))
			part(sword, box(Vector3(0.05, 0.05, 0.7)), flesh, Vector3(0, 0, -0.35))
		"hunter":
			# Low, hunched, with long blade-arms: built to leap.
			for leg in [leg_l, leg_r]:
				part(leg, box(Vector3(0.16, 0.5, 0.16)), shell, Vector3(0, -0.2, 0.12), Vector3(-0.5, 0, 0))
				part(leg, box(Vector3(0.12, 0.5, 0.12)), shell, Vector3(0, -0.6, 0.1), Vector3(0.5, 0, 0))
			part(body, box(Vector3(0.5, 0.3, 0.7)), shell, Vector3(0, 0.15, -0.1), Vector3(0.35, 0, 0))
			part(body, box(Vector3(0.3, 0.2, 0.36)), shell, Vector3(0, 0.38, -0.5))
			part(body, box(Vector3(0.22, 0.04, 0.02)), eye, Vector3(0, 0.4, -0.69))
			part(body, box(Vector3(0.06, 0.06, 1.0)), eye, Vector3(-0.35, 0.1, -0.5), Vector3(0, 0.2, 0))
			part(sword, box(Vector3(0.06, 0.06, 1.0)), eye, Vector3(0, 0, -0.5))
		"spitter":
			# A swollen glowing sac on its back: the source of its bolts.
			for leg in [leg_l, leg_r]:
				part(leg, box(Vector3(0.18, 0.88, 0.18)), shell, Vector3(0, -0.44, 0))
			part(body, box(Vector3(0.46, 0.5, 0.3)), shell, Vector3(0, 0.3, 0))
			var sac := SphereMesh.new()
			sac.radius = 0.42
			sac.height = 0.84
			sac.radial_segments = 8
			sac.rings = 4
			part(body, sac, glow(Color(0.35, 0.9, 0.25), 1.6), Vector3(0, 0.7, 0.25))
			part(body, box(Vector3(0.2, 0.22, 0.4)), shell, Vector3(0, 0.62, -0.25))
			part(body, box(Vector3(0.1, 0.1, 0.02)), eye, Vector3(0, 0.66, -0.46))
		"juggernaut":
			# Massive armoured frame with a molten core showing through the plates.
			for leg in [leg_l, leg_r]:
				part(leg, box(Vector3(0.32, 0.9, 0.34)), shell, Vector3(0, -0.42, 0))
			part(body, box(Vector3(0.95, 0.75, 0.6)), shell, Vector3(0, 0.45, 0))
			part(body, box(Vector3(0.4, 0.3, 0.1)), eye, Vector3(0, 0.4, -0.29))
			part(body, box(Vector3(0.5, 0.2, 0.5)), shell, Vector3(-0.62, 0.8, 0), Vector3(0, 0, 0.3))
			part(body, box(Vector3(0.5, 0.2, 0.5)), shell, Vector3(0.62, 0.8, 0), Vector3(0, 0, -0.3))
			part(body, box(Vector3(0.3, 0.26, 0.3)), shell, Vector3(0, 0.95, -0.1))
			part(body, box(Vector3(0.2, 0.04, 0.02)), eye, Vector3(0, 0.96, -0.26))
			part(sword, box(Vector3(0.4, 0.4, 1.3)), shell, Vector3(0, 0, -0.7))
			part(sword, box(Vector3(0.42, 0.1, 0.3)), eye, Vector3(0, 0, -1.2))
	d["eye"] = eye
	d["mats"] = [shell]
	return d


static func flash(d: Dictionary, c: Color, energy: float = 1.6) -> void:
	for m in d.mats:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy


static func unflash(d: Dictionary) -> void:
	for m in d.mats:
		m.emission_enabled = false


static func blade_points(d: Dictionary, length: float = 1.3) -> Array:
	var s: Node3D = d.sword
	var t := s.global_transform
	return [t * Vector3(0, 0, -0.2), t * Vector3(0, 0, -length)]
