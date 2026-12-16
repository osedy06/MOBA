extends Node3D
## Héroe controlado por un jugador o por un bot.
## El servidor simula todo (movimiento, daño, habilidades); los clientes
## sólo envían órdenes y reciben el estado con un MultiplayerSynchronizer.

const GD := preload("res://scripts/game_data.gd")
const V := preload("res://scripts/visuals.gd")

var game: Node
var peer_id := 0
var team := 0
var hero_type := "guerrero"
var player_name := ""
var is_bot := false
var bot_lane := 0
var data: Dictionary
var radius := 0.8

# Estado replicado.
var hp := 1000.0
var max_hp := 1000.0
var is_dead := false
var net_pos := Vector3.ZERO
var facing := 0.0
var cds := [0.0, 0.0, 0.0]
var kills := 0
var deaths := 0
var respawn_left := 0.0

# Estado sólo del servidor.
var attack_target: Node = null
var _path := PackedVector3Array()
var _path_idx := 0
var _repath_t := 0.0
var _aa_t := 0.0
var _slow_left := 0.0
var _bot_t := 0.0
var _retreating := false

var _visual: Node3D
var _bar
var _name_label: Label3D
var _ring: MeshInstance3D


func setup(d: Dictionary, g: Node) -> void:
	game = g
	name = d["node_name"]
	peer_id = d["peer_id"]
	team = d["team"]
	hero_type = d["hero_type"]
	player_name = d["name"]
	is_bot = d["is_bot"]
	bot_lane = d.get("lane", 0)
	data = GD.HEROES[hero_type]
	max_hp = data["hp"]
	hp = max_hp
	position = d["pos"]
	net_pos = position
	facing = atan2(-position.x, -position.z)
	add_to_group("targetable")
	add_to_group("heroes")
	_build_sync()
	_build_visual()


func _build_sync() -> void:
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	var always := [":net_pos", ":facing", ":cds", ":respawn_left"]
	for p in [":net_pos", ":facing", ":hp", ":is_dead", ":cds", ":kills", ":deaths", ":respawn_left"]:
		var path := NodePath("." + p)
		cfg.add_property(path)
		cfg.property_set_spawn(path, true)
		if p in always:
			cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
		else:
			cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	sync.replication_config = cfg
	add_child(sync)


func _build_visual() -> void:
	var c: Color = GD.TEAM_COLORS[team]
	_visual = Node3D.new()
	_visual.scale = Vector3.ONE * 1.3
	add_child(_visual)
	var armor := V.mat(c.darkened(0.15))
	armor.metallic = 0.7
	var glow := V.mat(c, 3.0)
	var body := CapsuleMesh.new()
	body.radius = 0.5
	body.height = 1.8
	V.mesh(_visual, body, armor, Vector3(0, 0.9, 0))
	V.sphere(_visual, 0.32, glow, Vector3(0, 2.0, 0))
	V.box(_visual, Vector3(0.6, 0.12, 0.1), V.mat(Color.WHITE, 4.0), Vector3(0, 2.02, 0.28))
	if data["ranged"]:
		V.box(_visual, Vector3(0.22, 0.22, 1.2), V.mat(Color(0.2, 0.2, 0.25)), Vector3(0.45, 1.2, 0.5))
		V.sphere(_visual, 0.13, glow, Vector3(0.45, 1.2, 1.12))
	else:
		var blade := V.box(_visual, Vector3(0.12, 0.12, 1.6), glow, Vector3(0.55, 1.1, 0.7))
		blade.rotation_degrees = Vector3(-10, 0, 0)
		V.box(_visual, Vector3(0.9, 0.3, 0.6), armor, Vector3(0, 1.55, 0))
	_ring = V.ring(self, 1.0, 0.12, V.mat(c, 2.5), Vector3(0, 0.05, 0))
	_bar = V.HpBar.new(1.8, Color(0.3, 1.0, 0.4) if team == 0 else Color(1.0, 0.3, 0.3))
	_bar.position = Vector3(0, 3.4, 0)
	add_child(_bar)
	_name_label = Label3D.new()
	_name_label.text = player_name
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = true
	_name_label.font_size = 40
	_name_label.pixel_size = 0.008
	_name_label.outline_size = 8
	_name_label.modulate = c.lightened(0.4)
	_name_label.position = Vector3(0, 3.85, 0)
	add_child(_name_label)


func mark_as_local() -> void:
	_ring.material_override = V.mat(Color(0.3, 1.0, 0.5), 3.0)
	_bar.set_color(Color(0.3, 1.0, 0.4))


func is_targetable() -> bool:
	return not is_dead


func ability_range(idx: int) -> float:
	if hero_type == "tirador":
		return [18.0, 7.0, 14.0][idx]
	return [4.5, 9.0, 5.0][idx]


# ---------------------------------------------------------------- cliente

func _process(delta: float) -> void:
	if not multiplayer.is_server():
		if position.distance_to(net_pos) > 6.0:
			position = net_pos
		else:
			position = position.lerp(net_pos, min(1.0, delta * 18.0))
	visible = not is_dead
	_visual.rotation.y = lerp_angle(_visual.rotation.y, facing, min(1.0, delta * 15.0))
	_bar.set_ratio(hp / max_hp)


# ---------------------------------------------------------------- servidor

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	for i in 3:
		cds[i] = max(0.0, cds[i] - delta)
	_aa_t -= delta
	_slow_left -= delta
	if is_dead:
		respawn_left = max(0.0, respawn_left - delta)
		if respawn_left <= 0.0 and not game.game_over:
			_respawn()
		return
	if game.game_over:
		return
	if is_bot:
		_bot_think(delta)

	var speed: float = data["speed"] * (0.6 if _slow_left > 0.0 else 1.0)
	if attack_target and (not is_instance_valid(attack_target) or not attack_target.is_targetable() or attack_target.team == team):
		attack_target = null
	if attack_target:
		var d := GD.flat_dist(position, attack_target.position)
		if d <= data["aa_range"] + attack_target.radius:
			_path.clear()
			_face(attack_target.position)
			if _aa_t <= 0.0:
				_aa_t = data["aa_cd"]
				_basic_attack(attack_target)
		else:
			_repath_t -= delta
			if _repath_t <= 0.0 or _path.is_empty():
				_repath_t = 0.25
				set_path_to(attack_target.position)
			_follow_path(speed * delta)
	elif not _path.is_empty():
		_follow_path(speed * delta)

	if GD.flat_dist(position, GD.BASE_POS[team]) < GD.BASE_RADIUS:
		hp = min(max_hp, hp + max_hp * GD.FOUNTAIN_HEAL * delta)
	net_pos = position


func order_move(p: Vector3) -> void:
	attack_target = null
	set_path_to(p)


func order_attack(t: Node) -> void:
	if t and t.team != team and t.is_targetable():
		attack_target = t
		_repath_t = 0.0


func order_stop() -> void:
	attack_target = null
	_path.clear()


func set_path_to(target: Vector3) -> void:
	var to: Vector3 = game.nav_clamp(target)
	var map_rid := get_world_3d().navigation_map
	_path = NavigationServer3D.map_get_path(map_rid, game.nav_clamp(position), to, true)
	if _path.is_empty():
		_path = PackedVector3Array([to])
	_path_idx = 0


func _follow_path(step: float) -> void:
	while step > 0.0 and _path_idx < _path.size():
		var wp := _path[_path_idx]
		wp.y = 0.0
		var to := wp - position
		to.y = 0.0
		var d := to.length()
		if d <= step:
			position = Vector3(wp.x, 0.0, wp.z)
			step -= d
			_path_idx += 1
		else:
			position += to / d * step
			_face(wp)
			step = 0.0
	if _path_idx >= _path.size():
		_path.clear()


func _face(p: Vector3) -> void:
	var dir := p - position
	if Vector2(dir.x, dir.z).length() > 0.01:
		facing = atan2(dir.x, dir.z)


func _basic_attack(t: Node) -> void:
	var c: Color = GD.TEAM_COLORS[team]
	if data["ranged"]:
		game.fx_beam.rpc(position + Vector3(0, 1.2, 0), t.position + Vector3(0, 1.0, 0), c.lightened(0.3), 0.12)
	else:
		game.fx_ring.rpc(t.position + Vector3(0, 0.1, 0), 1.2, c.lightened(0.3), 0.2)
	t.take_damage(data["aa_dmg"], self)


func take_damage(amount: float, source: Node) -> void:
	if not multiplayer.is_server() or is_dead or game.game_over:
		return
	hp -= amount
	if hp <= 0.0:
		hp = 0.0
		_die(source)


func apply_slow(seconds: float) -> void:
	_slow_left = max(_slow_left, seconds)


func _die(source: Node) -> void:
	is_dead = true
	deaths += 1
	respawn_left = GD.RESPAWN_TIME
	attack_target = null
	_path.clear()
	game.on_hero_killed(self, source)


func _respawn() -> void:
	is_dead = false
	hp = max_hp
	position = GD.SPAWN_POS[team]
	net_pos = position
	_path.clear()
	_retreating = false


# ---------------------------------------------------------------- habilidades

func try_cast(idx: int, target: Vector3) -> void:
	if is_dead or game.game_over or idx < 0 or idx > 2 or cds[idx] > 0.0:
		return
	target.y = 0.0
	var dir := target - position
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = Vector3(sin(facing), 0, cos(facing))
	dir = dir.normalized()
	_face(position + dir)
	cds[idx] = data["abilities"][idx]["cd"]
	var c: Color = GD.TEAM_COLORS[team]
	if hero_type == "guerrero":
		match idx:
			0: # Tajo: cono frontal.
				for e in _enemies_near(position, 4.5):
					var to: Vector3 = e.position - position
					to.y = 0.0
					if to.length() < 0.5 or dir.angle_to(to.normalized()) < deg_to_rad(65):
						e.take_damage(130.0, self)
				game.fx_ring.rpc(position + dir * 2.2 + Vector3(0, 0.1, 0), 2.4, c.lightened(0.4), 0.25)
			1: # Embestida: carga y golpea a lo que atraviesa.
				var from := position
				var to_pos: Vector3 = game.nav_clamp(position + dir * 9.0)
				for e in _enemies_near((from + to_pos) * 0.5, from.distance_to(to_pos) * 0.5 + 1.5):
					var closest := Geometry3D.get_closest_point_to_segment(e.position, from, to_pos)
					if GD.flat_dist(closest, e.position) < 1.6:
						e.take_damage(80.0, self)
				position = to_pos
				_path.clear()
				game.fx_beam.rpc(from + Vector3(0, 0.6, 0), to_pos + Vector3(0, 0.6, 0), c, 0.3)
			2: # Terremoto: área alrededor + ralentiza.
				for e in _enemies_near(position, 5.0):
					e.take_damage(150.0, self)
					if e.has_method("apply_slow"):
						e.apply_slow(2.0)
				game.fx_ring.rpc(position + Vector3(0, 0.1, 0), 5.0, c, 0.5)
	else:
		match idx:
			0: # Plasma: proyectil esquivable.
				game.spawn_projectile(self, position + Vector3(0, 1.2, 0) + dir * 0.8, dir, 32.0, 18.0, 140.0, 0.8)
			1: # Salto: teletransporte corto.
				var from := position
				position = game.nav_clamp(position + dir * min(7.0, position.distance_to(target) if position.distance_to(target) > 1.0 else 7.0))
				_path.clear()
				game.fx_ring.rpc(from + Vector3(0, 0.1, 0), 1.5, c.lightened(0.5), 0.3)
				game.fx_ring.rpc(position + Vector3(0, 0.1, 0), 1.5, c.lightened(0.5), 0.3)
			2: # Lluvia orbital: área retardada en un punto.
				var p := target
				if GD.flat_dist(p, position) > 14.0:
					p = position + dir * 14.0
				game.fx_ring.rpc(p + Vector3(0, 0.1, 0), 4.0, Color(1, 0.9, 0.3, 0.6), 0.8)
				game.delay(0.8, _orbital_strike.bind(p))
	net_pos = position


func _orbital_strike(p: Vector3) -> void:
	if not is_instance_valid(self):
		return
	for e in _enemies_near(p, 4.0):
		e.take_damage(180.0, self)
	game.fx_beam.rpc(p + Vector3(0, 30, 0), p, Color(1, 0.9, 0.4), 0.4)
	game.fx_ring.rpc(p + Vector3(0, 0.1, 0), 4.0, Color(1, 0.6, 0.2), 0.4)


func _enemies_near(center: Vector3, r: float) -> Array:
	var out := []
	for t in get_tree().get_nodes_in_group("targetable"):
		if t.team != team and t.is_targetable() and GD.flat_dist(t.position, center) <= r + t.radius:
			out.append(t)
	return out


# ---------------------------------------------------------------- bot

func _bot_think(delta: float) -> void:
	_bot_t -= delta
	if _bot_t > 0.0:
		return
	_bot_t = 0.3
	var base: Vector3 = GD.BASE_POS[team]
	if hp < max_hp * 0.3:
		_retreating = true
	if _retreating:
		if hp >= max_hp * 0.95:
			_retreating = false
		else:
			attack_target = null
			if GD.flat_dist(position, base) > 4.0:
				set_path_to(base)
			return

	var enemy: Node = null
	var best := 16.0
	for h in get_tree().get_nodes_in_group("heroes"):
		if h.team != team and h.is_targetable():
			var d := GD.flat_dist(h.position, position)
			if d < best:
				best = d
				enemy = h
	if enemy:
		attack_target = enemy
		var ep: Vector3 = enemy.position
		if hero_type == "guerrero":
			if best < 4.5 and cds[0] <= 0.0:
				try_cast(0, ep)
			elif best < 5.0 and cds[2] <= 0.0:
				try_cast(2, ep)
			elif best > 4.0 and best < 9.0 and cds[1] <= 0.0:
				try_cast(1, ep)
		else:
			if best < 17.0 and cds[0] <= 0.0:
				try_cast(0, ep)
			elif best < 13.0 and cds[2] <= 0.0:
				try_cast(2, ep)
			elif best < 3.5 and cds[1] <= 0.0:
				try_cast(1, position + (position - ep))
		return

	# Sin enemigos cerca: empujar su carril hacia la torre y luego el coloso.
	var goal: Node = null
	for s in get_tree().get_nodes_in_group("structures"):
		if s.team != team and s.is_targetable() and (s.lane == bot_lane or s.kind == "coloso"):
			if goal == null or s.kind == "torre":
				goal = s
	if goal == null:
		for s in get_tree().get_nodes_in_group("structures"):
			if s.team != team and s.is_targetable():
				goal = s
				break
	if goal and attack_target != goal:
		order_attack(goal)
