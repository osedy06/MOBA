# MOBA PvP (prototipo en Godot 4)

MOBA de 2 carriles **full PvP**: sin creeps, sin farmeo, sin oro. Se gana peleando.

![Vista del mapa](docs/vista-mapa.png)

## Cómo abrirlo

1. Descarga **Godot 4.7** (versión estándar, no .NET): https://godotengine.org/download
2. Abre Godot → *Importar* → selecciona `project.godot` de esta carpeta.
3. Dale a **Play** (F5).

### Jugar en red

- Un jugador pulsa **Crear partida** (puerto UDP `7777`). Puede añadir bots para practicar.
- Los demás escriben la IP del host y pulsan **Unirse**.
- En la misma red (LAN) basta la IP local del host. Por internet el host debe abrir el puerto 7777 UDP en su router, o usar algo tipo Tailscale/ZeroTier/Radmin VPN.
- Los equipos se reparten solos para que siempre queden parejos.

## Controles

| Tecla | Acción |
|---|---|
| Clic derecho | Mover / atacar (clic sobre un enemigo o estructura) |
| Q / W / E | Habilidades, apuntan hacia el mouse |
| S | Parar |
| Y | Fijar / soltar cámara |
| Espacio (mantener) | Centrar cámara en tu héroe |
| Flechas o bordes de pantalla | Mover la cámara |
| Rueda | Zoom |

## Reglas

- **Mapa espejado**: el mapa es simétrico respecto a la diagonal, así que ningún equipo tiene ventaja de terreno. Todo el suelo es plano.
- **Carriles**: top y bot, cada uno con una torre (titán de carril) por equipo y una **zona de pelea limpia** en la esquina.
- **Núcleo de singularidad**: plataforma central con 4 puentes que conectan con ambos carriles para rotar.
- **Zona de colosos**: cada base es un disco plano donde está el Coloso. Dentro de tu base te curas rápido y tu Coloso dispara a los enemigos.
- El **Coloso tiene escudo** mientras sus 2 torres sigan en pie. Tumba al menos una torre para poder pegarle.
- **Gana** el equipo que destruya el Coloso enemigo.
- Al morir reapareces en tu base en 6 s.

## Héroes del prototipo

| Héroe | Rol | Q | W | E |
|---|---|---|---|---|
| Duelista del Reactor | Cuerpo a cuerpo | Tajo: cono frontal, 130 | Embestida: carga de 9 m, 80 | Terremoto: área 5 m, 150 y ralentiza |
| Francotirador Cuántico | A distancia | Plasma: proyectil esquivable, 140 | Salto: teletransporte 7 m | Lluvia orbital: área 4 m tras 0.8 s, 180 |

Los números están en `scripts/game_data.gd` para balancear fácil.

## Estructura del código

| Archivo | Qué hace |
|---|---|
| `scripts/game_data.gd` | Todos los datos: héroes, estructuras, posiciones del mapa |
| `scripts/map_builder.gd` | Construye el mapa en bloques y la navegación |
| `scripts/hero.gd` | Héroe: movimiento, ataques, habilidades, bot de práctica |
| `scripts/structure.gd` | Torres y Colosos |
| `scripts/game.gd` | Partida: red, spawns, proyectiles, efectos, cámara, input |
| `scripts/hud.gd` | Interfaz |
| `scripts/main.gd` | Menú, crear/unirse a partida |

El servidor (host) simula todo: los clientes sólo mandan órdenes. Así nadie puede hacer trampa moviendo su héroe o cambiando su vida.

## Modelos de Blender

Ahora los héroes, torres y colosos son bloques. Para meter modelos:

1. En Blender, exporta como **glTF 2.0 (.glb)** con el personaje mirando a **+Y en Blender** (queda mirando a +Z en Godot), a escala real (~2 m de alto un héroe).
2. Guarda el `.glb` en `assets/` dentro del proyecto; Godot lo importa solo.
3. En `hero.gd` → `_build_visual()` (o `structure.gd`) cambia los bloques por `load("res://assets/tu_modelo.glb").instantiate()` y añádelo a `_visual`.

## Pruebas automáticas (opcional)

```
godot --headless -- --host --bots=3 --quit-after=30 --autoplay
godot --headless -- --join=127.0.0.1 --hero=tirador --quit-after=25 --autoplay
```

## Próximos pasos sugeridos

- Pasar más héroes del roster (30 clases en 5 roles) a `game_data.gd`.
- Selección de héroe con vista previa y elección de facción (Aethel-Prime / Ignis-V).
- Modelos y animaciones desde Blender.
- Servidor dedicado y matchmaking 5v5.
