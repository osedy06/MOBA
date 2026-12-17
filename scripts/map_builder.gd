extends RefCounted
## Construye el mapa y la malla de navegación.
##
## Mapa de 5 carriles del boceto de Edu (ver game_data.gd). El escenario visual sale de
## Blender: assets/mapa/mapa_terreno.glb, hecho con tools/blender/mapa_terreno.py (terreno,
## caminos, bases, coliseo, guaridas de jefe, zonas de pelea, bosque, ruinas, acantilados).
## El mismo script exporta assets/mapa/mapa_colisiones.json con lo que bloquea el paso
## (árboles, rocas, muros, columnas). Con eso y un piso en forma de elipse se hornea la
## navegación: fuera del camino también se camina, pero no se atraviesan árboles ni muros.
##
## Las luces, la niebla y el post-proceso están en ambience.gd.

const GD := preload("res://scripts/game_data.gd")
const V := preload("res://scripts/visuals.gd")
const Amb := preload("res://scripts/ambience.gd")

const MAP_SCENE := "res://assets/mapa/mapa_terreno.glb"
const COLLISIONS := "res://assets/mapa/mapa_colisiones.json"
## Partes del .glb que se ocultan porque en el juego ahí está el coloso.
const HIDDEN_PARTS := ["Cristal", "Esquirla", "Pedestal"]
const FIGHT_COLOR := Color(1.0, 0.75, 0.35)
const BOSS_COLOR := Color(1.0, 0.4, 0.1)
const ARENA_COLOR := Color(0.45, 0.7, 1.0)



static func build(parent: Node3D) -> NavigationRegion3D:
	Amb.build(parent)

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

	_ground(region)
	_blockers(region)

	var deco := Node3D.new()
	deco.name = "Decoracion"
	parent.add_child(deco)
	_scenery(deco)

	for t in 2:
		var c: Color = GD.TEAM_COLORS[t]
		Amb.light(deco, GD.BASE_POS[t] + Vector3(0, 14.0, 0), c, 30.0, 0.9)
		Amb.base_particles(deco, GD.BASE_POS[t], GD.BASE_RADIUS, t)
	for s in GD.STRUCTURES:
		if s["kind"] == "torre":
			Amb.light(deco, s["pos"] + Vector3(0, 7.0, 0), GD.TEAM_COLORS[s["team"]], 13.0, 1.2)
	for z in GD.FIGHT_ZONES:
		_label(deco, "ZONA DE PELEA", z + Vector3(0, 0.15, 0), FIGHT_COLOR)
	for b in GD.BOSS_LAIRS:
		_label(deco, "GUARIDA DE JEFE", b + Vector3(0, 0.15, 0), BOSS_COLOR)
		Amb.light(deco, b + Vector3(0, 3.0, 0), BOSS_COLOR, 12.0, 2.0)
	_label(deco, "ARENA  ·  JEFE FINAL", Vector3(0, 0.6, 6.5), ARENA_COLOR)
	Amb.light(deco, Vector3(0, 9.0, 0), ARENA_COLOR, 24.0, 1.0)
	return region


## Piso caminable: un abanico de triángulos con forma de elipse (la zona jugable).
static func _ground(region: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Piso"
	var faces := PackedVector3Array()
	var n := 96
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		faces.append(Vector3.ZERO)
		faces.append(Vector3(cos(a0) * GD.PLAY_A, 0, sin(a0) * GD.PLAY_B))
		faces.append(Vector3(cos(a1) * GD.PLAY_A, 0, sin(a1) * GD.PLAY_B))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	region.add_child(body)


## Árboles, rocas, muros y columnas del escenario: no se atraviesan.
static func _blockers(region: Node3D) -> void:
	if not FileAccess.file_exists(COLLISIONS):
		push_warning("Falta %s: el mapa queda sin obstáculos." % COLLISIONS)
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COLLISIONS))
	var body := StaticBody3D.new()
	body.name = "Obstaculos"
	region.add_child(body)
	for c in data["circles"]:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = c[2]
		cyl.height = 3.0
		cs.shape = cyl
		cs.position = Vector3(c[0], 1.5, c[1])
		body.add_child(cs)
	for b in data["boxes"]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(b[2] * 2.0, 3.0, b[3] * 2.0)
		cs.shape = box
		cs.position = Vector3(b[0], 1.5, b[1])
		cs.rotation.y = b[4]
		body.add_child(cs)


## Escenario de Blender, con luz cálida en cada antorcha.
static func _scenery(parent: Node3D) -> void:
	if not ResourceLoader.exists(MAP_SCENE):
		push_warning("Falta %s: se ve solo el piso." % MAP_SCENE)
		var m := PlaneMesh.new()
		m.size = Vector2(GD.PLAY_A * 2.0, GD.PLAY_B * 2.0)
		V.mesh(parent, m, V.mat(Color(0.2, 0.35, 0.15)))
		return
	var scene: Node3D = load(MAP_SCENE).instantiate()
	scene.name = "Escenario"
	parent.add_child(scene)
	var lit := 0
	var fixed := {}
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var nm := String(n.name)
		_fix_materials(n, nm == "Terreno", fixed)
		for p in HIDDEN_PARTS:
			if nm.begins_with(p):
				n.visible = false
		if nm.begins_with("Llama") and lit < 80:
			lit += 1
			var o := Amb.light(parent, n.global_position + Vector3(0, 0.8, 0), Color(1.0, 0.65, 0.3), 7.0, 1.4)
			o.shadow_enabled = false


## Ajusta los materiales del .glb: el terreno usa los colores por vértice (pasto, tierra,
## piedra) y los brillos se bajan para que el glow de Godot no los queme. La lava de las
## guaridas viene como blanco plano del .glb y se pinta naranja.
static func _fix_materials(mi: MeshInstance3D, terrain: bool, fixed: Dictionary) -> void:
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if m == null or fixed.has(m):
			continue
		fixed[m] = true
		if terrain:
			m.vertex_color_use_as_albedo = true
			m.albedo_color = Color.WHITE
		if m.emission_enabled:
			if m.resource_name.begins_with("Lava"):
				m.albedo_color = Color(0.12, 0.04, 0.02)
				m.emission = Color(1.0, 0.32, 0.05)
				m.emission_energy_multiplier = 1.6
			else:
				m.emission_energy_multiplier = minf(m.emission_energy_multiplier, 1.5)


## Instancia un modelo de assets/modelos (hecho con tools/blender/modelos.py), o null si no está.
## Pone fuego en los vacíos "fuego*".
static func model(parent: Node3D, name: String, fire_size := 1.0) -> Node3D:
	var path := "res://assets/modelos/%s.glb" % name
	if not ResourceLoader.exists(path):
		return null
	var m: Node3D = load(path).instantiate()
	parent.add_child(m)
	for n in m.find_children("fuego*", "Node3D", true, false):
		Amb.fire(n, Vector3.ZERO, fire_size)
	return m


static func _label(parent: Node3D, text: String, pos: Vector3, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.rotation_degrees = Vector3(-90, 0, 0)
	l.font_size = 64
	l.pixel_size = 0.012
	l.modulate = Color(color, 0.6)
	l.outline_size = 8
	l.shaded = false
	parent.add_child(l)
