extends CanvasLayer
## Interfaz de la partida: marcador, vida, habilidades, muertes y victoria.

const GD := preload("res://scripts/game_data.gd")
const MinimapScript := preload("res://scripts/minimap.gd")

var game: Node

var _score: Label
var _towers: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _ability_labels: Array[Label] = []
var _ability_panels: Array[PanelContainer] = []
var _center: Label
var _passive: Label
var _feed: VBoxContainer
var _end_panel: PanelContainer
var _end_label: Label
var minimap: Control


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	_score = _label(28)
	_score.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_score.offset_top = 10
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_score)

	_towers = _label(16)
	_towers.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_towers.offset_top = 48
	_towers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_towers)

	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.offset_left = -360
	_feed.offset_right = -16
	_feed.offset_top = 16
	root.add_child(_feed)

	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -175
	bottom.offset_bottom = -16
	bottom.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(bottom)

	var hp_row := CenterContainer.new()
	bottom.add_child(hp_row)
	var hp_box := Control.new()
	hp_box.custom_minimum_size = Vector2(480, 26)
	hp_row.add_child(hp_box)
	_hp_bar = ProgressBar.new()
	_hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.25, 0.85, 0.35)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	hp_box.add_child(_hp_bar)
	_hp_label = _label(16)
	_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_box.add_child(_hp_label)

	var abil_row := HBoxContainer.new()
	abil_row.alignment = BoxContainer.ALIGNMENT_CENTER
	abil_row.add_theme_constant_override("separation", 10)
	bottom.add_child(abil_row)
	_passive = _label(14)
	_passive.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_passive.modulate = Color(1, 0.85, 0.5)
	bottom.add_child(_passive)
	bottom.move_child(_passive, 0)
	for i in 4:
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(170, 70)
		var l := _label(15)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p.add_child(l)
		abil_row.add_child(p)
		_ability_panels.append(p)
		_ability_labels.append(l)

	var help := _label(13)
	help.text = "Clic derecho: mover / atacar (sostenido: seguir el mouse)\nQ W E R: habilidades (al mouse)   S: parar\nY: fijar cámara   Espacio: centrar en tu héroe\nBordes, flechas o rueda presionada: mover cámara\nRueda: zoom   Minimapa: clic izq. cámara, der. mover"
	help.modulate = Color(1, 1, 1, 0.7)
	help.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	help.offset_left = 16
	help.offset_top = 90
	root.add_child(help)

	_center = _label(36)
	_center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(_center)

	_end_panel = PanelContainer.new()
	_end_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_end_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_end_panel.visible = false
	var end_box := VBoxContainer.new()
	end_box.add_theme_constant_override("separation", 16)
	_end_panel.add_child(end_box)
	_end_label = _label(44)
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_box.add_child(_end_label)
	var btn := Button.new()
	btn.text = "Volver al menú"
	btn.pressed.connect(func(): game.back_to_menu.emit())
	end_box.add_child(btn)
	root.add_child(_end_panel)

	minimap = MinimapScript.new()
	minimap.game = game
	minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.offset_left = -316
	minimap.offset_top = -226
	minimap.offset_right = -16
	minimap.offset_bottom = -16

	_ignore_mouse(root)
	root.add_child(minimap)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_end_panel.mouse_filter = Control.MOUSE_FILTER_STOP


func _ignore_mouse(n: Node) -> void:
	if n is Control:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	return l


func _process(_delta: float) -> void:
	if game == null:
		return
	_score.text = "AZUL  %d   —   %d  ROJO" % [game.score[0], game.score[1]]
	var towers := [0, 0]
	for s in get_tree().get_nodes_in_group("structures"):
		if s.kind == "torre" and not s.destroyed:
			towers[s.team] += 1
	_towers.text = "Torres en pie:  Azul %d / %d   —   Rojo %d / %d" % [towers[0], GD.LANE_COUNT, towers[1], GD.LANE_COUNT]

	var h: Node = game.local_hero
	if h == null or not is_instance_valid(h):
		_center.text = "" if multiplayer.multiplayer_peer is OfflineMultiplayerPeer else "Conectando..."
		return
	_hp_bar.max_value = h.max_hp
	_hp_bar.value = h.hp
	_hp_label.text = "%s (%s)  %d / %d   K %d  D %d" % [h.player_name, h.data["name"], int(h.hp), int(h.max_hp), h.kills, h.deaths]
	var pas: Dictionary = h.data["passive"]
	var stacks := ""
	if h.hero_type == "duelista":
		stacks = "  [%d/3]" % h.passive_stacks
	elif h.hero_type == "francotirador":
		stacks = "  [%d/4]" % h.passive_stacks
	_passive.text = "Pasiva: %s%s  —  %s" % [pas["name"], stacks, pas["desc"]]
	for i in 4:
		var a: Dictionary = h.data["abilities"][i]
		var cd: float = h.cds[i]
		var key: String = ["Q", "W", "E", "R"][i]
		if cd > 0.0:
			_ability_labels[i].text = "%s  %s\n%.1f s" % [key, a["name"], cd]
			_ability_panels[i].modulate = Color(0.55, 0.55, 0.55)
		else:
			_ability_labels[i].text = "%s  %s\nlista" % [key, a["name"]]
			_ability_panels[i].modulate = Color(1, 1, 1)
	if game.game_over:
		_center.text = ""
	elif h.is_dead:
		_center.text = "Caíste. Reapareces en %d s" % ceili(h.respawn_left)
	elif h.status == "Aturdido" or h.status == "Inmovilizado":
		_center.text = h.status
	else:
		_center.text = ""


func add_feed(killer: String, victim: String, killer_team: int) -> void:
	var l := _label(16)
	l.text = "%s  ⚔  %s" % [killer, victim]
	l.modulate = GD.TEAM_COLORS[killer_team].lightened(0.3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.add_child(l)
	if _feed.get_child_count() > 6:
		_feed.get_child(0).queue_free()
	get_tree().create_timer(8.0).timeout.connect(func(): if is_instance_valid(l): l.queue_free())


func show_winner(t: int) -> void:
	var mine: bool = game.local_hero != null and is_instance_valid(game.local_hero) and game.local_hero.team == t
	_end_label.text = ("¡VICTORIA!" if mine else "DERROTA") + "\nGana el equipo " + GD.TEAM_NAMES[t]
	_end_label.modulate = GD.TEAM_COLORS[t].lightened(0.3)
	_end_panel.visible = true
