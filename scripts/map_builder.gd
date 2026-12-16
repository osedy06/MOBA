extends RefCounted
## Construye el mapa en bloques (placeholder) y la malla de navegación.
## Todo el suelo está a y = 0: bases, carriles, esquinas y núcleo son planos.

const GD := preload("res://scripts/game_data.gd")
const V := preload("res://scripts/visuals.gd")

const FLOOR_COLOR := Color(0.36, 0.37, 0.42)
const NEUTRAL_COLOR := Color(1.0, 0.65, 0.2)
const CORE_COLOR := Color(0.6, 0.35, 1.0)


static func build(parent: Node3D) -> NavigationRegion3D:
	_environment(parent)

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

	var floor_mat := V.mat(FLOOR_COLOR)
	floor_mat.metallic = 0.6
	floor_mat.roughness = 0.45

	# Carriles. Mitad cercana a cada base con bordes de su color.
	var blue: Color = GD.TEAM_COLORS[0]
	var red: Color = GD.TEAM_COLORS[1]
	for corner in [GD.LANE_TOP_CORNER, GD.LANE_BOT_CORNER]:
		_strip(region, GD.BASE_POS[0], corner, GD.LANE_WIDTH, floor_mat, blue)
		_strip(region, corner, GD.BASE_POS[1], GD.LANE_WIDTH, floor_mat, red)
		_disc(region, corner, GD.CORNER_RADIUS, floor_mat, NEUTRAL_COLOR)
		_label(region, "ZONA DE PELEA LIMPIA", corner + Vector3(0, 0.06, 0), NEUTRAL_COLOR)

	# Puentes del núcleo central hacia los carriles.
	for end in GD.BRIDGE_ENDS:
		_strip(region, Vector3.ZERO, end, GD.BRIDGE_WIDTH, floor_mat, CORE_COLOR)
		_disc(region, end, 4.0, floor_mat, NEUTRAL_COLOR)

	# Núcleo de singularidad.
	_disc(region, Vector3.ZERO, GD.CORE_RADIUS, floor_mat, CORE_COLOR)
	var core_vis := Node3D.new()
	region.add_child(core_vis)
	V.cylinder(core_vis, 3.0, 0.05, V.mat(Color(0.02, 0.0, 0.05)), Vector3(0, 0.03, 0))
	V.ring(core_vis, 3.4, 0.4, V.mat(CORE_COLOR, 4.0), Vector3(0, 0.05, 0))
	V.ring(core_vis, 6.0, 0.15, V.mat(Color(0.3, 0.7, 1.0), 2.5), Vector3(0, 0.05, 0))
	_label(region, "NÚCLEO DE SINGULARIDAD", Vector3(0, 0.06, 8.5), CORE_COLOR)

	# Bases planas (zona de colosos), idénticas para los dos equipos.
	for t in 2:
		var c: Color = GD.TEAM_COLORS[t]
		_disc(region, GD.BASE_POS[t], GD.BASE_RADIUS, floor_mat, c)
		V.ring(region, GD.BASE_RADIUS - 2.0, 0.15, V.mat(c, 2.0), GD.BASE_POS[t] + Vector3(0, 0.05, 0))

	# Plataformas de las torres.
	for s in GD.STRUCTURES:
		if s["kind"] == "torre":
			_disc(region, s["pos"], 5.0, floor_mat, GD.TEAM_COLORS[s["team"]])

	_stars(parent)
	return region


static func _environment(parent: Node3D) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.45, 0.6)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	parent.add_child(sun)


## Plataforma recta entre a y b, con bordes luminosos.
static func _strip(parent: Node3D, a: Vector3, b: Vector3, width: float, floor_mat: Material, trim: Color) -> void:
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
	V.box(body, Vector3(width, 1.0, length), floor_mat)
	var trim_mat := V.mat(trim, 1.2)
	for side in [-1.0, 1.0]:
		V.box(body, Vector3(0.18, 0.08, length - 2.0), trim_mat, Vector3(side * (width * 0.5 - 0.3), 0.53, 0))
	parent.add_child(body)


## Plataforma circular con anillo luminoso.
static func _disc(parent: Node3D, center: Vector3, radius: float, floor_mat: Material, trim: Color) -> void:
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
	cm.bottom_radius = radius * 0.85
	cm.height = 1.0
	cm.radial_segments = 48
	V.mesh(body, cm, floor_mat)
	V.ring(body, radius - 0.15, 0.25, V.mat(trim, 1.2), Vector3(0, 0.52, 0))
	parent.add_child(body)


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


static func _stars(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	sm.radial_segments = 6
	sm.rings = 3
	mm.mesh = sm
	mm.instance_count = 900
	for i in mm.instance_count:
		var p := Vector3(rng.randf_range(-260, 260), rng.randf_range(-90, -15), rng.randf_range(-260, 260))
		var s := rng.randf_range(0.4, 1.6)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := V.unshaded(Color(0.85, 0.9, 1.0))
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
