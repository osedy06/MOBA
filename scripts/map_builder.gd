extends RefCounted
## Construye el mapa y la malla de navegación.
## Todo el suelo jugable está a y = 0: bases, carriles, esquinas y núcleo son planos.
## Lo decorativo (cascos rocosos, postes, cristales, luces) va por debajo o por fuera
## de las plataformas y no tiene colisión, así que no toca la navegación ni el balance.
##
## El look sigue un pipeline de 8 pasos: modelo, color base, textura, shading,
## luces, niebla, partículas (en vez de lluvia, polvo estelar y chispas) y post-proceso.
## Los pasos 5 a 8 están en ambience.gd.

const GD := preload("res://scripts/game_data.gd")
const V := preload("res://scripts/visuals.gd")
const Amb := preload("res://scripts/ambience.gd")

const NEUTRAL_COLOR := Color(1.0, 0.65, 0.2)
const CORE_COLOR := Color(0.6, 0.35, 1.0)
const LAMP_COLOR := Color(1.0, 0.72, 0.42)

static var _floor_mat: ShaderMaterial
static var _rock_mat: ShaderMaterial
static var _metal_mat: StandardMaterial3D


static func build(parent: Node3D) -> NavigationRegion3D:
	Amb.build(parent)
	_make_materials()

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

	# Carriles. Mitad cercana a cada base con bordes de su color.
	var blue: Color = GD.TEAM_COLORS[0]
	var red: Color = GD.TEAM_COLORS[1]
	for corner in [GD.LANE_TOP_CORNER, GD.LANE_BOT_CORNER]:
		_strip(region, GD.BASE_POS[0], corner, GD.LANE_WIDTH, blue)
		_strip(region, corner, GD.BASE_POS[1], GD.LANE_WIDTH, red)
		_disc(region, corner, GD.CORNER_RADIUS, NEUTRAL_COLOR, NEUTRAL_COLOR)
		_label(region, "ZONA DE PELEA LIMPIA", corner + Vector3(0, 0.06, 0), NEUTRAL_COLOR)
		_corner_lamp(deco, corner)

	# Puentes del núcleo central hacia los carriles.
	for end in GD.BRIDGE_ENDS:
		_strip(region, Vector3.ZERO, end, GD.BRIDGE_WIDTH, CORE_COLOR)
		_disc(region, end, 4.0, NEUTRAL_COLOR, CORE_COLOR)
		Amb.light(deco, end + Vector3(0, 4.0, 0), CORE_COLOR.lerp(NEUTRAL_COLOR, 0.5), 9.0, 0.9)

	# Núcleo de singularidad.
	_disc(region, Vector3.ZERO, GD.CORE_RADIUS, CORE_COLOR, CORE_COLOR)
	var core_vis := Node3D.new()
	region.add_child(core_vis)
	V.cylinder(core_vis, 3.0, 0.05, V.mat(Color(0.0, 0.0, 0.0)), Vector3(0, 0.03, 0))
	V.ring(core_vis, 3.4, 0.4, V.mat(CORE_COLOR, 4.0), Vector3(0, 0.05, 0))
	V.ring(core_vis, 6.0, 0.15, V.mat(Color(0.3, 0.7, 1.0), 2.5), Vector3(0, 0.05, 0))
	_label(region, "NÚCLEO DE SINGULARIDAD", Vector3(0, 0.06, 8.5), CORE_COLOR)
	Amb.core_effects(deco, Vector3.ZERO, CORE_COLOR)

	# Bases planas (zona de colosos), idénticas para los dos equipos.
	for t in 2:
		var c: Color = GD.TEAM_COLORS[t]
		_disc(region, GD.BASE_POS[t], GD.BASE_RADIUS, c, c)
		V.ring(region, GD.BASE_RADIUS - 2.0, 0.15, V.mat(c, 2.0), GD.BASE_POS[t] + Vector3(0, 0.05, 0))
		Amb.light(deco, GD.BASE_POS[t] + Vector3(0, 14.0, 0), c, 30.0, 0.9)
		Amb.base_particles(deco, GD.BASE_POS[t], GD.BASE_RADIUS, t)
	_base_pylons(deco)

	# Plataformas de las torres.
	for s in GD.STRUCTURES:
		if s["kind"] == "torre":
			var c: Color = GD.TEAM_COLORS[s["team"]]
			_disc(region, s["pos"], 5.0, c, c)
			Amb.light(deco, s["pos"] + Vector3(0, 7.0, 0), c, 13.0, 1.4)

	return region


static func _make_materials() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 5
	noise.frequency = 0.012
	noise.seed = 7
	var noise_tex := NoiseTexture2D.new()
	noise_tex.width = 512
	noise_tex.height = 512
	noise_tex.seamless = true
	noise_tex.generate_mipmaps = true
	noise_tex.noise = noise

	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.frequency = 0.02
	cells.fractal_type = FastNoiseLite.FRACTAL_NONE
	cells.domain_warp_enabled = true
	cells.domain_warp_amplitude = 18.0
	cells.seed = 3
	var cell_tex := NoiseTexture2D.new()
	cell_tex.width = 512
	cell_tex.height = 512
	cell_tex.seamless = true
	cell_tex.generate_mipmaps = true
	cell_tex.noise = cells

	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = load("res://shaders/piso.gdshader")
	_floor_mat.set_shader_parameter("noise_tex", noise_tex)
	_floor_mat.set_shader_parameter("cell_tex", cell_tex)
	_floor_mat.set_shader_parameter("blue_color", GD.TEAM_COLORS[0])
	_floor_mat.set_shader_parameter("red_color", GD.TEAM_COLORS[1])
	_floor_mat.set_shader_parameter("core_color", CORE_COLOR)

	_rock_mat = ShaderMaterial.new()
	_rock_mat.shader = load("res://shaders/roca.gdshader")
	_rock_mat.set_shader_parameter("noise_tex", noise_tex)
	_rock_mat.set_shader_parameter("cell_tex", cell_tex)

	_metal_mat = V.mat(Color(0.16, 0.17, 0.2))
	_metal_mat.metallic = 0.85
	_metal_mat.roughness = 0.35


## Plataforma recta entre a y b, con bordes luminosos y casco por debajo.
static func _strip(parent: Node3D, a: Vector3, b: Vector3, width: float, trim: Color) -> void:
	var dir := (b - a)
	var length := dir.length()
	var yaw := atan2(dir.x, dir.z)
	var body := StaticBody3D.new()
	body.position = (a + b) * 0.5 + Vector3(0, -0.5, 0)
	body.rotation.y = yaw
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(width, 1.0, length)
	shape.shape = bs
	body.add_child(shape)
	V.box(body, Vector3(width, 1.0, length), _floor_mat)
	# Casco: vigas metálicas y roca escalonada hacia abajo.
	V.box(body, Vector3(width * 0.9, 0.6, length - 1.0), _metal_mat, Vector3(0, -0.8, 0))
	V.box(body, Vector3(width * 0.65, 1.6, length - 3.0), _rock_mat, Vector3(0, -1.9, 0))
	V.box(body, Vector3(width * 0.35, 1.6, length - 7.0), _rock_mat, Vector3(0, -3.4, 0))
	# Bordes luminosos y canto metálico.
	var trim_mat := V.mat(trim, 1.4)
	for side in [-1.0, 1.0]:
		V.box(body, Vector3(0.18, 0.08, length - 2.0), trim_mat, Vector3(side * (width * 0.5 - 0.3), 0.53, 0))
		V.box(body, Vector3(0.25, 0.3, length), _metal_mat, Vector3(side * (width * 0.5 + 0.05), 0.35, 0))
	parent.add_child(body)


## Plataforma circular con anillo luminoso y casco rocoso flotante.
static func _disc(parent: Node3D, center: Vector3, radius: float, trim: Color, crystal: Color) -> void:
	var body := StaticBody3D.new()
	body.position = center + Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = radius
	cs.height = 1.0
	shape.shape = cs
	body.add_child(shape)
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius * 0.92
	cm.height = 1.0
	cm.radial_segments = 64
	V.mesh(body, cm, _floor_mat)
	V.ring(body, radius - 0.15, 0.25, V.mat(trim, 1.4), Vector3(0, 0.52, 0))
	V.ring(body, radius + 0.05, 0.3, _metal_mat, Vector3(0, 0.3, 0))
	# Roca invertida, como una isla flotante, con un cristal de energía en la punta.
	var h := clampf(radius * 0.75, 3.0, 12.0)
	var rock := CylinderMesh.new()
	rock.top_radius = radius * 0.9
	rock.bottom_radius = radius * 0.12
	rock.height = h
	rock.radial_segments = 14
	rock.rings = 3
	V.mesh(body, rock, _rock_mat, Vector3(0, -0.5 - h * 0.5, 0))
	var tip := CylinderMesh.new()
	tip.top_radius = radius * 0.12
	tip.bottom_radius = 0.0
	tip.height = h * 0.35
	tip.radial_segments = 6
	V.mesh(body, tip, V.mat(crystal, 3.0), Vector3(0, -0.5 - h - h * 0.175, 0))
	parent.add_child(body)


## Pilones de energía alrededor de cada base, por fuera de la zona jugable.
## Se colocan para el azul y se espejan (x, z) -> (z, x) para el rojo.
static func _base_pylons(parent: Node3D) -> void:
	var angles := [45.0, 90.0, 135.0, 180.0, 225.0, 315.0] # sin tapar la salida de los carriles (0 y 270)
	for t in 2:
		var c: Color = GD.TEAM_COLORS[t]
		for a in angles:
			var off := Vector3(cos(deg_to_rad(a)), 0, sin(deg_to_rad(a))) * (GD.BASE_RADIUS + 2.6)
			var p: Vector3 = GD.BASE_POS[0] + off
			if t == 1:
				p = Vector3(p.z, p.y, p.x)
			_pylon(parent, p, c)


static func _pylon(parent: Node3D, pos: Vector3, c: Color) -> void:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	V.cylinder(n, 1.3, 0.5, _metal_mat, Vector3(0, -0.3, 0), 1.1)
	var rock := CylinderMesh.new()
	rock.top_radius = 1.2
	rock.bottom_radius = 0.1
	rock.height = 3.0
	rock.radial_segments = 7
	V.mesh(n, rock, _rock_mat, Vector3(0, -2.05, 0))
	V.cylinder(n, 0.28, 3.6, _metal_mat, Vector3(0, 1.75, 0), 0.18)
	V.ring(n, 0.55, 0.1, V.mat(c, 2.5), Vector3(0, 1.2, 0))
	var crystal := V.sphere(n, 0.42, V.mat(c, 2.2), Vector3(0, 3.9, 0))
	crystal.scale = Vector3(0.8, 1.6, 0.8)
	Amb.light(n, Vector3(0, 4.2, 0), c, 10.0, 1.1)


## "Farol" de la esquina: poste por fuera del disco con un brazo que cuelga sobre la pelea.
static func _corner_lamp(parent: Node3D, corner: Vector3) -> void:
	var out := Vector3(corner.x, 0, corner.z).normalized()
	var n := Node3D.new()
	n.position = corner + out * (GD.CORNER_RADIUS + 1.6)
	n.rotation.y = atan2(-out.x, -out.z)
	parent.add_child(n)
	V.cylinder(n, 1.0, 0.5, _metal_mat, Vector3(0, -0.25, 0))
	V.cylinder(n, 0.22, 6.5, _metal_mat, Vector3(0, 3.0, 0), 0.15)
	V.box(n, Vector3(0.18, 0.18, 5.2), _metal_mat, Vector3(0, 6.2, 2.5))
	V.cylinder(n, 0.6, 0.35, _metal_mat, Vector3(0, 6.0, 5.0), 0.2)
	V.cylinder(n, 0.5, 0.06, V.mat(LAMP_COLOR, 4.0), Vector3(0, 5.8, 5.0))
	Amb.light(n, Vector3(0, 5.4, 5.0), LAMP_COLOR, 20.0, 6.0, true)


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
