extends Control
## Minimapa estilo MOBA (abajo a la derecha): carriles, zonas de pelea, guaridas, arena,
## bases, estructuras, héroes y el recuadro de la cámara.
## Clic izquierdo (o arrastrar): mueve la cámara. Clic derecho: manda al héroe ahí.

const GD := preload("res://scripts/game_data.gd")

var game: Node
var _dragging := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(_delta: float) -> void:
	queue_redraw()


func _scale() -> float:
	return minf(size.x / (GD.PLAY_A * 2.0), size.y / (GD.PLAY_B * 2.0))


func to_map(p: Vector3) -> Vector2:
	return size * 0.5 + Vector2(p.x, p.z) * _scale()


func to_world(m: Vector2) -> Vector3:
	var w := (m - size * 0.5) / _scale()
	return Vector3(w.x, 0, w.y)


func _draw() -> void:
	var k := _scale()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.03, 0.85))
	# Zona jugable.
	var pts := PackedVector2Array()
	for i in 49:
		var a := TAU * i / 48.0
		pts.append(to_map(Vector3(cos(a) * GD.PLAY_A, 0, sin(a) * GD.PLAY_B)))
	draw_colored_polygon(pts, Color(0.16, 0.3, 0.12))
	draw_polyline(pts, Color(0.5, 0.5, 0.45), 1.5)
	# Carriles.
	for lane in GD.LANES:
		var lp := PackedVector2Array()
		for p in lane:
			lp.append(to_map(p))
		draw_polyline(lp, Color(0.55, 0.42, 0.25), GD.LANE_WIDTH * k)
	# Columna central.
	draw_circle(to_map(Vector3.ZERO), GD.ARENA_RADIUS * k, Color(0.6, 0.56, 0.48))
	draw_arc(to_map(Vector3.ZERO), GD.ARENA_RADIUS * k, 0, TAU, 32, Color(0.45, 0.7, 1.0), 1.5)
	for z in GD.FIGHT_ZONES:
		var h: Vector2 = GD.FIGHT_ZONE_HALF * k
		draw_rect(Rect2(to_map(z) - h, h * 2.0), Color(0.65, 0.85, 0.2))
	for b in GD.BOSS_LAIRS:
		var pent := PackedVector2Array()
		for i in 5:
			var a := -PI / 2 + TAU * i / 5.0
			pent.append(to_map(b) + Vector2(cos(a), sin(a)) * GD.BOSS_LAIR_RADIUS * k)
		draw_colored_polygon(pent, Color(0.9, 0.25, 0.1))
	# Bases.
	for t in 2:
		draw_circle(to_map(GD.BASE_POS[t]), GD.BASE_RADIUS * k, Color(GD.TEAM_COLORS[t], 0.45))
	if game == null:
		return
	# Estructuras.
	for s in get_tree().get_nodes_in_group("structures"):
		if s.destroyed:
			continue
		var r := 5.0 if s.kind == "coloso" else 3.5
		var c: Color = GD.TEAM_COLORS[s.team]
		draw_rect(Rect2(to_map(s.position) - Vector2(r, r), Vector2(r, r) * 2.0), c)
		draw_rect(Rect2(to_map(s.position) - Vector2(r, r), Vector2(r, r) * 2.0), Color.BLACK, false, 1.0)
	# Héroes.
	for h in game.heroes():
		if h.is_dead:
			continue
		var c: Color = GD.TEAM_COLORS[h.team].lightened(0.25)
		var me: bool = h == game.local_hero
		draw_circle(to_map(h.position), 5.0 if me else 3.5, c)
		draw_arc(to_map(h.position), 5.0 if me else 3.5, 0, TAU, 16, Color.WHITE if me else Color.BLACK, 1.5 if me else 1.0)
	# Recuadro de lo que ve la cámara (aproximado: el piso visible).
	var cam: Camera3D = game.camera
	var vp := get_viewport().get_visible_rect().size
	var quad := PackedVector2Array()
	for c in [Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y), Vector2.ZERO]:
		var hit = Plane(Vector3.UP, 0.0).intersects_ray(cam.project_ray_origin(c), cam.project_ray_normal(c))
		if hit == null:
			return
		quad.append(to_map(hit).clamp(Vector2.ZERO, size))
	draw_polyline(quad, Color(1, 1, 1, 0.8), 1.2)


func _gui_input(event: InputEvent) -> void:
	if game == null:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if event.pressed:
				game.cam_jump(to_world(event.position))
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if game.local_hero and is_instance_valid(game.local_hero) and not game.game_over:
				game.req_move.rpc_id(1, to_world(event.position))
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		game.cam_jump(to_world(event.position))
		accept_event()
