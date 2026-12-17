extends RefCounted
## Piezas decorativas del estilo del concept art: muros de borde con franjas de luz,
## barandas en los puentes, círculos de runas, muro y braseros del núcleo, agujero negro,
## cristales y púas de forja en las bases, asteroides y cascadas de energía.
## Nada de esto tiene colisión: el área jugable sigue siendo la misma.

const GD := preload("res://scripts/game_data.gd")
const V := preload("res://scripts/visuals.gd")
const Amb := preload("res://scripts/ambience.gd")

const FORGE := Color(1.0, 0.45, 0.12)
const QUANTUM := Color(0.3, 0.8, 1.0)


## Círculo de runas en el piso (anillos concéntricos y marcas).
static func rune_circle(parent: Node3D, center: Vector3, radius: float, color: Color) -> void:
	var n := Node3D.new()
	n.position = center + Vector3(0, 0.04, 0)
	parent.add_child(n)
	var m := V.mat(color, 1.8)
	V.ring(n, radius * 0.62, 0.12, m)
	V.ring(n, radius * 0.34, 0.1, m)
	var ticks := 16
	for i in ticks:
		var a := TAU * i / ticks
		var t := V.box(n, Vector3(0.14, 0.03, 0.9 if i % 2 == 0 else 0.45), m, Vector3(cos(a), 0, sin(a)) * radius * 0.48)
		t.rotation.y = -a + PI * 0.5


## Muro segmentado en círculo con huecos en las direcciones dadas. Tiene colisión:
## sólo se entra por los huecos.
static func ring_wall(parent: Node3D, center: Vector3, r: float, height: float, gaps: Array, gap_deg: float, metal: Material, glow_color: Color) -> void:
	var step := 9.0
	var glow := V.mat(glow_color, 2.0)
	var a := 0.0
	while a < 360.0:
		var dir := Vector3(cos(deg_to_rad(a)), 0, sin(deg_to_rad(a)))
		var blocked := false
		for g in gaps:
			if rad_to_deg(dir.angle_to(g)) < gap_deg:
				blocked = true
		if not blocked:
			var w := 2.0 * r * sin(deg_to_rad(step * 0.5)) + 0.08
			var body := StaticBody3D.new()
			body.position = center + dir * r
			body.rotation.y = atan2(dir.x, dir.z)
			var shape := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(w, height, 0.9)
			shape.shape = bs
			shape.position.y = height * 0.5
			body.add_child(shape)
			parent.add_child(body)
			V.box(body, Vector3(w, height, 0.9), metal, Vector3(0, height * 0.5, 0))
			V.box(body, Vector3(w * 0.8, 0.12, 0.05), glow, Vector3(0, height * 0.6, 0.47))
			V.box(body, Vector3(w * 0.8, 0.12, 0.05), glow, Vector3(0, height * 0.6, -0.47))
		a += step


## Núcleo: muro con huecos para el carril central y los puentes, braseros, anillos y agujero negro animado.
static func core(parent: Node3D, radius: float, metal: Material) -> void:
	var gaps := []
	for g in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		gaps.append(Vector3(g.x, 0, g.z).normalized())
	ring_wall(parent, Vector3.ZERO, radius + 0.6, 1.4, gaps, 14.0, metal, FORGE)
	# Braseros: dos entre cada par de puentes (los ángulos salen espejados solos).
	var angles := []
	for g in gaps:
		angles.append(atan2(g.z, g.x))
	angles.sort()
	for i in angles.size():
		var a0: float = angles[i]
		var a1: float = angles[(i + 1) % angles.size()] + (TAU if i == angles.size() - 1 else 0.0)
		for f in [1.0 / 3.0, 2.0 / 3.0]:
			var a: float = lerp(a0, a1, f)
			var p := Vector3(cos(a), 0, sin(a)) * (radius + 0.6)
			brazier(parent, p + Vector3(0, 1.4, 0), metal, f < 0.5)
	# Anillos de color en el piso: azul hacia la base azul, naranja hacia la roja.
	V.ring(parent, radius * 0.72, 0.14, V.mat(QUANTUM, 2.0), Vector3(0, 0.05, 0))
	V.ring(parent, radius * 0.82, 0.14, V.mat(FORGE, 2.0), Vector3(0, 0.05, 0))
	# Agujero negro con disco de acreción girando.
	var plane := PlaneMesh.new()
	plane.size = Vector2(13.0, 13.0)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/agujero.gdshader")
	var mi := V.mesh(parent, plane, m, Vector3(0, 0.07, 0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func brazier(parent: Node3D, pos: Vector3, metal: Material, with_light: bool) -> void:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	if with_light:
		Amb.light(n, Vector3(0, 2.2, 0), FORGE, 9.0, 1.8, true)
	var path := "res://assets/modelos/brasero.glb"
	if ResourceLoader.exists(path):
		var m: Node3D = load(path).instantiate()
		n.add_child(m)
		for f in m.find_children("fuego*", "Node3D", true, false):
			Amb.fire(f, Vector3.ZERO, 1.0)
		return
	V.cylinder(n, 0.35, 1.0, metal, Vector3(0, 0.3, 0), 0.25)
	V.cylinder(n, 0.3, 0.4, metal, Vector3(0, 0.95, 0), 0.65)
	V.cylinder(n, 0.55, 0.06, V.mat(FORGE, 5.0), Vector3(0, 1.14, 0))
	Amb.fire(n, Vector3(0, 1.2, 0), 1.0)


## Remate de cada pilón de base: racimo de cristales (azul) o púas de forja (rojo).
static func pylon_top(parent: Node3D, pos: Vector3, team: int, metal: Material) -> void:
	var c: Color = GD.TEAM_COLORS[team]
	if team == 0:
		var m := V.mat(QUANTUM, 2.4)
		for k in 3:
			var cr := CylinderMesh.new()
			cr.top_radius = 0.0
			cr.bottom_radius = 0.32 - k * 0.06
			cr.height = 2.4 - k * 0.5
			cr.radial_segments = 6
			var mi := V.mesh(parent, cr, m, pos + Vector3((k - 1) * 0.3, cr.height * 0.5, (k % 2) * 0.25 - 0.1))
			mi.rotation_degrees = Vector3((k - 1) * 14.0, k * 40.0, (1 - k) * 12.0)
	else:
		for k in 3:
			var sp := CylinderMesh.new()
			sp.top_radius = 0.0
			sp.bottom_radius = 0.28
			sp.height = 2.2 - k * 0.4
			sp.radial_segments = 5
			var mi := V.mesh(parent, sp, metal, pos + Vector3((k - 1) * 0.35, sp.height * 0.5, 0))
			mi.rotation_degrees = Vector3(0, 0, (1 - k) * 22.0)
		V.sphere(parent, 0.3, V.mat(FORGE, 4.0), pos + Vector3(0, 0.3, 0))
		Amb.fire(parent, pos + Vector3(0, 0.4, 0), 0.7)
	V.ring(parent, 0.5, 0.08, V.mat(c, 2.5), pos)
