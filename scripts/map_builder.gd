extends RefCounted
## Construye el mapa y la malla de navegación.
##
## El mapa es un terreno plano (y = 0) donde se puede caminar por todas partes.
## Los carriles, puentes, núcleo y bases son caminos de piedra pintados en el terreno
## (shaders/terreno.gdshader). Entre carriles hay rocas y cristales que sirven de cobertura,
## colocados para el lado azul y espejados (x, z) -> (z, x) para el rojo, así que ningún
## equipo tiene ventaja. El núcleo tiene un muro con 4 entradas, una por puente.
## Fuera del área jugable el terreno sube en acantilados.
##
## El look sigue un pipeline de 8 pasos: modelo, color base, textura, shading,
## luces, niebla, partículas y post-proceso. Los pasos 5 a 8 están en ambience.gd.

const GD := preload("res://scripts/game_data.gd")
const V := preload("res://scripts/visuals.gd")
const Amb := preload("res://scripts/ambience.gd")
const Props := preload("res://scripts/map_props.gd")

const NEUTRAL_COLOR := Color(1.0, 0.65, 0.2)
const CORE_COLOR := Color(0.6, 0.35, 1.0)
const LAMP_COLOR := Color(1.0, 0.72, 0.42)
## Medio lado del área jugable (cuadrado centrado en el origen).
const PLAY_HALF := 72.0
## Obstáculos del lado azul (x - z <= 0): posición y radio. Los del rojo salen espejados.
## Los que están sobre la diagonal x = z se espejan sobre sí mismos.
const OBSTACLES := [
	[Vector3(-32, 0, -32), 3.5], # cuadrante superior izquierdo (diagonal)
	[Vector3(-40, 0, -25), 2.4],
	[Vector3(-25, 0, 22), 3.0], # cuadrante de la base azul
	[Vector3(-37, 0, 31), 2.4],
	[Vector3(-14, 0, 34), 2.4],
	[Vector3(32, 0, 32), 3.5], # cuadrante inferior derecho (diagonal)
	[Vector3(25, 0, 40), 2.4],
	[Vector3(-63, 0, -22), 3.0], # franjas exteriores
	[Vector3(-63, 0, 14), 2.6],
	[Vector3(0, 0, 63), 3.0],
	[Vector3(-66, 0, -66), 3.0], # esquinas exteriores (diagonal)
	[Vector3(66, 0, 66), 3.0],
]

static var _rock_mat: ShaderMaterial
static var _metal_mat: StandardMaterial3D
static var _noise_tex: NoiseTexture2D
static var _cell_tex: NoiseTexture2D


static func build(parent: Node3D) -> NavigationRegion3D:
	Amb.build(parent)
	_make_textures()

	var region := NavigationRegion3D.new()
	region.name = "Map"
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.5
	nm.agent_max_climb = 0.25
	region.navigation_mesh = nm
	parent.add_child(region)

	var deco := Node3D.new()
	deco.name = "Decoracion"
	parent.add_child(deco)

	_ground(region)
	_terrain(deco)

	# Carriles (caminos) y esquinas.
	for corner in [GD.LANE_TOP_CORNER, GD.LANE_BOT_CORNER]:
		Props.rune_circle(deco, corner, GD.CORNER_RADIUS, NEUTRAL_COLOR)
		_label(deco, "ZONA DE PELEA LIMPIA", corner + Vector3(0, 0.06, 0), NEUTRAL_COLOR)
		_corner_lamp(region, corner)

	# Entradas de los puentes.
	for end in GD.BRIDGE_ENDS:
		Props.rune_circle(deco, end, 4.0, CORE_COLOR.lerp(NEUTRAL_COLOR, 0.5))
		Amb.light(deco, end + Vector3(0, 4.0, 0), CORE_COLOR.lerp(NEUTRAL_COLOR, 0.5), 9.0, 0.9)

	# Núcleo de singularidad: muro con 4 entradas, braseros, anillos y agujero negro.
	Props.core(region, GD.CORE_RADIUS, _metal_mat)
	_label(deco, "NÚCLEO DE SINGULARIDAD", Vector3(0, 0.08, 8.5), CORE_COLOR)
	Amb.core_effects(deco, Vector3.ZERO, CORE_COLOR)

	# Bases planas (zona de colosos), idénticas para los dos equipos.
	for t in 2:
		var c: Color = GD.TEAM_COLORS[t]
		V.ring(deco, GD.BASE_RADIUS - 0.3, 0.25, V.mat(c, 1.6), GD.BASE_POS[t] + Vector3(0, 0.04, 0))
		V.ring(deco, GD.BASE_RADIUS - 2.0, 0.15, V.mat(c, 2.0), GD.BASE_POS[t] + Vector3(0, 0.04, 0))
		Props.rune_circle(deco, GD.BASE_POS[t], 11.0, c)
		Amb.light(deco, GD.BASE_POS[t] + Vector3(0, 14.0, 0), c, 30.0, 0.9)
		Amb.base_particles(deco, GD.BASE_POS[t], GD.BASE_RADIUS, t)
	_base_pylons(region)

	# Plazas de las torres.
	for s in GD.STRUCTURES:
		if s["kind"] == "torre":
			var c: Color = GD.TEAM_COLORS[s["team"]]
			Props.rune_circle(deco, s["pos"], 5.0, c)
			Amb.light(deco, s["pos"] + Vector3(0, 7.0, 0), c, 13.0, 1.4)

	# Rocas y cristales entre carriles (cobertura), espejados.
	for o in OBSTACLES:
		var p: Vector3 = o[0]
		_obstacle(region, p, o[1], 0)
		var m := Vector3(p.z, 0, p.x)
		if not m.is_equal_approx(p):
			_obstacle(region, m, o[1], 1)

	return region


static func _make_textures() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 5
	noise.frequency = 0.012
	noise.seed = 7
	_noise_tex = NoiseTexture2D.new()
	_noise_tex.width = 512
	_noise_tex.height = 512
	_noise_tex.seamless = true
	_noise_tex.generate_mipmaps = true
	_noise_tex.noise = noise

	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.frequency = 0.02
	cells.fractal_type = FastNoiseLite.FRACTAL_NONE
	cells.domain_warp_enabled = true
	cells.domain_warp_amplitude = 18.0
	cells.seed = 3
	_cell_tex = NoiseTexture2D.new()
	_cell_tex.width = 512
	_cell_tex.height = 512
	_cell_tex.seamless = true
	_cell_tex.generate_mipmaps = true
	_cell_tex.noise = cells

	_rock_mat = ShaderMaterial.new()
	_rock_mat.shader = load("res://shaders/roca.gdshader")
	_rock_mat.set_shader_parameter("noise_tex", _noise_tex)
	_rock_mat.set_shader_parameter("cell_tex", _cell_tex)

	_metal_mat = V.mat(Color(0.2, 0.2, 0.23))
	_metal_mat.metallic = 0.85
	_metal_mat.roughness = 0.35


## Suelo caminable: una sola caja plana que cubre toda el área jugable.
static func _ground(region: Node3D) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(PLAY_HALF * 2.0, 1.0, PLAY_HALF * 2.0)
	shape.shape = bs
	body.add_child(shape)
	region.add_child(body)


## Malla visual del terreno: plana dentro del área jugable, acantilados afuera.
## Del lado de la cámara (z positivo) los acantilados son bajos para no tapar la vista.
static func _terrain(parent: Node3D) -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	noise.fractal_octaves = 4
	noise.seed = 11
	var half := 150.0
	var step := 2.5
	var n := int(half * 2.0 / step)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in n + 1:
		for ix in n + 1:
			var x := -half + ix * step
			var z := -half + iz * step
			st.set_uv(Vector2(x, z))
			st.add_vertex(Vector3(x, _height(x, z, noise), z))
	for iz in n:
		for ix in n:
			var i := iz * (n + 1) + ix
			st.add_index(i)
			st.add_index(i + 1)
			st.add_index(i + n + 1)
			st.add_index(i + 1)
			st.add_index(i + n + 2)
			st.add_index(i + n + 1)
	st.generate_normals()
	var mesh := st.commit()

	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terreno.gdshader")
	m.set_shader_parameter("noise_tex", _noise_tex)
	m.set_shader_parameter("cell_tex", _cell_tex)
	m.set_shader_parameter("blue_color", GD.TEAM_COLORS[0])
	m.set_shader_parameter("red_color", GD.TEAM_COLORS[1])
	m.set_shader_parameter("core_color", CORE_COLOR)
	var segs := PackedVector4Array()
	var hws := PackedFloat32Array()
	for corner in [GD.LANE_TOP_CORNER, GD.LANE_BOT_CORNER]:
		for pair in [[GD.BASE_POS[0], corner], [corner, GD.BASE_POS[1]]]:
			segs.append(Vector4(pair[0].x, pair[0].z, pair[1].x, pair[1].z))
			hws.append(GD.LANE_WIDTH * 0.5)
	for end in GD.BRIDGE_ENDS:
		segs.append(Vector4(0, 0, end.x, end.z))
		hws.append(GD.BRIDGE_WIDTH * 0.5)
	var circs := PackedVector3Array()
	circs.append(Vector3(0, 0, GD.CORE_RADIUS))
	for t in 2:
		circs.append(Vector3(GD.BASE_POS[t].x, GD.BASE_POS[t].z, GD.BASE_RADIUS))
	for corner in [GD.LANE_TOP_CORNER, GD.LANE_BOT_CORNER]:
		circs.append(Vector3(corner.x, corner.z, GD.CORNER_RADIUS))
	for end in GD.BRIDGE_ENDS:
		circs.append(Vector3(end.x, end.z, 4.0))
	for s in GD.STRUCTURES:
		if s["kind"] == "torre":
			circs.append(Vector3(s["pos"].x, s["pos"].z, 5.0))
	m.set_shader_parameter("seg_count", segs.size())
	m.set_shader_parameter("segs", segs)
	m.set_shader_parameter("seg_hw", hws)
	m.set_shader_parameter("circ_count", circs.size())
	m.set_shader_parameter("circs", circs)

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	parent.add_child(mi)


static func _height(x: float, z: float, noise: FastNoiseLite) -> float:
	var d: float = max(abs(x), abs(z)) - (PLAY_HALF + 2.0)
	if d <= 0.0:
		return 0.0
	var h: float = pow(d, 1.25) * 0.55 + (noise.get_noise_2d(x, z) * 0.5 + 0.5) * min(d, 10.0) * 0.9
	return h * lerp(1.0, 0.12, smoothstep(55.0, 85.0, z))


## Roca con cristales: bloquea el paso (tiene colisión) y sirve para esconderse.
## Lado 0 = azul (cristales cuánticos), 1 = rojo (cristales de forja). En la diagonal, violeta.
static func _obstacle(region: Node3D, pos: Vector3, radius: float, side: int) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = radius
	cs.height = 3.0
	shape.shape = cs
	shape.position.y = 1.5
	body.add_child(shape)
	region.add_child(body)
	var on_diag: bool = absf(pos.x - pos.z) < 0.5
	var c: Color = CORE_COLOR if on_diag else (Props.QUANTUM if side == 0 else Props.FORGE)
	var rm := model(body, "roca_" + ("nucleo" if on_diag else ("azul" if side == 0 else "rojo")))
	if rm:
		rm.scale = Vector3.ONE * radius
		# Espejo: el obstáculo rojo gira igual que el azul visto desde el otro lado.
		rm.rotation.y = (pos.x * 0.37 + pos.z * 0.61) if side == 0 else (pos.z * 0.37 + pos.x * 0.61)
		Amb.light(body, Vector3(0, radius + 1.5, 0), c, radius * 3.0, 0.8)
		return
	# La misma semilla para un obstáculo y su espejo: misma forma.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(minf(pos.x, pos.z) * 131.0 + maxf(pos.x, pos.z) * 71.0 + 100000.0)
	for k in 4:
		var sm := SphereMesh.new()
		sm.radial_segments = 8
		sm.rings = 5
		var a := TAU * k / 4.0 + rng.randf() * 0.8
		var off := Vector3(cos(a), 0, sin(a)) * radius * (0.35 if k > 0 else 0.0)
		var r := radius * (0.85 if k == 0 else rng.randf_range(0.45, 0.6))
		var mi := V.mesh(body, sm, _rock_mat, off + Vector3(0, r * 0.45, 0))
		mi.scale = Vector3(r, r * rng.randf_range(0.8, 1.3), r)
		mi.rotation.y = rng.randf() * TAU
	var cm := V.mat(c, 2.4)
	var crystals := 3 + int(radius)
	for k in crystals:
		var cr := CylinderMesh.new()
		cr.top_radius = 0.0
		cr.bottom_radius = rng.randf_range(0.25, 0.45) * radius / 2.5
		cr.height = rng.randf_range(1.6, 3.6) * radius / 2.5
		cr.radial_segments = 6
		var a := rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, radius * 0.6)
		var mi := V.mesh(body, cr, cm, p + Vector3(0, radius * 0.6 + cr.height * 0.35, 0))
		mi.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))
	Amb.light(body, Vector3(0, radius + 1.5, 0), c, radius * 3.0, 0.8)


## Pilones de energía alrededor de cada base. Se colocan para el azul y se espejan.
static func _base_pylons(region: Node3D) -> void:
	var angles := [45.0, 90.0, 135.0, 180.0, 225.0, 315.0] # sin tapar la salida de los carriles (0 y 270)
	for t in 2:
		for a in angles:
			var off := Vector3(cos(deg_to_rad(a)), 0, sin(deg_to_rad(a))) * (GD.BASE_RADIUS + 2.6)
			var p: Vector3 = GD.BASE_POS[0] + off
			if t == 1:
				p = Vector3(p.z, p.y, p.x)
			_pylon(region, p, t)


static func _pylon(region: Node3D, pos: Vector3, team: int) -> void:
	var c: Color = GD.TEAM_COLORS[team]
	var n := _solid(region, pos, 0.8, 4.0)
	if model(n, "pilon_" + ("azul" if team == 0 else "rojo"), 0.7):
		Amb.light(n, Vector3(0, 4.6, 0), c, 10.0, 1.1)
		return
	V.cylinder(n, 1.0, 0.5, _metal_mat, Vector3(0, 0.25, 0), 0.8)
	V.cylinder(n, 0.28, 3.2, _metal_mat, Vector3(0, 2.1, 0), 0.18)
	V.ring(n, 0.55, 0.1, V.mat(c, 2.5), Vector3(0, 1.4, 0))
	Props.pylon_top(n, Vector3(0, 3.7, 0), team, _metal_mat)
	Amb.light(n, Vector3(0, 4.6, 0), c, 10.0, 1.1)


## "Farol" de la esquina: poste por fuera del disco con un brazo que cuelga sobre la pelea.
static func _corner_lamp(region: Node3D, corner: Vector3) -> void:
	var out := Vector3(corner.x, 0, corner.z).normalized()
	var n := _solid(region, corner + out * (GD.CORNER_RADIUS + 1.6), 0.7, 6.5)
	n.rotation.y = atan2(-out.x, -out.z)
	V.cylinder(n, 1.0, 0.5, _metal_mat, Vector3(0, 0.25, 0))
	V.cylinder(n, 0.22, 6.5, _metal_mat, Vector3(0, 3.25, 0), 0.15)
	V.box(n, Vector3(0.18, 0.18, 5.2), _metal_mat, Vector3(0, 6.4, 2.5))
	V.cylinder(n, 0.6, 0.35, _metal_mat, Vector3(0, 6.2, 5.0), 0.2)
	V.cylinder(n, 0.5, 0.06, V.mat(LAMP_COLOR, 4.0), Vector3(0, 6.0, 5.0))
	Amb.light(n, Vector3(0, 5.6, 5.0), LAMP_COLOR, 20.0, 6.0, true)


## Instancia un modelo de assets/modelos (hecho con tools/blender/modelos.py), o null si no está.
## Pone fuego en los vacíos "fuego*" y el material con vetas en las mallas "roca*".
static func model(parent: Node3D, name: String, fire_size := 1.0) -> Node3D:
	var path := "res://assets/modelos/%s.glb" % name
	if not ResourceLoader.exists(path):
		return null
	var m: Node3D = load(path).instantiate()
	parent.add_child(m)
	for n in m.find_children("fuego*", "Node3D", true, false):
		Amb.fire(n, Vector3.ZERO, fire_size)
	if _rock_mat:
		for n in m.find_children("roca*", "MeshInstance3D", true, false):
			n.material_override = _rock_mat
	return m


## Nodo con colisión cilíndrica pequeña (postes, pilones) para que no se atraviese.
static func _solid(region: Node3D, pos: Vector3, radius: float, height: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = radius
	cs.height = height
	shape.shape = cs
	shape.position.y = height * 0.5
	body.add_child(shape)
	region.add_child(body)
	return body


static func _label(parent: Node3D, text: String, pos: Vector3, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.rotation_degrees = Vector3(-90, 0, 0)
	l.font_size = 64
	l.pixel_size = 0.01
	l.modulate = Color(color, 0.55)
	l.outline_size = 0
	l.shaded = false
	parent.add_child(l)
