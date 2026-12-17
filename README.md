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

## Look visual del mapa

El mapa es un **terreno** donde se puede caminar por todas partes. Los carriles, puentes, núcleo y bases son caminos de piedra con luces cyan (lado azul) y naranja (lado rojo). Todo está hecho por código, sin modelos descargados, siguiendo 8 pasos (modelo, color base, textura, shading, luces, niebla, partículas y post-proceso):

- **Terreno** (`shaders/terreno.gdshader`): losas con juntas, grietas y charcos que brillan como espejo en los caminos; fuera del camino, suelo frío con vetas cuánticas del lado azul, roca quemada con grietas de lava del lado rojo y tierra violeta cerca del núcleo. Alrededor, acantilados.
- **Cobertura**: rocas con cristales entre carriles (tienen colisión, sirven para esconderse). Están puestas para el lado azul y espejadas para el rojo.
- **Núcleo de Singularidad**: muro con 4 entradas (una por puente), 8 braseros con fuego y un agujero negro con disco de acreción girando (`shaders/agujero.gdshader`).
- **Bases**: pilones con cristales (azul) o púas de forja con fuego (rojo), y Colosos más grandes con detalles de su facción.
- **Luces**: luna fría, faroles cálidos en las zonas de pelea, luces de facción en bases, torres y cristales.
- **Niebla, partículas y post-proceso**: niebla volumétrica suave, polvo estelar, chispas de forja, motas cuánticas, glow, contraste, oclusión ambiental, reflejos, viñeta y grano.
- **Cielo** (`shaders/cielo.gdshader`): nebulosa azul del lado azul, roja del lado rojo y estrellas.

Si el PC va lento, desmarca **Efectos visuales altos** en el menú (o arranca con `-- --gfx=bajo`): apaga la niebla volumétrica, SSAO, reflejos y el grano, y reduce las partículas.

![Base azul](docs/vista-base-azul.png)
![Base roja](docs/vista-base-roja.png)

## Controles

| Tecla | Acción |
|---|---|
| Clic derecho | Mover / atacar (clic sobre un enemigo o estructura) |
| Q / W / E / R | Habilidades (R = definitiva), apuntan hacia el mouse |
| S | Parar |
| Y | Fijar / soltar cámara |
| Espacio (mantener) | Centrar cámara en tu héroe |
| Flechas o bordes de pantalla | Mover la cámara |
| Rueda | Zoom |

## Reglas

- **Mapa espejado**: el mapa es simétrico respecto a la diagonal, así que ningún equipo tiene ventaja de terreno. Todo el suelo es plano y se puede caminar fuera de los caminos; las rocas con cristales bloquean el paso.
- **Carriles**: top y bot, cada uno con una torre (titán de carril) por equipo y una **zona de pelea limpia** en la esquina.
- **Núcleo de singularidad**: plaza central amurallada con 4 entradas; los puentes la conectan con ambos carriles para rotar.
- **Zona de colosos**: cada base es un disco plano donde está el Coloso. Dentro de tu base te curas rápido y tu Coloso dispara a los enemigos.
- El **Coloso tiene escudo** mientras sus 2 torres sigan en pie. Tumba al menos una torre para poder pegarle.
- **Gana** el equipo que destruya el Coloso enemigo.
- Al morir reapareces en tu base en 6 s.

## Campeones del prototipo

Los kits salen del [compendio de campeones](docs/compendio-campeones.pdf) (1 pasiva, Q, W, E y R).

**Duelista del Reactor** (Ignis-V, esgrimista, cuerpo a cuerpo)
- Pasiva, Punto Débil Térmico: cada 3er golpe básico al mismo campeón hace +50 de daño verdadero y baja 1 s los enfriamientos.
- Q, Estocada de Plasma: se desliza 6 m, 110 de daño en línea.
- W, Guardia Refleja: 0.75 s inmune a habilidades; si bloquea control de masas, aturde 1 s al atacante.
- E, Paso Lateral: esquiva 4 m hacia un flanco; los 2 golpes siguientes son críticos (x1.75).
- R, Duelo a Muerte: marca a un rival 6 s; cada golpe suma +40 verdadero y al 4o explota curando 200 a aliados cercanos.

**Francotirador Cuántico** (Aethel-Prime, alcance)
- Pasiva, Calibración Balística: cada 4o disparo tiene +4 m de alcance y +50% de daño verdadero.
- Q, Disparo Perforante: carga 0.4 s, tiro de 24 m que atraviesa a todos, 160.
- W, Trampa de Estasis: sensor invisible para el rival (máx. 2); inmoviliza 1.5 s.
- E, Retroceso Magnético: red que ralentiza y salto de 6 m hacia atrás.
- R, Disparo Orbital: proyectil teledirigido imparable a 45 m, 260 + 25% de la vida que falta.

Los números están en `scripts/game_data.gd` (textos) y `scripts/hero.gd` (lógica). Adaptaciones al prototipo: no hay sistema de energía ni de armadura todavía, así que "restaura energía" se tradujo en bajar enfriamientos y "atraviesa armadura" en daño verdadero extra. La parte de "revelar" de la trampa queda para cuando haya niebla de guerra.

Prueba automática de los kits: `godot --headless --script res://tests/test_kits.gd`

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
