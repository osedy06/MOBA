extends Node3D
## Partida: mapa, estructuras, héroes, cámara, efectos y órdenes de red.

const GD := preload("res://scripts/game_data.gd")
const V := preload("res://scripts/visuals.gd")
const MapBuilder := preload("res://scripts/map_builder.gd")
const HeroScript := preload("res://scripts/hero.gd")
const StructureScript := preload("res://scripts/structure.gd")
const HudScript := preload("res://scripts/hud.gd")

signal back_to_menu

var entities: Node3D
var spawner: MultiplayerSpawner
var nav_region: NavigationRegion3D
var camera: Camera3D
var hud: CanvasLayer
var local_hero: Node = null

var score := [0, 0]
var game_over := false
var winner := -1

# Cámara estilo MOBA: libre por defecto (bordes de pantalla, flechas, arrastre con
# la rueda presionada, clic en el minimapa), Y la fija al héroe y Espacio lo centra.
var cam_locked := false
var cam_focus := Vector3(80, 0, 0)
var cam_zoom := 1.0
var cam_zoom_target := 1.0
var _drag_pan := false
var _hold_move_t := 0.0

# Servidor.
var _projectiles := {}
var _traps := {}
var _next_proj := 1
var _delayed := []
var _bot_counter := 0
var nav_ready := false

# Clientes: proyectiles visibles.
var _proj_vis := {}
var _trap_vis := {}


func _ready() -> void:
	nav_region = MapBuilder.build(self)

	var structures := Node3D.new()
	structures.name = "Structures"
	add_child(structures)
	for s in GD.STRUCTURES:
		var st := StructureScript.new()
		st.setup(s, self)
		structures.add_child(st)

	entities = Node3D.new()
	entities.name = "Entities"
	add_child(entities)
	spawner = MultiplayerSpawner.new()
	spawner.name = "Spawner"
	add_child(spawner)
	spawner.spawn_path = spawner.get_path_to(entities)
	spawner.spawn_function = _spawn_hero
	entities.child_entered_tree.connect(_on_entity_added)

	camera = Camera3D.new()
	camera.fov = 50.0
	camera.far = 600.0
	add_child(camera)
	camera.current = true

	hud = HudScript.new()
	hud.game = self
	add_child(hud)

	nav_region.bake_navigation_mesh(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	nav_ready = true


func nav_clamp(p: Vector3) -> Vector3:
	if not nav_ready:
		return Vector3(p.x, 0.0, p.z)
	var q := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, p)
	return Vector3(q.x, 0.0, q.z)


func heroes() -> Array:
	return get_tree().get_nodes_in_group("heroes")


func hero_by_peer(pid: int) -> Node:
	for h in heroes():
		if h.peer_id == pid and not h.is_bot:
			return h
	return null


# ---------------------------------------------------------------- spawn

func _spawn_hero(d: Variant) -> Node:
	var h := HeroScript.new()
	h.setup(d, self)
	return h


func _on_entity_added(n: Node) -> void:
	if n.get("peer_id") != null and not n.is_bot and n.peer_id == multiplayer.get_unique_id():
		local_hero = n
		n.mark_as_local()
		cam_focus = n.position


func _pick_team() -> int:
	var counts := [0, 0]
	for h in heroes():
		counts[h.team] += 1
	return 0 if counts[0] <= counts[1] else 1


func server_add_player(pid: int, pname: String, htype: String, bot := false) -> void:
	if not GD.HEROES.has(htype):
		htype = "duelista"
	var team := _pick_team()
	var node_name := "p%d" % pid
	var lane := 0
	if bot:
		_bot_counter += 1
		node_name = "bot%d" % _bot_counter
		pid = -_bot_counter
		lane = _bot_counter % GD.LANE_COUNT
	var spawn_offset := Vector3((_bot_counter % 3) - 1, 0, 0) * 1.5
	spawner.spawn({
		"node_name": node_name,
		"peer_id": pid,
		"team": team,
		"hero_type": htype,
		"name": pname,
		"is_bot": bot,
		"lane": lane,
		"pos": GD.SPAWN_POS[team] + spawn_offset,
	})


func server_remove_player(pid: int) -> void:
	var h := hero_by_peer(pid)
	if h:
		h.queue_free()


# ---------------------------------------------------------------- órdenes (cliente -> servidor)

func _sender_hero() -> Node:
	var sid := multiplayer.get_remote_sender_id()
	if sid == 0:
		sid = multiplayer.get_unique_id()
	return hero_by_peer(sid)


@rpc("any_peer", "call_local", "reliable")
func req_join(pname: String, htype: String) -> void:
	if not multiplayer.is_server():
		return
	var pid := multiplayer.get_remote_sender_id()
	if pid == 0:
		pid = multiplayer.get_unique_id()
	if hero_by_peer(pid):
		return
	pname = pname.strip_edges().substr(0, 16)
	if pname == "":
		pname = "Jugador %d" % (heroes().size() + 1)
	server_add_player(pid, pname, htype)
	if pid != multiplayer.get_unique_id():
		for s in get_tree().get_nodes_in_group("structures"):
			s.sync_state.rpc_id(pid, s.hp, s.destroyed)
		sync_score.rpc_id(pid, score[0], score[1])
		if game_over:
			announce_winner.rpc_id(pid, winner)


@rpc("any_peer", "call_local", "reliable")
func req_move(p: Vector3) -> void:
	var h := _sender_hero()
	if h and not h.is_dead:
		h.order_move(p)


@rpc("any_peer", "call_local", "reliable")
func req_attack(target_path: NodePath) -> void:
	var h := _sender_hero()
	var t := get_node_or_null(target_path)
	if h and t and not h.is_dead:
		h.order_attack(t)


@rpc("any_peer", "call_local", "reliable")
func req_cast(idx: int, p: Vector3) -> void:
	var h := _sender_hero()
	if h:
		h.try_cast(idx, p)


@rpc("any_peer", "call_local", "reliable")
func req_stop() -> void:
	var h := _sender_hero()
	if h:
		h.order_stop()


# ---------------------------------------------------------------- reglas (servidor)

func on_hero_killed(victim: Node, source: Node) -> void:
	var killer_name := "Torre" if source and source.get("kind") == "torre" else "Coloso"
	if source and source.get("player_name") != null:
		killer_name = source.player_name
		source.kills += 1
	var killer_team: int = 1 - victim.team
	score[killer_team] += 1
	sync_score.rpc(score[0], score[1])
	kill_feed.rpc(killer_name, victim.player_name, killer_team)


func on_structure_destroyed(s: Node) -> void:
	var t: int = 1 - s.team
	kill_feed.rpc(GD.TEAM_NAMES[t], s.name, t)
	if s.kind == "coloso" and not game_over:
		announce_winner.rpc(t)


@rpc("authority", "call_local", "reliable")
func sync_score(a: int, b: int) -> void:
	score = [a, b]


@rpc("authority", "call_local", "reliable")
func kill_feed(killer: String, victim: String, killer_team: int) -> void:
	hud.add_feed(killer, victim, killer_team)


@rpc("authority", "call_local", "reliable")
func announce_winner(t: int) -> void:
	game_over = true
	winner = t
	hud.show_winner(t)


func delay(seconds: float, fn: Callable) -> void:
	_delayed.append({"t": seconds, "fn": fn})


## Proyectil simulado en el servidor. opts: "pierce" atraviesa, más las opciones
## de daño (ability, cc, slow, root, unblockable). homing: nodo al que persigue.
func spawn_projectile(source: Node, pos: Vector3, dir: Vector3, speed: float, max_range: float, dmg: float, r: float, opts := {}, homing: Node = null) -> void:
	var id := _next_proj
	_next_proj += 1
	_projectiles[id] = {"pos": pos, "dir": dir, "speed": speed, "left": max_range, "dmg": dmg, "r": r, "team": source.team, "source": source, "opts": opts, "homing": homing, "hit": []}
	var hp_path := get_path_to(homing) if homing else NodePath("")
	fx_proj_start.rpc(id, pos, dir, speed, max_range, GD.TEAM_COLORS[source.team].lightened(0.4), hp_path, 0.7 if homing else 0.4)


func place_trap(owner_hero: Node, p: Vector3) -> void:
	var mine := []
	for id in _traps:
		if _traps[id]["owner"] == owner_hero:
			mine.append(id)
	while mine.size() >= 2:
		var old: int = mine.pop_front()
		_traps.erase(old)
		fx_trap_remove.rpc(old)
	var id := _next_proj
	_next_proj += 1
	_traps[id] = {"pos": p, "owner": owner_hero, "team": owner_hero.team, "left": 30.0}
	fx_trap_add.rpc(id, p, owner_hero.team)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	for d in _delayed.duplicate():
		d["t"] -= delta
		if d["t"] <= 0.0:
			_delayed.erase(d)
			if not game_over and d["fn"].is_valid():
				d["fn"].call()
	for id in _traps.keys():
		var tr: Dictionary = _traps[id]
		tr["left"] -= delta
		var triggered: Node = null
		for h in heroes():
			if h.team != tr["team"] and h.is_targetable() and GD.flat_dist(h.position, tr["pos"]) < 1.6:
				triggered = h
				break
		if triggered:
			var owner_hero: Node = tr["owner"]
			var opts := {"ability": true, "cc": true, "root": 1.5}
			if is_instance_valid(owner_hero):
				owner_hero.deal(triggered, 60.0, opts)
			else:
				triggered.take_damage(60.0, null, opts)
			fx_ring.rpc(tr["pos"] + Vector3(0, 0.1, 0), 1.8, Color(0.5, 0.9, 1.0), 0.6)
		if triggered or tr["left"] <= 0.0 or not is_instance_valid(tr["owner"]):
			_traps.erase(id)
			fx_trap_remove.rpc(id)
	for id in _projectiles.keys():
		var pr: Dictionary = _projectiles[id]
		var homing: Node = pr["homing"]
		if homing != null:
			if not is_instance_valid(homing) or not homing.is_targetable():
				_projectiles.erase(id)
				fx_proj_end.rpc(id, false)
				continue
			var to: Vector3 = homing.position + Vector3(0, 1.0, 0) - pr["pos"]
			pr["dir"] = to.normalized()
		var step: float = pr["speed"] * delta
		pr["pos"] += pr["dir"] * step
		pr["left"] -= step
		var done := false
		var src: Node = pr["source"] if is_instance_valid(pr["source"]) else null
		for t in get_tree().get_nodes_in_group("targetable"):
			if t.team == pr["team"] or not t.is_targetable() or t in pr["hit"]:
				continue
			if homing != null and t != homing:
				continue
			if GD.flat_dist(t.position, pr["pos"]) < t.radius + pr["r"]:
				pr["hit"].append(t)
				if src and src.has_method("deal"):
					src.deal(t, pr["dmg"], pr["opts"])
				else:
					t.take_damage(pr["dmg"], src, pr["opts"])
				if not pr["opts"].get("pierce", false):
					done = true
					break
		if done or pr["left"] <= 0.0:
			_projectiles.erase(id)
			fx_proj_end.rpc(id, done)


# ---------------------------------------------------------------- efectos (servidor -> todos)

@rpc("authority", "call_local", "reliable")
func fx_beam(from: Vector3, to: Vector3, color: Color, duration: float) -> void:
	if not is_inside_tree():
		return
	var length := from.distance_to(to)
	if length < 0.01:
		return
	var n := Node3D.new()
	add_child(n)
	n.look_at_from_position((from + to) * 0.5, to, Vector3.UP if abs((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var m := V.mat(color, 4.0, true)
	V.box(n, Vector3(0.15, 0.15, length), m)
	_fade_and_free(n, m, duration)


@rpc("authority", "call_local", "reliable")
func fx_ring(pos: Vector3, r: float, color: Color, duration: float) -> void:
	if not is_inside_tree():
		return
	var n := Node3D.new()
	add_child(n)
	n.position = pos
	var m := V.mat(color, 3.0, true)
	V.ring(n, r, 0.3, m)
	var fill := V.unshaded(Color(color, 0.18))
	V.cylinder(n, r, 0.02, fill)
	_fade_and_free(n, m, duration)


func _fade_and_free(n: Node, m: StandardMaterial3D, duration: float) -> void:
	var tw := create_tween()
	var c := m.albedo_color
	c.a = 0.0
	tw.tween_property(m, "albedo_color", c, duration)
	tw.tween_callback(n.queue_free)


@rpc("authority", "call_local", "reliable")
func fx_proj_start(id: int, pos: Vector3, dir: Vector3, speed: float, max_range: float, color: Color, homing_path: NodePath, size: float) -> void:
	var n := Node3D.new()
	add_child(n)
	n.position = pos
	V.sphere(n, size, V.mat(color, 5.0))
	var homing: Node = get_node_or_null(homing_path) if not homing_path.is_empty() else null
	_proj_vis[id] = {"node": n, "dir": dir, "speed": speed, "left": max_range, "homing": homing}


## Trampas: sólo las ve el equipo que las puso.
@rpc("authority", "call_local", "reliable")
func fx_trap_add(id: int, pos: Vector3, trap_team: int) -> void:
	var n := Node3D.new()
	n.position = pos + Vector3(0, 0.08, 0)
	add_child(n)
	V.ring(n, 1.2, 0.15, V.mat(Color(0.5, 0.9, 1.0), 3.0))
	var crystal := V.sphere(n, 0.3, V.mat(Color(0.6, 0.95, 1.0), 4.0), Vector3(0, 0.3, 0))
	crystal.scale = Vector3(0.7, 1.5, 0.7)
	n.set_meta("team", trap_team)
	_trap_vis[id] = n


@rpc("authority", "call_local", "reliable")
func fx_trap_remove(id: int) -> void:
	if _trap_vis.has(id):
		_trap_vis[id].queue_free()
		_trap_vis.erase(id)


@rpc("authority", "call_local", "reliable")
func fx_proj_end(id: int, _hit: bool) -> void:
	if _proj_vis.has(id):
		var pv: Dictionary = _proj_vis[id]
		pv["node"].queue_free()
		_proj_vis.erase(id)


# ---------------------------------------------------------------- cámara e input local

func _process(delta: float) -> void:
	for id in _proj_vis.keys():
		var pv: Dictionary = _proj_vis[id]
		var step: float = pv["speed"] * delta
		var hn = pv["homing"]
		if hn != null and is_instance_valid(hn):
			pv["dir"] = (hn.position + Vector3(0, 1.0, 0) - pv["node"].position).normalized()
		pv["node"].position += pv["dir"] * step
		pv["left"] -= step
		if pv["left"] < -2.0:
			pv["node"].queue_free()
			_proj_vis.erase(id)

	for id in _trap_vis:
		var tn: Node3D = _trap_vis[id]
		tn.visible = local_hero == null or not is_instance_valid(local_hero) or local_hero.team == tn.get_meta("team")

	var pan := Vector3.ZERO
	if Input.is_action_pressed("cam_left"):
		pan.x -= 1
	if Input.is_action_pressed("cam_right"):
		pan.x += 1
	if Input.is_action_pressed("cam_up"):
		pan.z -= 1
	if Input.is_action_pressed("cam_down"):
		pan.z += 1
	var vp := get_viewport()
	if not cam_locked and not _drag_pan and DisplayServer.window_is_focused():
		var mp := vp.get_mouse_position()
		var size := vp.get_visible_rect().size
		if mp.x < 10: pan.x -= 1
		if mp.x > size.x - 10: pan.x += 1
		if mp.y < 10: pan.z -= 1
		if mp.y > size.y - 10: pan.z += 1
	if pan != Vector3.ZERO:
		cam_locked = false
		cam_focus += pan.normalized() * 60.0 * cam_zoom * delta
	if local_hero and is_instance_valid(local_hero) and (cam_locked or Input.is_action_pressed("cam_center")):
		cam_focus = cam_focus.lerp(local_hero.position, min(1.0, delta * 12.0))
	# Clic derecho sostenido: sigue moviendo al héroe hacia el mouse.
	var over_minimap: bool = hud != null and hud.minimap != null and hud.minimap.get_global_rect().has_point(vp.get_mouse_position())
	if Input.is_action_pressed("order") and not over_minimap and local_hero and is_instance_valid(local_hero) and not game_over:
		_hold_move_t -= delta
		if _hold_move_t <= 0.0:
			_hold_move_t = 0.12
			if pick_target(mouse_ground()) == null:
				req_move.rpc_id(1, mouse_ground())
	cam_zoom = lerpf(cam_zoom, cam_zoom_target, min(1.0, delta * 10.0))
	cam_focus.x = clamp(cam_focus.x, -GD.PLAY_A, GD.PLAY_A)
	cam_focus.z = clamp(cam_focus.z, -GD.PLAY_B, GD.PLAY_B - 6.0)
	_place_camera()


func _place_camera() -> void:
	camera.position = cam_focus + Vector3(0, 24, 19) * cam_zoom
	camera.look_at(cam_focus, Vector3.UP)


## Mueve la cámara a un punto del mapa (la usa el minimapa).
func cam_jump(p: Vector3) -> void:
	cam_locked = false
	cam_focus = Vector3(p.x, 0, p.z)


func mouse_ground() -> Vector3:
	var mp := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mp)
	var normal := camera.project_ray_normal(mp)
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(origin, normal)
	if hit == null:
		return cam_focus
	return hit


func pick_target(p: Vector3) -> Node:
	if local_hero == null:
		return null
	var best: Node = null
	var best_d := INF
	for t in get_tree().get_nodes_in_group("targetable"):
		if t.team == local_hero.team or not t.is_targetable():
			continue
		var d := GD.flat_dist(t.position, p)
		if d < t.radius + 1.0 and d < best_d:
			best_d = d
			best = t
	return best


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_zoom_target = clamp(cam_zoom_target - 0.1, 0.5, 1.8)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_zoom_target = clamp(cam_zoom_target + 0.1, 0.5, 1.8)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		_drag_pan = event.pressed
	elif event is InputEventMouseMotion and _drag_pan:
		# Arrastrar con la rueda presionada: el mapa sigue al mouse.
		cam_locked = false
		var k := 0.06 * cam_zoom
		cam_focus -= Vector3(event.relative.x, 0, event.relative.y) * k
	if local_hero == null or not is_instance_valid(local_hero) or game_over:
		return
	if event.is_action_pressed("order"):
		var p := mouse_ground()
		var t := pick_target(p)
		if t:
			req_attack.rpc_id(1, get_path_to(t))
		else:
			req_move.rpc_id(1, p)
			_click_marker(p)
		_hold_move_t = 0.25
	elif event.is_action_pressed("ability_1"):
		req_cast.rpc_id(1, 0, mouse_ground())
	elif event.is_action_pressed("ability_2"):
		req_cast.rpc_id(1, 1, mouse_ground())
	elif event.is_action_pressed("ability_3"):
		req_cast.rpc_id(1, 2, mouse_ground())
	elif event.is_action_pressed("ability_4"):
		req_cast.rpc_id(1, 3, mouse_ground())
	elif event.is_action_pressed("stop"):
		req_stop.rpc_id(1)
	elif event.is_action_pressed("cam_lock"):
		cam_locked = not cam_locked


func _click_marker(p: Vector3) -> void:
	var n := Node3D.new()
	add_child(n)
	n.position = p + Vector3(0, 0.1, 0)
	var m := V.mat(Color(0.4, 1.0, 0.5), 3.0, true)
	V.ring(n, 0.7, 0.12, m)
	_fade_and_free(n, m, 0.35)
