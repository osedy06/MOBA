extends Node3D
## Campeón controlado por un jugador o por un bot.
## El servidor simula todo (movimiento, daño, habilidades); los clientes
## sólo envían órdenes y reciben el estado con un MultiplayerSynchronizer.
## Kits según docs/compendio-campeones.pdf.

const GD := preload("res://scripts/game_data.gd")
const V := preload("res://scripts/visuals.gd")

var game: Node
var peer_id := 0
var team := 0
var hero_type := "duelista"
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
var cds := [0.0, 0.0, 0.0, 0.0]
var kills := 0
var deaths := 0
var respawn_left := 0.0
var status := "" # estado visible: "Aturdido", "Inmovilizado", "Ralentizado", "Guardia"...
var passive_stacks := 0 # golpes acumulados de la pasiva (para el HUD)

# Estado sólo del servidor.
var attack_target: Node = null
var _path := PackedVector3Array()
var _path_idx := 0
var _repath_t := 0.0
var _aa_t := 0.0
var _slow_left := 0.0
var _stun_left := 0.0
var _root_left := 0.0
var _guard_left := 0.0
var _crit_charges := 0
var _passive_target: Node = null
var _duel_target: Node = null
var _duel_left := 0.0
var _duel_hits := 0
var _bot_t := 0.0
var _retreating := false

var _visual: Node3D
var _bar
var _name_label: Label3D
var _status_label: Label3D
var _ring: MeshInstance3D
var _guard_fx: MeshInstance3D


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
	for p in [":net_pos", ":facing", ":hp", ":is_dead", ":cds", ":kills", ":deaths", ":respawn_left", ":status", ":passive_stacks"]:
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
		# Rifle de riel largo.
		V.box(_visual, Vector3(0.2, 0.2, 1.8), V.mat(Color(0.2, 0.2, 0.25)), Vector3(0.45, 1.25, 0.7))
		V.sphere(_visual, 0.13, glow, Vector3(0.45, 1.25, 1.62))
	else:
		# Estoque supercalentado.
		var blade := V.box(_visual, Vector3(0.07, 0.07, 1.7), V.mat(Color(1.0, 0.45, 0.1), 4.0), Vector3(0.55, 1.1, 0.75))
		blade.rotation_degrees = Vector3(-10, 0, 0)
		V.box(_visual, Vector3(0.9, 0.3, 0.6), armor, Vector3(0, 1.55, 0))
	_ring = V.ring(self, 1.0, 0.12, V.mat(c, 2.5), Vector3(0, 0.05, 0))
	_guard_fx = V.sphere(self, 1.4, V.mat(Color(1.0, 0.8, 0.3, 0.25), 2.0, true), Vector3(0, 1.3, 0))
	_guard_fx.visible = false
	_bar = V.HpBar.new(1.8, Color(0.3, 1.0, 0.4) if team == 0 else Color(1.0, 0.3, 0.3))
	_bar.position = Vector3(0, 3.4, 0)
	add_child(_bar)
	_name_label = _make_label(player_name, 40, c.lightened(0.4), 3.85)
	_status_label = _make_label("", 34, Color(1, 0.9, 0.3), 4.7)


func _make_label(text: String, size: int, color: Color, y: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = size
	l.pixel_size = 0.008
	l.outline_size = 8
	l.modulate = color
	l.position = Vector3(0, y, 0)
	add_child(l)
	return l


func mark_as_local() -> void:
	_ring.material_override = V.mat(Color(0.3, 1.0, 0.5), 3.0)
	_bar.set_color(Color(0.3, 1.0, 0.4))


func is_targetable() -> bool:
	return not is_dead


func current_aa_range() -> float:
	var r: float = data["aa_range"]
	if hero_type == "francotirador" and passive_stacks >= 3:
		r += 4.0
	return r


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
	_status_label.text = status
	_guard_fx.visible = status == "Guardia"


# ---------------------------------------------------------------- servidor

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	for i in 4:
		cds[i] = max(0.0, cds[i] - delta)
	_aa_t -= delta
	_slow_left -= delta
	_stun_left -= delta
	_root_left -= delta
	_guard_left -= delta
	_duel_left -= delta
	if _duel_left <= 0.0:
		_duel_target = null
	_update_status()
	if is_dead:
		respawn_left = max(0.0, respawn_left - delta)
		if respawn_left <= 0.0 and not game.game_over:
			_respawn()
		return
	if game.game_over:
		return
	if _stun_left > 0.0:
		net_pos = position
		return
	if is_bot:
		_bot_think(delta)

	var speed: float = data["speed"] * (0.6 if _slow_left > 0.0 else 1.0)
	if _root_left > 0.0:
		speed = 0.0
	if attack_target and (not is_instance_valid(attack_target) or not attack_target.is_targetable() or attack_target.team == team):
		attack_target = null
	if attack_target:
		var d := GD.flat_dist(position, attack_target.position)
		if d <= current_aa_range() + attack_target.radius:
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


func _update_status() -> void:
	var s := ""
	if is_dead:
		s = ""
	elif _stun_left > 0.0:
		s = "Aturdido"
	elif _root_left > 0.0:
		s = "Inmovilizado"
	elif _guard_left > 0.0:
		s = "Guardia"
	elif _slow_left > 0.0:
		s = "Ralentizado"
	elif _duel_target != null:
		s = "Duelo %d/4" % _duel_hits
	if s != status:
		status = s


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


func _dash_to(p: Vector3) -> void:
	position = game.nav_clamp(p)
	_path.clear()
	net_pos = position


# ---------------------------------------------------------------- daño

## Todo el daño que hace este campeón pasa por aquí (duelo incluido).
func deal(t: Node, amount: float, opts := {}) -> void:
	if not is_instance_valid(t) or not t.is_targetable():
		return
	var extra_true := 0.0
	if t == _duel_target and _duel_left > 0.0:
		_duel_hits += 1
		extra_true += 40.0
		if _duel_hits >= 4:
			_duel_explosion()
	t.take_damage(amount + extra_true, self, opts)


func _basic_attack(t: Node) -> void:
	var c: Color = GD.TEAM_COLORS[team]
	var amount: float = data["aa_dmg"]
	var opts := {}
	if _crit_charges > 0:
		_crit_charges -= 1
		amount *= 1.75
	if hero_type == "duelista" and t.is_in_group("heroes"):
		# Punto Débil Térmico: cada 3er golpe al mismo campeón.
		if t != _passive_target:
			_passive_target = t
			passive_stacks = 0
		passive_stacks += 1
		if passive_stacks >= 3:
			passive_stacks = 0
			amount += 50.0
			opts["true"] = true
			for i in 4:
				cds[i] = max(0.0, cds[i] - 1.0)
			game.fx_ring.rpc(t.position + Vector3(0, 1.2, 0), 0.9, Color(1, 0.4, 0.1), 0.3)
	if hero_type == "francotirador":
		# Calibración Balística: cada 4o disparo.
		passive_stacks += 1
		if passive_stacks >= 4:
			passive_stacks = 0
			amount *= 1.5
			opts["true"] = true
			game.fx_beam.rpc(position + Vector3(0, 1.3, 0), t.position + Vector3(0, 1.0, 0), Color(0.6, 0.95, 1.0), 0.25)
	if data["ranged"]:
		game.fx_beam.rpc(position + Vector3(0, 1.3, 0), t.position + Vector3(0, 1.0, 0), c.lightened(0.3), 0.12)
	else:
		game.fx_ring.rpc(t.position + Vector3(0, 0.1, 0), 1.2, c.lightened(0.3), 0.2)
	deal(t, amount, opts)


func take_damage(amount: float, source: Node, opts := {}) -> void:
	if not multiplayer.is_server() or is_dead or game.game_over:
		return
	if _guard_left > 0.0 and opts.get("ability", false) and not opts.get("unblockable", false):
		# Guardia Refleja: bloquea habilidades; si traían control, aturde al atacante.
		game.fx_ring.rpc(position + Vector3(0, 1.0, 0), 1.6, Color(1, 0.85, 0.3), 0.25)
		if opts.get("cc", false) and is_instance_valid(source) and source.has_method("apply_stun"):
			source.apply_stun(1.0)
		return
	hp -= amount
	if opts.has("slow"):
		apply_slow(opts["slow"])
	if opts.has("root"):
		apply_root(opts["root"])
	if opts.has("stun"):
		apply_stun(opts["stun"])
	if hp <= 0.0:
		hp = 0.0
		_die(source)


func apply_slow(seconds: float) -> void:
	_slow_left = max(_slow_left, seconds)


func apply_root(seconds: float) -> void:
	_root_left = max(_root_left, seconds)
	_path.clear()


func apply_stun(seconds: float) -> void:
	_stun_left = max(_stun_left, seconds)
	_path.clear()


func heal(amount: float) -> void:
	if not is_dead:
		hp = min(max_hp, hp + amount)


func _die(source: Node) -> void:
	is_dead = true
	deaths += 1
	respawn_left = GD.RESPAWN_TIME
	attack_target = null
	_path.clear()
	_stun_left = 0.0
	_root_left = 0.0
	_slow_left = 0.0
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
	if is_dead or game.game_over or idx < 0 or idx > 3 or cds[idx] > 0.0 or _stun_left > 0.0:
		return
	target.y = 0.0
	var dir := target - position
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = Vector3(sin(facing), 0, cos(facing))
	dir = dir.normalized()
	var ok: bool = _cast_duelista(idx, target, dir) if hero_type == "duelista" else _cast_francotirador(idx, target, dir)
	if ok:
		cds[idx] = data["abilities"][idx]["cd"]
	net_pos = position


func _cast_duelista(idx: int, target: Vector3, dir: Vector3) -> bool:
	var c: Color = GD.TEAM_COLORS[team]
	match idx:
		0: # Estocada de Plasma: desliza 6 m dañando en línea.
			if _root_left > 0.0:
				return false
			_face(position + dir)
			var from := position
			var to_pos: Vector3 = game.nav_clamp(position + dir * 6.0)
			for e in _enemies_on_segment(from, to_pos, 1.6):
				deal(e, 110.0, {"ability": true})
			_dash_to(to_pos)
			game.fx_beam.rpc(from + Vector3(0, 1.1, 0), to_pos + Vector3(0, 1.1, 0), Color(1, 0.5, 0.15), 0.3)
			return true
		1: # Guardia Refleja.
			_guard_left = 0.75
			_update_status()
			return true
		2: # Paso Lateral: esquiva hacia el flanco del lado del mouse.
			if _root_left > 0.0:
				return false
			var fwd := Vector3(sin(facing), 0, cos(facing))
			var side := Vector3(fwd.z, 0, -fwd.x)
			if side.dot(target - position) < 0.0:
				side = -side
			var from := position
			_dash_to(position + side * 4.0)
			_crit_charges = 2
			game.fx_ring.rpc(from + Vector3(0, 0.1, 0), 1.0, c.lightened(0.5), 0.25)
			return true
		3: # Duelo a Muerte: marca a un campeón enemigo en 8 m.
			var t := _closest_enemy_hero(target, 3.0, 8.0)
			if t == null:
				return false
			_duel_target = t
			_duel_left = 6.0
			_duel_hits = 0
			attack_target = t
			game.fx_ring.rpc(t.position + Vector3(0, 0.1, 0), 2.0, Color(1, 0.2, 0.1), 1.0)
			return true
	return false


func _duel_explosion() -> void:
	var p := position
	_duel_target = null
	_duel_left = 0.0
	_duel_hits = 0
	for h in get_tree().get_nodes_in_group("heroes"):
		if h.team == team and not h.is_dead and GD.flat_dist(h.position, p) <= 6.0:
			h.heal(200.0)
	game.fx_ring.rpc(p + Vector3(0, 0.1, 0), 6.0, Color(0.4, 1.0, 0.5), 0.6)


func _cast_francotirador(idx: int, target: Vector3, dir: Vector3) -> bool:
	var c: Color = GD.TEAM_COLORS[team]
	match idx:
		0: # Disparo Perforante: carga 0.4 s y dispara un tiro que atraviesa a todos.
			_face(position + dir)
			_root_left = max(_root_left, 0.4)
			game.fx_beam.rpc(position + Vector3(0, 0.15, 0), position + dir * 24.0 + Vector3(0, 0.15, 0), Color(c, 0.5), 0.4)
			game.delay(0.4, _piercing_shot.bind(dir))
			return true
		1: # Trampa de Estasis.
			var p := target
			if GD.flat_dist(p, position) > 8.0:
				p = position + dir * 8.0
			game.place_trap(self, game.nav_clamp(p))
			return true
		2: # Retroceso Magnético: red hacia delante y salto hacia atrás.
			_face(position + dir)
			game.spawn_projectile(self, position + Vector3(0, 1.2, 0) + dir * 0.8, dir, 30.0, 8.0, 40.0, 1.1, {"ability": true, "cc": true, "slow": 2.0})
			if _root_left <= 0.0:
				var from := position
				_dash_to(position - dir * 6.0)
				game.fx_ring.rpc(from + Vector3(0, 0.1, 0), 1.2, c.lightened(0.5), 0.3)
			return true
		3: # Disparo Orbital: proyectil teledirigido imparable.
			var t := _closest_enemy_hero(target, 6.0, 45.0)
			if t == null:
				return false
			_face(t.position)
			var bonus: float = (t.max_hp - t.hp) * 0.25
			game.spawn_projectile(self, position + Vector3(0, 1.4, 0), dir, 26.0, 200.0, 260.0 + bonus, 0.8, {"ability": true, "unblockable": true}, t)
			return true
	return false


func _piercing_shot(dir: Vector3) -> void:
	if not is_instance_valid(self) or is_dead:
		return
	game.spawn_projectile(self, position + Vector3(0, 1.3, 0) + dir * 0.8, dir, 70.0, 24.0, 160.0, 0.9, {"ability": true, "pierce": true})


## Campeón enemigo bajo el mouse (dentro del alcance); si no hay, el más cercano.
func _closest_enemy_hero(p: Vector3, near_mouse: float, max_range: float) -> Node:
	var under_mouse: Node = null
	var nearest: Node = null
	var best_mouse := near_mouse
	var best_self := max_range
	for h in get_tree().get_nodes_in_group("heroes"):
		if h.team == team or not h.is_targetable():
			continue
		var ds := GD.flat_dist(h.position, position)
		if ds > max_range:
			continue
		var dm := GD.flat_dist(h.position, p)
		if dm <= best_mouse:
			best_mouse = dm
			under_mouse = h
		if ds <= best_self:
			best_self = ds
			nearest = h
	return under_mouse if under_mouse else nearest


func _enemies_on_segment(a: Vector3, b: Vector3, width: float) -> Array:
	var out := []
	for e in get_tree().get_nodes_in_group("targetable"):
		if e.team == team or not e.is_targetable():
			continue
		var closest := Geometry3D.get_closest_point_to_segment(e.position, a, b)
		if GD.flat_dist(closest, e.position) < width + e.radius:
			out.append(e)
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
		if hero_type == "duelista":
			if best < 8.0 and cds[3] <= 0.0:
				try_cast(3, ep)
			elif best < 6.0 and best > 2.5 and cds[0] <= 0.0:
				try_cast(0, ep)
			elif best < 3.0 and cds[2] <= 0.0:
				try_cast(2, ep)
			elif best < 5.0 and cds[1] <= 0.0 and randf() < 0.3:
				try_cast(1, ep)
		else:
			if enemy.hp < enemy.max_hp * 0.45 and cds[3] <= 0.0:
				try_cast(3, ep)
			elif best < 20.0 and cds[0] <= 0.0:
				try_cast(0, ep)
			elif best < 4.0 and cds[2] <= 0.0:
				try_cast(2, ep)
			elif best < 8.0 and cds[1] <= 0.0:
				try_cast(1, ep)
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
