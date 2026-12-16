extends SceneTree
## Prueba de los kits: godot --headless --script res://tests/test_kits.gd

const GameScript := preload("res://scripts/game.gd")
var fails := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1

func wait(sec: float) -> void:
	await create_timer(sec, true, true).timeout

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var peer := ENetMultiplayerPeer.new()
	peer.create_server(7788, 4)
	root.multiplayer.multiplayer_peer = peer
	for a in ["ability_1", "ability_2", "ability_3", "ability_4", "order", "stop", "cam_lock", "cam_center", "cam_left", "cam_right", "cam_up", "cam_down"]:
		InputMap.add_action(a)
	var g = GameScript.new()
	root.add_child(g)
	await wait(0.5)
	g.server_add_player(0, "Duel", "duelista", true)
	g.server_add_player(0, "Franco", "francotirador", true)
	await wait(0.2)
	var d = g.heroes()[0]
	var f = g.heroes()[1]
	for h in [d, f]:
		h.is_bot = false
		h.order_stop() # el bot pudo haber dejado una ruta a medias
	d.position = Vector3(-50, 0, 0); f.position = Vector3(-50, 0, -10)
	check(d.team != f.team, "equipos distintos")

	# Disparo perforante golpea.
	var hp0: float = d.hp
	f.try_cast(0, d.position)
	await wait(1.0)
	check(d.hp <= hp0 - 159.0, "Disparo Perforante hace 160 (%.0f -> %.0f)" % [hp0, d.hp])

	# Guardia refleja bloquea la red (cc) y aturde al francotirador.
	d.position = Vector3(-50, 0, -4); f.position = Vector3(-50, 0, -10)
	hp0 = d.hp
	d.try_cast(1, f.position)
	f.try_cast(2, d.position)
	await wait(0.4)
	check(abs(d.hp - hp0) < 0.1, "Guardia Refleja bloquea la red")
	check(f.status == "Aturdido", "Guardia Refleja aturde al atacante (estado: %s)" % f.status)
	await wait(1.2)

	# Trampa inmoviliza.
	f.position = Vector3(-50, 0, -20); d.position = Vector3(-50, 0, 0)
	f.cds[1] = 0.0
	f.try_cast(1, Vector3(-50, 0, -14))
	d.order_move(Vector3(-50, 0, -25))
	var rooted := false
	for i in 30:
		await wait(0.1)
		if d.status == "Inmovilizado":
			rooted = true
			break
	check(rooted, "Trampa de Estasis inmoviliza")
	await wait(1.6)

	# Estocada desplaza.
	d.order_stop(); d.position = Vector3(-50, 0, 10)
	var p0: Vector3 = d.position
	d.try_cast(0, Vector3(-50, 0, 30))
	check(d.position.distance_to(p0) > 5.0, "Estocada de Plasma desplaza ~6 m")

	# Duelo: 4 golpes curan.
	d.position = Vector3(-50, 0, 0); f.position = Vector3(-50, 0, 2)
	d.hp = 500.0
	f.hp = f.max_hp
	d.try_cast(3, f.position)
	check(d.status.begins_with("Duelo") or d._duel_target == f, "Duelo a Muerte marca al rival")
	for i in 4:
		d.deal(f, 10.0)
	check(d.hp >= 699.0, "Duelo completo cura 200 (hp %.0f)" % d.hp)

	# Disparo orbital persigue.
	d.hp = d.max_hp
	f.position = Vector3(-50, 0, -30); d.position = Vector3(-50, 0, 5)
	d.order_move(Vector3(-50, 0, 15))
	hp0 = d.hp
	f.try_cast(3, d.position)
	await wait(3.0)
	check(d.hp <= hp0 - 259.0, "Disparo Orbital teledirigido impacta (%.0f -> %.0f)" % [hp0, d.hp])

	print("FALLOS: %d" % fails)
	quit(1 if fails > 0 else 0)
