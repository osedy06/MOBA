extends Node3D
## Torre de carril o Coloso de base. El servidor decide daño y disparos;
## la vida llega a los clientes por RPC.

const GD := preload("res://scripts/game_data.gd")
const V := preload("res://scripts/visuals.gd")

var game: Node
var team := 0
var kind := "torre"
var lane := -1
var hp := 1.0
var max_hp := 1.0
var attack_range := 10.0
var dmg := 100.0
var interval := 1.0
var radius := 2.0
var destroyed := false

var _atk_t := 0.0
var _visual: Node3D
var _bar
var _shield: MeshInstance3D
var _muzzle_y := 5.0


func setup(d: Dictionary, g: Node) -> void:
	game = g
	name = d["id"]
	team = d["team"]
	kind = d["kind"]
	lane = d["lane"]
	position = d["pos"]
	var st: Dictionary = GD.STRUCTURE_STATS[kind]
	max_hp = st["hp"]
	hp = max_hp
	attack_range = st["range"]
	dmg = st["dmg"]
	interval = st["interval"]
	radius = st["radius"]
	add_to_group("targetable")
	add_to_group("structures")
	_build_visual()


func _build_visual() -> void:
	var c: Color = GD.TEAM_COLORS[team]
	_visual = Node3D.new()
	add_child(_visual)
	var stone := V.mat(Color(0.28, 0.28, 0.33))
	var glow := V.mat(c, 3.0)
	if kind == "torre":
		V.cylinder(_visual, 2.0, 0.8, stone, Vector3(0, 0.4, 0))
		V.cylinder(_visual, 0.9, 4.0, stone, Vector3(0, 2.8, 0), 0.6)
		V.ring(_visual, 1.6, 0.15, glow, Vector3(0, 0.9, 0))
		var crystal := V.sphere(_visual, 0.8, glow, Vector3(0, 5.6, 0))
		crystal.scale = Vector3(0.8, 1.4, 0.8)
		_muzzle_y = 5.6
		_bar = V.HpBar.new(3.0, c)
		_bar.position = Vector3(0, 7.6, 0)
	else:
		# Coloso: figura gigante en bloques sobre su pedestal.
		V.cylinder(_visual, 4.5, 1.0, stone, Vector3(0, 0.5, 0))
		V.ring(_visual, 4.2, 0.25, glow, Vector3(0, 1.05, 0))
		var armor := V.mat(c.darkened(0.45))
		armor.metallic = 0.8
		for side in [-1.0, 1.0]:
			V.box(_visual, Vector3(1.2, 3.5, 1.4), armor, Vector3(side * 1.1, 2.8, 0))
			V.box(_visual, Vector3(1.0, 3.2, 1.0), armor, Vector3(side * 2.8, 6.4, 0))
			V.box(_visual, Vector3(1.4, 0.8, 1.4), glow, Vector3(side * 2.4, 8.2, 0))
		V.box(_visual, Vector3(3.8, 4.0, 2.2), armor, Vector3(0, 6.5, 0))
		V.sphere(_visual, 0.6, glow, Vector3(0, 6.8, 1.15))
		V.box(_visual, Vector3(1.4, 1.4, 1.4), armor, Vector3(0, 9.3, 0))
		V.box(_visual, Vector3(0.9, 0.25, 0.2), glow, Vector3(0, 9.4, 0.72))
		var blade := V.box(_visual, Vector3(0.4, 6.0, 0.15), glow, Vector3(3.2, 7.0, 1.4))
		blade.rotation_degrees = Vector3(30, 0, 0)
		# Mira hacia el centro del mapa.
		_visual.rotation.y = atan2(-position.x, -position.z)
		_muzzle_y = 8.0
		var sh_mat := V.mat(Color(c, 0.18), 1.5, true)
		_shield = V.sphere(self, 6.5, sh_mat, Vector3(0, 4.0, 0))
		_bar = V.HpBar.new(5.0, c)
		_bar.position = Vector3(0, 12.0, 0)
	add_child(_bar)
	_bar.set_ratio(1.0)


func is_invulnerable() -> bool:
	if kind != "coloso":
		return false
	for s in get_tree().get_nodes_in_group("structures"):
		if s.kind == "torre" and s.team == team and not s.destroyed:
			return true
	return false


func is_targetable() -> bool:
	return not destroyed and not is_invulnerable()


func take_damage(amount: float, _source: Node, _opts := {}) -> void:
	if not multiplayer.is_server() or not is_targetable() or game.game_over:
		return
	hp = max(0.0, hp - amount)
	if hp <= 0.0:
		destroyed = true
	sync_state.rpc(hp, destroyed)
	if destroyed:
		game.on_structure_destroyed(self)


@rpc("authority", "call_local", "reliable")
func sync_state(new_hp: float, is_destroyed: bool) -> void:
	hp = new_hp
	destroyed = is_destroyed


func _process(_delta: float) -> void:
	_bar.set_ratio(hp / max_hp)
	_bar.visible = not destroyed
	if destroyed:
		_visual.position.y = move_toward(_visual.position.y, -3.0 if kind == "torre" else -5.0, _delta * 2.0)
	if _shield:
		_shield.visible = is_invulnerable() and not destroyed


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or destroyed or game.game_over:
		return
	_atk_t -= delta
	if _atk_t > 0.0:
		return
	var best: Node = null
	var best_d := attack_range
	for h in get_tree().get_nodes_in_group("heroes"):
		if h.team == team or not h.is_targetable():
			continue
		var d := GD.flat_dist(h.position, position)
		if d <= best_d:
			best_d = d
			best = h
	if best:
		_atk_t = interval
		game.fx_beam.rpc(position + Vector3(0, _muzzle_y, 0), best.position + Vector3(0, 1.0, 0), GD.TEAM_COLORS[team], 0.35)
		best.take_damage(dmg, self)
