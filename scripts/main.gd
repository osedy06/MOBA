extends Node
## Menú principal: crear partida (host) o unirse por IP.
##
## Argumentos opcionales (después de "--"), útiles para pruebas:
##   --host                 crea partida al arrancar
##   --join=IP              se une a esa IP al arrancar
##   --hero=duelista|francotirador
##   --name=Nombre
##   --bots=N               bots al crear partida
##   --quit-after=SEG       cierra el juego tras SEG segundos (pruebas automáticas)
##   --autoplay             envía órdenes automáticas (pruebas automáticas)
##   --gfx=bajo             efectos visuales en calidad baja (PCs modestos)
##   --screenshot=RUTA.png  guarda una captura (con --cam=x,z,zoom y --shot-delay=SEG)

const GameScript := preload("res://scripts/game.gd")
const GD := preload("res://scripts/game_data.gd")
const Amb := preload("res://scripts/ambience.gd")
const PORT := 7777
const MAX_PLAYERS := 10

var game: Node3D
var menu: Control
var _name_edit: LineEdit
var _hero_opt: OptionButton
var _ip_edit: LineEdit
var _bots_spin: SpinBox
var _gfx_check: CheckBox
var _status: Label
var _args := {}


func _ready() -> void:
	_setup_input()
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_build_menu()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	if _args.has("name"):
		_name_edit.text = _args["name"]
	if _args.get("hero", "") == "francotirador":
		_hero_opt.select(1)
	if _args.get("gfx", "") == "bajo":
		_gfx_check.button_pressed = false
	if _args.has("bots"):
		_bots_spin.value = int(_args["bots"])
	if _args.has("quit-after"):
		get_tree().create_timer(float(_args["quit-after"])).timeout.connect(_quit_with_report)
	if _args.has("host"):
		_host()
	elif _args.has("join"):
		_ip_edit.text = _args["join"]
		_join()


func _setup_input() -> void:
	var keys := {
		"ability_1": KEY_Q, "ability_2": KEY_W, "ability_3": KEY_E, "ability_4": KEY_R, "stop": KEY_S,
		"cam_lock": KEY_Y, "cam_center": KEY_SPACE,
		"cam_left": KEY_LEFT, "cam_right": KEY_RIGHT, "cam_up": KEY_UP, "cam_down": KEY_DOWN,
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var ev := InputEventKey.new()
			ev.physical_keycode = keys[action]
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("order"):
		InputMap.add_action("order")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("order", mb)


func _build_menu() -> void:
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var title := Label.new()
	title.text = "MOBA PvP"
	title.add_theme_font_size_override("font_size", 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Sin creeps. Sin farmeo. A darse en la jeta."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(1, 0.7, 0.4)
	box.add_child(sub)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Tu nombre"
	_name_edit.text = "Jugador"
	box.add_child(_name_edit)
	_hero_opt = OptionButton.new()
	_hero_opt.add_item("Duelista del Reactor (cuerpo a cuerpo)")
	_hero_opt.add_item("Francotirador Cuántico (a distancia)")
	box.add_child(_hero_opt)
	_gfx_check = CheckBox.new()
	_gfx_check.text = "Efectos visuales altos (niebla volumétrica, reflejos, más partículas)"
	_gfx_check.button_pressed = true
	box.add_child(_gfx_check)

	var host_row := HBoxContainer.new()
	box.add_child(host_row)
	var bots_lbl := Label.new()
	bots_lbl.text = "Bots:"
	host_row.add_child(bots_lbl)
	_bots_spin = SpinBox.new()
	_bots_spin.min_value = 0
	_bots_spin.max_value = 9
	_bots_spin.value = 1
	host_row.add_child(_bots_spin)
	var host_btn := Button.new()
	host_btn.text = "Crear partida"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(_host)
	host_row.add_child(host_btn)

	var join_row := HBoxContainer.new()
	box.add_child(join_row)
	_ip_edit = LineEdit.new()
	_ip_edit.text = "127.0.0.1"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(_ip_edit)
	var join_btn := Button.new()
	join_btn.text = "Unirse"
	join_btn.pressed.connect(_join)
	join_row.add_child(join_btn)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_status)


func _hero_choice() -> String:
	return "francotirador" if _hero_opt.selected == 1 else "duelista"


func _start_game() -> void:
	menu.visible = false
	Amb.high_quality = _gfx_check.button_pressed
	game = GameScript.new()
	game.name = "Game"
	add_child(game)
	game.back_to_menu.connect(_back_to_menu)
	if _args.has("autoplay"):
		_autoplay()
	if _args.has("screenshot"):
		_screenshot(_args["screenshot"])


## --screenshot=ruta.png [--cam=x,z,zoom]: guarda una captura tras unos segundos.
func _screenshot(path: String) -> void:
	await get_tree().create_timer(float(_args.get("shot-delay", "6"))).timeout
	if _args.has("cam") and game:
		var c: PackedStringArray = _args["cam"].split(",")
		game.cam_locked = false
		game.cam_focus = Vector3(float(c[0]), 0, float(c[1]))
		game.cam_zoom = float(c[2])
		game.cam_zoom_target = game.cam_zoom
		await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("captura guardada en ", path)


func _host() -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS)
	if err != OK:
		_status.text = "No se pudo crear la partida (puerto %d ocupado?)" % PORT
		return
	multiplayer.multiplayer_peer = peer
	_start_game()
	await get_tree().physics_frame
	game.req_join(_name_edit.text, _hero_choice())
	for i in int(_bots_spin.value):
		var htype: String = ["duelista", "francotirador"][i % 2]
		game.server_add_player(0, "Bot %d" % (i + 1), htype, true)
	print("[host] partida creada en el puerto %d" % PORT)


func _join() -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(_ip_edit.text.strip_edges(), PORT)
	if err != OK:
		_status.text = "No se pudo conectar."
		return
	multiplayer.multiplayer_peer = peer
	_status.text = "Conectando..."
	_start_game()


func _on_connected() -> void:
	print("[cliente] conectado, id %d" % multiplayer.get_unique_id())
	game.req_join.rpc_id(1, _name_edit.text, _hero_choice())


func _on_connection_failed() -> void:
	_back_to_menu()
	_status.text = "No se pudo conectar al servidor."


func _on_server_disconnected() -> void:
	_back_to_menu()
	_status.text = "El servidor cerró la partida."


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		print("[host] jugador conectado: %d" % id)


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and game:
		game.server_remove_player(id)


func _back_to_menu() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if game:
		game.queue_free()
		game = null
	menu.visible = true


# ---------------------------------------------------------------- pruebas automáticas

func _autoplay() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = multiplayer.get_unique_id()
	while is_inside_tree() and game:
		await get_tree().create_timer(0.7).timeout
		if game == null or game.local_hero == null:
			continue
		var me: Node = game.local_hero
		var enemy: Node = null
		for h in game.heroes():
			if h.team != me.team and not h.is_dead:
				enemy = h
		if enemy and rng.randf() < 0.6:
			game.req_attack.rpc_id(1, game.get_path_to(enemy))
			game.req_cast.rpc_id(1, rng.randi_range(0, 3), enemy.position)
		else:
			game.req_move.rpc_id(1, Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-60, 60)))


func _quit_with_report() -> void:
	if game:
		var role := "host" if multiplayer.is_server() else "cliente"
		print("[%s] marcador %d-%d, fin=%s" % [role, game.score[0], game.score[1], str(game.game_over)])
		for h in game.heroes():
			print("[%s] %s equipo=%d pos=(%.1f, %.1f) hp=%d K=%d D=%d" % [role, h.player_name, h.team, h.position.x, h.position.z, int(h.hp), h.kills, h.deaths])
		for s in get_tree().get_nodes_in_group("structures"):
			print("[%s] %s hp=%d caída=%s" % [role, s.name, int(s.hp), str(s.destroyed)])
	get_tree().quit()
