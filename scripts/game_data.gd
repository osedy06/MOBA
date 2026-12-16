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

# Kits sacados de docs/compendio-campeones.pdf (1 pasiva, Q, W, E y R).
# "faction" es la facción del lore; en partida el color lo pone el equipo.
const HEROES := {
	"duelista": {
		"name": "Duelista del Reactor",
		"faction": "Ignis-V",
		"role": "Asesino físico / esgrimista",
		"hp": 1050.0,
		"speed": 7.4,
		"aa_range": 2.6,
		"aa_dmg": 60.0,
		"aa_cd": 0.85,
		"ranged": false,
		"passive": {"name": "Punto Débil Térmico", "desc": "Cada 3er golpe básico al mismo campeón da en su punto débil: +50 de daño verdadero y reduce 1 s sus enfriamientos."},
		"abilities": [
			{"name": "Estocada de Plasma", "cd": 6.0, "desc": "Se desliza 6 m clavando el estoque: 110 de daño en línea."},
			{"name": "Guardia Refleja", "cd": 14.0, "desc": "0.75 s inmune a habilidades. Si bloquea control de masas, aturde 1 s al atacante."},
			{"name": "Paso Lateral", "cd": 9.0, "desc": "Esquiva 4 m hacia un flanco. Sus próximos 2 golpes son críticos (x1.75)."},
			{"name": "Duelo a Muerte", "cd": 45.0, "desc": "Marca a un rival (8 m) 6 s. Al acertarle 4 golpes: +40 verdadero cada uno y explosión que cura 200 a aliados cercanos."},
		],
	},
	"francotirador": {
		"name": "Francotirador Cuántico",
		"faction": "Aethel-Prime",
		"role": "Tirador / alcance",
		"hp": 820.0,
		"speed": 7.0,
		"aa_range": 10.0,
		"aa_dmg": 55.0,
		"aa_cd": 0.95,
		"ranged": true,
		"passive": {"name": "Calibración Balística", "desc": "Cada 4o disparo básico tiene +4 m de alcance y hace 50% más como daño verdadero."},
		"abilities": [
			{"name": "Disparo Perforante", "cd": 8.0, "desc": "Carga 0.4 s y dispara un tiro de 24 m que atraviesa a todos: 160 de daño."},
			{"name": "Trampa de Estasis", "cd": 12.0, "desc": "Sensor invisible para el rival (máx. 2). Al pisarlo: inmoviliza 1.5 s y 60 de daño."},
			{"name": "Retroceso Magnético", "cd": 11.0, "desc": "Dispara una red que ralentiza 2 s (40 de daño) y salta 6 m hacia atrás."},
			{"name": "Disparo Orbital", "cd": 55.0, "desc": "Fija a un campeón a 45 m y dispara un proyectil teledirigido imparable: 260 + 25% de la vida que le falta."},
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
