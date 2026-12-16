extends RefCounted
## Datos fijos del juego: equipos, mapa, héroes y estructuras.
## El mapa es simétrico respecto a la línea x = z: al cambiar (x, z) por (z, x)
## la base azul queda donde la roja y cada carril queda sobre sí mismo.
## Así ningún equipo tiene ventaja de terreno.

const TEAM_BLUE := 0
const TEAM_RED := 1
const TEAM_NAMES := ["Azul", "Rojo"]
const TEAM_COLORS := [Color(0.25, 0.6, 1.0), Color(1.0, 0.35, 0.12)]

# Bases (zona de colosos): discos planos, ahí se pelea el final de la partida.
const BASE_POS := [Vector3(-50, 0, 50), Vector3(50, 0, -50)]
const BASE_RADIUS := 16.0
const SPAWN_POS := [Vector3(-58, 0, 58), Vector3(58, 0, -58)]

# Carriles: base azul -> esquina -> base roja.
const LANE_TOP_CORNER := Vector3(-50, 0, -50)
const LANE_BOT_CORNER := Vector3(50, 0, 50)
const LANE_WIDTH := 8.0
const CORNER_RADIUS := 10.0

# Núcleo central y puentes que conectan con los carriles.
const CORE_RADIUS := 12.0
const BRIDGE_ENDS := [Vector3(-50, 0, -15), Vector3(-15, 0, -50), Vector3(15, 0, 50), Vector3(50, 0, 15)]
const BRIDGE_WIDTH := 5.0

const RESPAWN_TIME := 6.0
const FOUNTAIN_HEAL := 0.12 # fracción de vida por segundo dentro de la base propia

const HEROES := {
	"guerrero": {
		"name": "Duelista del Reactor",
		"hp": 1150.0,
		"speed": 7.0,
		"aa_range": 2.6,
		"aa_dmg": 65.0,
		"aa_cd": 0.9,
		"ranged": false,
		"abilities": [
			{"name": "Tajo", "cd": 5.0, "desc": "Corte frontal, 130 de daño"},
			{"name": "Embestida", "cd": 8.0, "desc": "Carga de 9 m, 80 de daño"},
			{"name": "Terremoto", "cd": 12.0, "desc": "Área de 5 m, 150 de daño y ralentiza"},
		],
	},
	"tirador": {
		"name": "Francotirador Cuántico",
		"hp": 850.0,
		"speed": 7.4,
		"aa_range": 9.0,
		"aa_dmg": 55.0,
		"aa_cd": 0.85,
		"ranged": true,
		"abilities": [
			{"name": "Plasma", "cd": 4.0, "desc": "Proyectil de 18 m, 140 de daño"},
			{"name": "Salto", "cd": 9.0, "desc": "Teletransporte de 7 m"},
			{"name": "Lluvia orbital", "cd": 12.0, "desc": "Área de 4 m tras 0.8 s, 180 de daño"},
		],
	},
}

# Torres (titanes de carril) y colosos. Posiciones espejadas entre equipos.
# Un coloso es invulnerable mientras sus dos torres sigan en pie.
const STRUCTURES := [
	{"id": "TorreAzulTop", "team": 0, "kind": "torre", "lane": 0, "pos": Vector3(-50, 0, 15)},
	{"id": "TorreAzulBot", "team": 0, "kind": "torre", "lane": 1, "pos": Vector3(-15, 0, 50)},
	{"id": "TorreRojaTop", "team": 1, "kind": "torre", "lane": 0, "pos": Vector3(15, 0, -50)},
	{"id": "TorreRojaBot", "team": 1, "kind": "torre", "lane": 1, "pos": Vector3(50, 0, -15)},
	{"id": "ColosoAzul", "team": 0, "kind": "coloso", "lane": -1, "pos": Vector3(-50, 0, 50)},
	{"id": "ColosoRojo", "team": 1, "kind": "coloso", "lane": -1, "pos": Vector3(50, 0, -50)},
]

const STRUCTURE_STATS := {
	"torre": {"hp": 3000.0, "range": 13.0, "dmg": 160.0, "interval": 1.1, "radius": 2.0},
	"coloso": {"hp": 6000.0, "range": 16.0, "dmg": 260.0, "interval": 1.3, "radius": 4.0},
}


static func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
