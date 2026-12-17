"""Modelos de torres y Colosos para Singularidad: Guerra de Mundos.

Se corre dentro de Blender (5.1+), por ejemplo:
  - en Claude Desktop con el conector de Blender: "corre tools/blender/modelos.py"
  - en Blender: pestaña Scripting > abrir este archivo > Run Script
  - por consola: blender -b -P tools/blender/modelos.py
  - o con el módulo bpy de pip: python tools/blender/modelos.py

Crea los modelos y los exporta como .glb a assets/modelos/ (al lado del proyecto):
  torre_*, coloso_*, pilon_* (azul y rojo), brasero, roca_* (azul, rojo, nucleo)
Todo se arma con piezas simples (cajas, cilindros, conos) con bisel, sin texturas.
El frente de cada modelo mira hacia -Y de Blender (en Godot queda hacia +Z).
Los objetos vacíos que se llaman "fuego..." marcan dónde Godot pone llamas.

Para cambiar un modelo: edita la función torre() o coloso() y vuelve a correr el script.
Medidas en metros. La torre dispara desde el cristal (5.6 m) y el Coloso mide ~15 m.
"""
import math
import os
import sys

import bpy

# Carpeta de salida: assets/modelos del proyecto (dos niveles arriba de este archivo).
try:
    _AQUI = os.path.dirname(os.path.abspath(__file__))
except NameError:
    _AQUI = os.path.dirname(bpy.data.filepath) if bpy.data.filepath else os.getcwd()
SALIDA = os.path.normpath(os.path.join(_AQUI, "..", "..", "assets", "modelos"))
if "--salida" in sys.argv:
    SALIDA = sys.argv[sys.argv.index("--salida") + 1]

# Paletas por facción.
FACCIONES = {
    "azul": {  # Aethel-Prime, cuántico
        "armadura": (0.10, 0.11, 0.24),
        "placa": (0.22, 0.24, 0.45),
        "detalle": (0.85, 0.65, 0.25),
        "brillo": (0.30, 0.80, 1.00),
        "fuerza": 3.0,
    },
    "rojo": {  # Ignis-V, forja
        "armadura": (0.09, 0.07, 0.07),
        "placa": (0.25, 0.10, 0.07),
        "detalle": (0.55, 0.45, 0.40),
        "brillo": (1.00, 0.42, 0.08),
        "fuerza": 3.5,
    },
}


# ------------------------------------------------------------------ utilidades

def limpiar():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials):
        for item in list(coll):
            if item.users == 0:
                coll.remove(item)


def material(nombre, color, metal=0.8, rugosidad=0.35, brillo=None, fuerza=0.0):
    m = bpy.data.materials.get(nombre) or bpy.data.materials.new(nombre)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rugosidad
    if brillo is not None:
        bsdf.inputs["Emission Color"].default_value = (*brillo, 1.0)
        bsdf.inputs["Emission Strength"].default_value = fuerza
    return m


def _final(ob, mat, bisel, padre):
    if bisel > 0.0:
        mod = ob.modifiers.new("bisel", "BEVEL")
        mod.width = bisel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    for p in ob.data.polygons:
        p.use_smooth = False
    ob.data.materials.append(mat)
    if padre is not None:
        ob.parent = padre
    return ob


def caja(padre, mat, tam, pos, rot=(0, 0, 0), bisel=0.05):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=pos, rotation=[math.radians(a) for a in rot])
    ob = bpy.context.active_object
    ob.scale = tam
    bpy.ops.object.transform_apply(scale=True)
    return _final(ob, mat, bisel, padre)


def cilindro(padre, mat, r_abajo, r_arriba, alto, pos, lados=8, rot=(0, 0, 0), bisel=0.04):
    bpy.ops.mesh.primitive_cone_add(vertices=lados, radius1=r_abajo, radius2=r_arriba, depth=alto,
                                    location=pos, rotation=[math.radians(a) for a in rot])
    return _final(bpy.context.active_object, mat, bisel, padre)


def cristal(padre, mat, r, alto, pos, rot=(0, 0, 0)):
    """Cristal hexagonal con punta (prisma + pirámide)."""
    raiz = vacio(padre, "cristal", pos)
    raiz.rotation_euler = [math.radians(a) for a in rot]
    cilindro(raiz, mat, r, r, alto * 0.6, (0, 0, alto * 0.3), lados=6, bisel=0.0)
    cilindro(raiz, mat, r, 0.0, alto * 0.4, (0, 0, alto * 0.8), lados=6, bisel=0.0)
    return raiz


def vacio(padre, nombre, pos):
    ob = bpy.data.objects.new(nombre, None)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = pos
    if padre is not None:
        ob.parent = padre
    return ob


def exportar(raiz, nombre):
    os.makedirs(SALIDA, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    raiz.select_set(True)
    for ob in raiz.children_recursive:
        ob.select_set(True)
    ruta = os.path.join(SALIDA, nombre + ".glb")
    bpy.ops.export_scene.gltf(filepath=ruta, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    print("exportado", ruta)


# ------------------------------------------------------------------ torre

def torre(faccion):
    f = FACCIONES[faccion]
    arm = material(f"torre_{faccion}_armadura", f["armadura"], 0.85, 0.35)
    placa = material(f"torre_{faccion}_placa", f["placa"], 0.7, 0.45)
    det = material(f"torre_{faccion}_detalle", f["detalle"], 1.0, 0.25)
    glow = material(f"torre_{faccion}_brillo", f["brillo"], 0.0, 0.2, f["brillo"], f["fuerza"])
    raiz = vacio(None, f"torre_{faccion}", (0, 0, 0))

    # Pedestal octogonal escalonado.
    cilindro(raiz, arm, 2.1, 1.9, 0.5, (0, 0, 0.25))
    cilindro(raiz, placa, 1.75, 1.6, 0.4, (0, 0, 0.7))
    cilindro(raiz, glow, 1.95, 1.95, 0.08, (0, 0, 0.52), bisel=0.0)  # franja entre escalones
    # Columna que se afina, con anillos.
    cilindro(raiz, arm, 0.95, 0.6, 3.6, (0, 0, 2.7))
    for z in (1.6, 2.6, 3.6):
        cilindro(raiz, det, 0.88 - (z - 1.6) * 0.1, 0.84 - (z - 1.6) * 0.1, 0.12, (0, 0, z))
    # Aletas de soporte.
    for k in range(4):
        a = math.radians(45 + 90 * k)
        caja(raiz, placa, (0.25, 1.1, 2.6), (math.cos(a) * 0.95, math.sin(a) * 0.95, 1.9),
             rot=(0, 0, math.degrees(a) + 90))
        caja(raiz, glow, (0.05, 0.5, 1.4), (math.cos(a) * 1.5, math.sin(a) * 1.5, 1.8),
             rot=(0, 0, math.degrees(a) + 90), bisel=0.0)
    # Garras que sostienen el cristal.
    cilindro(raiz, det, 0.75, 0.9, 0.3, (0, 0, 4.6))
    for k in range(3):
        a = math.radians(120 * k)
        g = caja(raiz, arm, (0.2, 0.35, 1.0), (math.cos(a) * 0.5, math.sin(a) * 0.5, 5.05), bisel=0.03)
        g.rotation_euler = (math.sin(a) * math.radians(-10), math.cos(a) * math.radians(10), 0)
    # Cristal o núcleo de forja a 5.6 m.
    if faccion == "azul":
        cristal(raiz, glow, 0.42, 2.0, (0, 0, 4.7))
        for k in range(3):
            a = math.radians(60 + 120 * k)
            cristal(raiz, glow, 0.16, 0.9, (math.cos(a) * 0.5, math.sin(a) * 0.5, 4.7),
                    rot=(math.sin(a) * -25, math.cos(a) * 25, 0))
    else:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.6, location=(0, 0, 5.6))
        _final(bpy.context.active_object, glow, 0.0, raiz)
        for k in range(4):
            a = math.radians(90 * k)
            cilindro(raiz, arm, 0.16, 0.0, 1.2, (math.cos(a) * 0.55, math.sin(a) * 0.55, 6.2),
                     lados=5, rot=(math.sin(a) * -30, math.cos(a) * 30, 0), bisel=0.0)
        vacio(raiz, "fuego_cima", (0, 0, 6.1))
    exportar(raiz, f"torre_{faccion}")


# ------------------------------------------------------------------ coloso

def coloso(faccion):
    f = FACCIONES[faccion]
    arm = material(f"coloso_{faccion}_armadura", f["armadura"], 0.85, 0.35)
    placa = material(f"coloso_{faccion}_placa", f["placa"], 0.7, 0.4)
    det = material(f"coloso_{faccion}_detalle", f["detalle"], 1.0, 0.25)
    glow = material(f"coloso_{faccion}_brillo", f["brillo"], 0.0, 0.2, f["brillo"], f["fuerza"])
    piedra = material("pedestal_piedra", (0.2, 0.2, 0.22), 0.2, 0.8)
    raiz = vacio(None, f"coloso_{faccion}", (0, 0, 0))
    azul = faccion == "azul"

    # Pedestal (mismo tamaño que el de colisión del juego: radio 4.5).
    cilindro(raiz, piedra, 4.6, 4.3, 0.8, (0, 0, 0.4), lados=16)
    cilindro(raiz, arm, 4.0, 3.7, 0.5, (0, 0, 1.05), lados=16)
    cilindro(raiz, glow, 4.45, 4.45, 0.08, (0, 0, 0.82), lados=32, bisel=0.0)  # franja del pedestal
    for k in range(8):
        a = math.radians(22.5 + 45 * k)
        caja(raiz, det, (0.5, 0.9, 0.7), (math.cos(a) * 4.1, math.sin(a) * 4.1, 1.0),
             rot=(0, 0, math.degrees(a)))

    base = 1.3
    # Piernas: muslo, rodillera, espinilla, pie.
    for s in (-1, 1):
        x = s * 1.25
        caja(raiz, arm, (1.2, 1.3, 1.0), (x, 0.1, base + 0.5))  # pie
        caja(raiz, placa, (1.0, 1.0, 2.6), (x, 0, base + 2.1))  # espinilla
        caja(raiz, det, (0.9, 0.5, 0.7), (x, -0.55, base + 3.4))  # rodillera
        caja(raiz, arm, (1.2, 1.2, 2.4), (x, 0, base + 4.6))  # muslo
        caja(raiz, glow, (0.08, 0.05, 1.6), (x, -0.62, base + 2.2), bisel=0.0)
    # Cadera y cinturón.
    caja(raiz, arm, (3.4, 1.6, 1.0), (0, 0, base + 6.0))
    caja(raiz, det, (3.6, 1.7, 0.3), (0, 0, base + 6.45))
    caja(raiz, placa, (1.0, 0.2, 1.4), (0, -0.85, base + 5.6))  # faldón
    # Torso que se ensancha hacia arriba.
    cilindro(raiz, arm, 1.6, 2.4, 3.6, (0, 0, base + 8.3), lados=6)
    caja(raiz, placa, (3.6, 1.0, 2.0), (0, -0.9, base + 9.0))  # pectoral
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.55, location=(0, -1.45, base + 9.0))
    _final(bpy.context.active_object, glow, 0.0, raiz)  # núcleo del pecho
    caja(raiz, glow, (2.6, 0.05, 0.08), (0, -1.42, base + 8.0), bisel=0.0)
    # Hombreras grandes.
    for s in (-1, 1):
        cilindro(raiz, placa, 1.3, 0.9, 1.4, (s * 2.7, 0, base + 10.3), lados=6, rot=(0, s * -20, 0))
        caja(raiz, det, (1.6, 1.7, 0.25), (s * 2.9, 0, base + 9.6), rot=(0, s * -20, 0))
        # Brazo: superior, codo, antebrazo, mano.
        caja(raiz, arm, (0.9, 0.9, 2.2), (s * 3.1, 0, base + 8.3))
        cilindro(raiz, det, 0.55, 0.55, 0.6, (s * 3.1, 0, base + 7.0), lados=8, rot=(90, 0, 0))
        caja(raiz, placa, (1.1, 1.1, 2.2), (s * 3.15, -0.5, base + 6.0), rot=(25, 0, 0))
        caja(raiz, arm, (0.9, 1.0, 0.9), (s * 3.2, -1.1, base + 4.8))
        caja(raiz, glow, (0.05, 0.08, 1.6), (s * 3.75, -0.5, base + 6.0), rot=(25, 0, 0), bisel=0.0)
    # Cabeza con yelmo y visor.
    caja(raiz, arm, (1.3, 1.3, 1.5), (0, -0.1, base + 11.2))
    caja(raiz, glow, (1.0, 0.05, 0.22), (0, -0.78, base + 11.35), bisel=0.0)
    caja(raiz, placa, (1.5, 0.5, 0.5), (0, -0.55, base + 10.6))  # mandíbula
    # Espada en la mano derecha, apuntando al suelo hacia adelante.
    espada = vacio(raiz, "espada", (3.2, -1.4, base + 4.8))
    espada.rotation_euler = (math.radians(-25), 0, 0)
    caja(espada, det, (0.3, 0.3, 1.2), (0, 0, 0.1))  # mango
    caja(espada, det, (1.4, 0.4, 0.25), (0, 0, -0.55))  # guarda
    caja(espada, glow if azul else placa, (0.6, 0.12, 5.0), (0, 0, -3.2), bisel=0.02)
    caja(espada, glow, (0.08, 0.14, 4.6), (0, 0, -3.1), bisel=0.0)
    cilindro(espada, glow if azul else placa, 0.42, 0.0, 0.9, (0, 0, -6.1), lados=4, rot=(180, 0, 45), bisel=0.0)

    if azul:
        # Cristales cuánticos: corona, hombros y espalda.
        for k in range(5):
            a = (k - 2) * 22
            cristal(raiz, glow, 0.18 if k % 2 else 0.25, 1.4 if k == 2 else 1.0,
                    (math.sin(math.radians(a)) * 0.5, 0, base + 11.9), rot=(0, a, 0))
        for s in (-1, 1):
            for k in range(3):
                cristal(raiz, glow, 0.3 - k * 0.06, 2.2 - k * 0.5,
                        (s * (2.4 + k * 0.45), 0.2 + k * 0.2, base + 10.9),
                        rot=(-10 + k * 12, s * (20 + k * 15), 0))
        for k in range(3):
            cristal(raiz, glow, 0.35, 2.6 - k * 0.4, ((k - 1) * 0.9, 1.3, base + 9.5),
                    rot=(35, (k - 1) * 20, 0))
    else:
        # Forja: cuernos, púas, grietas de lava y puntos de fuego.
        for s in (-1, 1):
            cilindro(raiz, det, 0.28, 0.0, 2.2, (s * 0.75, 0, base + 12.3), lados=6,
                     rot=(0, s * -35, 0), bisel=0.0)
            for k in range(3):
                cilindro(raiz, arm, 0.3, 0.0, 1.6 - k * 0.3, (s * (2.2 + k * 0.5), 0, base + 11.2),
                         lados=5, rot=(0, s * (-25 - k * 15), 0), bisel=0.0)
            caja(raiz, glow, (0.06, 0.06, 2.4), (s * 0.7, -1.42, base + 9.0), rot=(0, s * 25, 0), bisel=0.0)
            vacio(raiz, f"fuego_hombro_{'d' if s > 0 else 'i'}", (s * 2.7, 0, base + 11.1))
        vacio(raiz, "fuego_cabeza", (0, 0, base + 12.2))
        for k in range(3):
            cilindro(raiz, arm, 0.3, 0.0, 1.8, ((k - 1) * 0.8, 1.3, base + 10.0), lados=5,
                     rot=(40, (k - 1) * 15, 0), bisel=0.0)
    exportar(raiz, f"coloso_{faccion}")


# ------------------------------------------------------------------ pilón, brasero y roca

def pilon(faccion):
    """Pilón de energía alrededor de las bases (4.6 m). Remate: cristales (azul) o púas con fuego (rojo)."""
    f = FACCIONES[faccion]
    arm = material(f"pilon_{faccion}_armadura", f["armadura"], 0.85, 0.35)
    det = material(f"pilon_{faccion}_detalle", f["detalle"], 1.0, 0.25)
    glow = material(f"pilon_{faccion}_brillo", f["brillo"], 0.0, 0.2, f["brillo"], f["fuerza"])
    raiz = vacio(None, f"pilon_{faccion}", (0, 0, 0))
    cilindro(raiz, arm, 1.05, 0.85, 0.35, (0, 0, 0.175), lados=6)
    cilindro(raiz, det, 0.8, 0.7, 0.2, (0, 0, 0.45), lados=6)
    cilindro(raiz, arm, 0.32, 0.2, 3.2, (0, 0, 2.15), lados=6)
    for k in range(3):
        a = math.radians(120 * k)
        caja(raiz, arm, (0.12, 0.5, 1.6), (math.cos(a) * 0.32, math.sin(a) * 0.32, 1.3),
             rot=(0, 0, math.degrees(a) + 90))
        caja(raiz, glow, (0.04, 0.04, 1.2), (math.cos(a) * 0.58, math.sin(a) * 0.58, 1.3), bisel=0.0)
    cilindro(raiz, det, 0.45, 0.5, 0.18, (0, 0, 3.6), lados=6)
    if faccion == "azul":
        cristal(raiz, glow, 0.22, 1.5, (0, 0, 3.65))
        for k in range(3):
            a = math.radians(40 + 120 * k)
            cristal(raiz, glow, 0.11, 0.8, (math.cos(a) * 0.25, math.sin(a) * 0.25, 3.65),
                    rot=(math.sin(a) * -28, math.cos(a) * 28, 0))
    else:
        for k in range(4):
            a = math.radians(45 + 90 * k)
            cilindro(raiz, arm, 0.1, 0.0, 0.9, (math.cos(a) * 0.32, math.sin(a) * 0.32, 4.05), lados=4,
                     rot=(math.sin(a) * -25, math.cos(a) * 25, 0), bisel=0.0)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.24, location=(0, 0, 3.85))
        _final(bpy.context.active_object, glow, 0.0, raiz)
        vacio(raiz, "fuego_cima", (0, 0, 3.95))
    exportar(raiz, f"pilon_{faccion}")


def brasero():
    """Brasero del Núcleo de Singularidad (1.3 m), con fuego arriba."""
    arm = material("brasero_armadura", (0.12, 0.11, 0.12), 0.85, 0.35)
    det = material("brasero_detalle", (0.75, 0.55, 0.25), 1.0, 0.25)
    glow = material("brasero_brasas", (1.0, 0.45, 0.12), 0.0, 0.3, (1.0, 0.45, 0.12), 4.0)
    raiz = vacio(None, "brasero", (0, 0, 0))
    cilindro(raiz, arm, 0.45, 0.35, 0.2, (0, 0, 0.1), lados=8)
    cilindro(raiz, arm, 0.18, 0.14, 0.7, (0, 0, 0.55), lados=8)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        caja(raiz, det, (0.06, 0.35, 0.6), (math.cos(a) * 0.2, math.sin(a) * 0.2, 0.5),
             rot=(0, 0, math.degrees(a) + 90), bisel=0.02)
    cilindro(raiz, det, 0.25, 0.6, 0.35, (0, 0, 1.05), lados=8)
    cilindro(raiz, glow, 0.52, 0.52, 0.06, (0, 0, 1.2), lados=8, bisel=0.0)
    for k in range(8):
        a = math.radians(22.5 + 45 * k)
        cilindro(raiz, arm, 0.07, 0.0, 0.3, (math.cos(a) * 0.58, math.sin(a) * 0.58, 1.32), lados=4, bisel=0.0)
    vacio(raiz, "fuego", (0, 0, 1.25))
    exportar(raiz, "brasero")


def roca(variante):
    """Roca con cristales de radio ~1 (el juego la escala al tamaño del obstáculo).
    Los objetos de roca se llaman "roca..." para que Godot les ponga su material con vetas."""
    colores = {"azul": (0.30, 0.80, 1.00), "rojo": (1.00, 0.45, 0.12), "nucleo": (0.65, 0.40, 1.00)}
    c = colores[variante]
    piedra = material("roca_piedra", (0.16, 0.15, 0.17), 0.1, 0.9)
    glow = material(f"roca_{variante}_cristal", c, 0.0, 0.15, c, 3.0)
    raiz = vacio(None, f"roca_{variante}", (0, 0, 0))
    tex = bpy.data.textures.get("roca_ruido") or bpy.data.textures.new("roca_ruido", "CLOUDS")
    tex.noise_scale = 0.45
    piezas = [((0, 0, 0.35), 0.85, (1.0, 1.0, 0.8)), ((0.55, 0.3, 0.2), 0.5, (1.0, 0.9, 0.8)),
              ((-0.5, 0.35, 0.2), 0.45, (0.9, 1.0, 0.9)), ((0.1, -0.6, 0.15), 0.42, (1.0, 1.0, 0.7))]
    for i, (pos, r, esc) in enumerate(piezas):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=r, location=pos)
        ob = bpy.context.active_object
        ob.name = f"roca_{i}"
        ob.scale = esc
        d = ob.modifiers.new("ruido", "DISPLACE")
        d.texture = tex
        d.strength = 0.25 * r
        _final(ob, piedra, 0.0, raiz)
    alturas = [1.6, 1.2, 1.0, 0.8, 0.7, 0.9]
    for k, h in enumerate(alturas):
        a = math.radians(30 + 60 * k + (k % 2) * 17)
        d = 0.15 + (k % 3) * 0.2
        cristal(raiz, glow, 0.09 + h * 0.08, h, (math.cos(a) * d, math.sin(a) * d, 0.55),
                rot=(math.sin(a) * -(15 + k * 5), math.cos(a) * (15 + k * 5), 0))
    exportar(raiz, f"roca_{variante}")


# ------------------------------------------------------------------ Coloso Cuántico (versión detallada)

def _esfera(padre, mat, r, pos, esc=(1, 1, 1), rot=(0, 0, 0), sub=2, nombre=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=r, location=pos,
                                         rotation=[math.radians(a) for a in rot])
    ob = bpy.context.active_object
    ob.scale = esc
    bpy.ops.object.transform_apply(scale=True)
    if nombre:
        ob.name = nombre
    ob = _final(ob, mat, 0.0, padre)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def _aro(padre, mat, r, grosor, pos, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=grosor, major_segments=32, minor_segments=6,
                                     location=pos, rotation=[math.radians(a) for a in rot])
    return _final(bpy.context.active_object, mat, 0.0, padre)


def _pivote(padre, pos, rot):
    v = vacio(padre, "pivote", pos)
    v.rotation_euler = [math.radians(a) for a in rot]
    return v


def _racimo(padre, mat, pos, n, alto, r, abre=25.0, giro=0.0):
    """Racimo de cristales que salen de un punto, abiertos en abanico."""
    for k in range(n):
        a = giro + 360.0 * k / n
        inc = abre * (0.6 + 0.4 * ((k * 7) % 3) / 2.0)
        h = alto * (1.0 if k == 0 else 0.55 + 0.15 * (k % 3))
        rr = r * (1.0 if k == 0 else 0.7)
        if k == 0:
            cristal(padre, mat, rr, h, pos)
        else:
            cristal(padre, mat, rr, h, pos,
                    rot=(math.sin(math.radians(a)) * -inc, math.cos(math.radians(a)) * inc, a))


def coloso_cuantico():
    arm = material("cc_armadura", (0.14, 0.11, 0.36), 0.85, 0.3)
    placa = material("cc_placa", (0.30, 0.26, 0.62), 0.8, 0.35)
    oro = material("cc_oro", (1.0, 0.68, 0.22), 1.0, 0.25)
    oscuro = material("cc_oscuro", (0.05, 0.05, 0.09), 0.7, 0.5)
    glow = material("cc_brillo", (0.25, 0.85, 1.0), 0.0, 0.2, (0.25, 0.85, 1.0), 3.5)
    crist = material("cc_cristal", (0.55, 0.85, 1.0), 0.0, 0.1, (0.35, 0.7, 1.0), 1.6)
    portal = material("cc_portal", (0.1, 0.3, 1.0), 0.0, 0.3, (0.15, 0.45, 1.0), 1.8)
    piedra = material("pedestal_piedra", (0.2, 0.2, 0.24), 0.4, 0.6)
    raiz = vacio(None, "coloso_azul", (0, 0, 0))

    # --- Pedestal con portal
    cilindro(raiz, piedra, 4.6, 4.4, 0.6, (0, 0, 0.3), lados=24)
    cilindro(raiz, arm, 4.2, 4.0, 0.35, (0, 0, 0.78), lados=24)
    _aro(raiz, oro, 4.1, 0.08, (0, 0, 0.96))
    cilindro(raiz, portal, 3.2, 3.2, 0.05, (0, 0, 0.97), lados=48, bisel=0.0)
    for r in (2.5, 1.7, 0.9):
        _aro(raiz, glow, r, 0.05, (0, 0, 1.0))
    for k in range(12):
        a = math.radians(15 + 30 * k)
        caja(raiz, oro if k % 2 else arm, (0.45, 0.8, 0.5), (math.cos(a) * 4.25, math.sin(a) * 4.25, 1.0),
             rot=(0, 0, math.degrees(a)), bisel=0.06)
        if k % 3 == 0:
            cristal(raiz, crist, 0.22, 1.4, (math.cos(a) * 4.0, math.sin(a) * 4.0, 1.1),
                    rot=(math.sin(a) * -15, math.cos(a) * 15, 0))
    b = 1.0  # altura de los pies

    # --- Piernas (postura abierta)
    for s in (-1, 1):
        x = s * 1.35
        caja(raiz, arm, (1.0, 1.5, 0.55), (x, -0.25, b + 0.28), bisel=0.12)  # pie
        cilindro(raiz, placa, 0.45, 0.0, 0.7, (x, -1.05, b + 0.3), lados=4, rot=(90, 45, 0), bisel=0.0)
        cilindro(raiz, arm, 0.5, 0.75, 2.6, (x, 0, b + 1.85), lados=8, bisel=0.08)  # greba
        caja(raiz, placa, (0.85, 0.4, 2.2), (x, -0.55, b + 1.9), bisel=0.12)
        caja(raiz, glow, (0.08, 0.05, 1.4), (x, -0.77, b + 1.9), bisel=0.0)
        _aro(raiz, oro, 0.72, 0.07, (x, 0, b + 3.05))
        _esfera(raiz, oro, 0.55, (x, -0.35, b + 3.35), esc=(1, 0.8, 1))  # rodilla
        cristal(raiz, crist, 0.12, 0.6, (x, -0.7, b + 3.4), rot=(-60, 0, 0))
        cilindro(raiz, arm, 0.75, 0.95, 2.3, (x * 0.92, 0, b + 4.6), lados=8, bisel=0.08)  # muslo
        caja(raiz, placa, (0.4, 1.1, 1.8), (x * 1.35, 0, b + 4.7), rot=(0, s * 8, 0), bisel=0.1)

    # --- Cadera y faldones
    caja(raiz, arm, (3.0, 1.7, 0.9), (0, 0, b + 6.0), bisel=0.15)
    _aro(raiz, oro, 1.55, 0.1, (0, 0, b + 6.45), rot=(0, 0, 0))
    for k, (px, ang) in enumerate(((-0.75, 8), (0.0, 0), (0.75, -8))):
        caja(raiz, placa, (0.75, 0.18, 1.6), (px, -0.95, b + 5.5), rot=(-10, ang, 0), bisel=0.06)
        caja(raiz, oro, (0.75, 0.2, 0.1), (px, -1.0, b + 4.75), rot=(-10, ang, 0), bisel=0.0)
    for s in (-1, 1):
        caja(raiz, placa, (0.2, 1.4, 1.4), (s * 1.65, 0, b + 5.6), rot=(0, s * 15, 0), bisel=0.06)

    # --- Torso
    cilindro(raiz, oscuro, 1.0, 1.2, 1.2, (0, 0, b + 6.9), lados=8)  # cintura
    _esfera(raiz, arm, 1.0, (0, 0.05, b + 8.6), esc=(2.0, 1.25, 1.6))  # pecho
    for s in (-1, 1):
        _esfera(raiz, placa, 0.8, (s * 0.85, -0.55, b + 8.9), esc=(1.1, 0.7, 0.9))  # pectorales
        caja(raiz, oro, (0.12, 0.1, 1.4), (s * 0.35, -1.05, b + 8.7), rot=(0, s * -20, 0), bisel=0.0)
    for k in range(3):
        caja(raiz, placa, (1.1 - k * 0.15, 0.5, 0.35), (0, -0.75, b + 7.7 - k * 0.42), bisel=0.08)  # abdomen
    _aro(raiz, oro, 0.48, 0.09, (0, -1.15, b + 8.75), rot=(90, 0, 0))  # marco del núcleo
    _esfera(raiz, glow, 0.38, (0, -1.15, b + 8.75), sub=2, nombre="nucleo_pecho")
    caja(raiz, arm, (1.6, 1.2, 0.6), (0, 0.1, b + 10.15), bisel=0.15)  # gorguera
    _aro(raiz, oro, 0.75, 0.07, (0, 0.05, b + 10.45))

    # --- Cabeza: yelmo con visor en V y corona de cristales
    _esfera(raiz, arm, 0.62, (0, -0.05, b + 11.15), esc=(0.9, 1.05, 1.15))
    caja(raiz, placa, (0.95, 0.5, 0.55), (0, -0.5, b + 10.85), rot=(15, 0, 0), bisel=0.12)  # mentón
    for s in (-1, 1):
        caja(raiz, glow, (0.38, 0.05, 0.09), (s * 0.2, -0.66, b + 11.25), rot=(0, s * -18, 0), bisel=0.0)
        cilindro(raiz, oro, 0.12, 0.0, 0.9, (s * 0.55, 0.1, b + 11.65), lados=4, rot=(10, s * -30, 0), bisel=0.0)
    caja(raiz, oro, (0.12, 0.9, 0.12), (0, -0.15, b + 11.8), bisel=0.0)  # cresta
    _racimo(raiz, crist, (0, 0.2, b + 11.6), 5, 1.9, 0.16, abre=30.0, giro=90.0)

    # --- Hombreras enormes con cristales
    for s in (-1, 1):
        hx = s * 2.45
        _esfera(raiz, placa, 1.0, (hx, 0.05, b + 10.0), esc=(1.35, 1.3, 1.0), rot=(0, s * -18, 0))
        _esfera(raiz, arm, 0.85, (hx + s * 0.25, 0.05, b + 9.55), esc=(1.3, 1.25, 0.8), rot=(0, s * -30, 0))
        _aro(raiz, oro, 1.05, 0.07, (hx, 0.05, b + 9.75), rot=(0, s * -18, 0))
        _racimo(raiz, crist, (hx + s * 0.1, 0.15, b + 10.7), 6, 2.4, 0.24, abre=32.0, giro=s * 20.0)

    # --- Brazos (pivote en el hombro; el brazo cuelga hacia -Z del pivote)
    manos = {}
    for s, rot_hombro, rot_codo in ((-1, (0, 18, 0), (-25, 0, 0)), (1, (-35, -28, 0), (-80, 0, 0))):
        h = _pivote(raiz, (s * 2.55, 0, b + 9.4), rot_hombro)
        cilindro(h, arm, 0.55, 0.5, 2.0, (0, 0, -1.0), lados=8)
        caja(h, placa, (0.25, 0.9, 1.4), (s * 0.55, 0, -0.9), bisel=0.08)
        c = _pivote(h, (0, 0, -2.05), rot_codo)
        _esfera(c, oro, 0.45, (0, 0, 0))
        cilindro(c, placa, 0.5, 0.7, 1.9, (0, 0, -1.0), lados=8, bisel=0.08)  # guantelete
        _aro(c, oro, 0.62, 0.07, (0, 0, -1.6))
        caja(c, glow, (0.06, 0.06, 1.2), (0, -0.62, -0.9), bisel=0.0)
        cristal(c, crist, 0.12, 0.7, (s * 0.5, 0, -0.6), rot=(0, s * 70, 0))
        mano = _pivote(c, (0, 0, -2.25), (0, 0, 0))
        caja(mano, arm, (0.75, 0.75, 0.7), (0, 0, 0), bisel=0.12)
        manos[s] = mano

    # --- Espada de cristal en la mano derecha
    bpy.context.view_layer.update()
    pm = manos[1].matrix_world.translation.copy()
    espada = _pivote(raiz, tuple(pm), (-18, 24, 0))
    cilindro(espada, oscuro, 0.14, 0.14, 1.1, (0, 0, -0.1), lados=8)  # mango
    caja(espada, oro, (1.6, 0.4, 0.28), (0, 0, 0.55), bisel=0.08)  # guarda
    cristal(espada, crist, 0.18, 0.6, (0.85, 0, 0.5), rot=(0, 80, 0))
    cristal(espada, crist, 0.18, 0.6, (-0.85, 0, 0.5), rot=(0, -80, 0))
    hoja = cilindro(espada, crist, 0.42, 0.34, 5.2, (0, 0, 3.3), lados=6, bisel=0.0)
    hoja.scale = (1.0, 0.35, 1.0)
    punta = cilindro(espada, crist, 0.34, 0.0, 1.4, (0, 0, 6.6), lados=6, bisel=0.0)
    punta.scale = (1.0, 0.35, 1.0)
    caja(espada, glow, (0.08, 0.2, 5.6), (0, 0, 3.5), bisel=0.0)

    # --- Cristales en la espalda
    for s in (-1, 1):
        _racimo(raiz, crist, (s * 0.9, 0.9, b + 9.6), 4, 3.0, 0.3, abre=20.0, giro=180.0 + s * 30)
    vacio(raiz, "luz_pecho", (0, -1.6, b + 8.75))
    exportar(raiz, "coloso_azul")


# ------------------------------------------------------------------ Coloso Ígneo (versión detallada)

def _roca(padre, mat, r, pos, esc=(1, 1, 1), rot=(0, 0, 0), sub=1):
    """Placa de roca facetada (icosfera achatada)."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=pos,
                                          rotation=[math.radians(a) for a in rot])
    ob = bpy.context.active_object
    ob.scale = esc
    bpy.ops.object.transform_apply(scale=True)
    ob.name = "placa_roca"
    return _final(ob, mat, 0.0, padre)


def _cuerno(padre, mat, base, sentido, largo=2.6, segs=5, r0=0.32):
    """Cuerno curvo hecho de conos encadenados que se abren hacia afuera y suben."""
    p = _pivote(padre, base, (0, sentido * 50, 0))
    paso = largo / segs
    for i in range(segs):
        r1 = r0 * (1.0 - (i + 1) / segs)
        cilindro(p, mat, r0 * (1.0 - i / segs), r1, paso * 1.05, (0, 0, paso * 0.5), lados=6, bisel=0.0)
        p = _pivote(p, (0, 0, paso), (0, sentido * -24, 0))


def _engranaje(padre, mat, r, pos, rot=(0, 0, 0), dientes=10):
    g = _pivote(padre, pos, rot)
    cilindro(g, mat, r, r, 0.3, (0, 0, 0), lados=24, bisel=0.02)
    cilindro(g, mat, r * 0.35, r * 0.35, 0.4, (0, 0, 0), lados=12, bisel=0.0)
    for k in range(dientes):
        a = 360.0 * k / dientes
        caja(g, mat, (r * 0.28, r * 0.25, 0.3),
             (math.cos(math.radians(a)) * r * 1.08, math.sin(math.radians(a)) * r * 1.08, 0),
             rot=(0, 0, a), bisel=0.0)
    return g


def coloso_igneo():
    roca = material("ci_roca", (0.07, 0.06, 0.06), 0.2, 0.85)
    hierro = material("ci_hierro", (0.16, 0.13, 0.12), 0.9, 0.4)
    lava = material("ci_lava", (1.0, 0.3, 0.03), 0.0, 0.4, (1.0, 0.3, 0.03), 2.2)
    fuego = material("ci_fuego", (1.0, 0.6, 0.2), 0.0, 0.3, (1.0, 0.55, 0.15), 4.0)
    tela = material("ci_tela", (0.22, 0.05, 0.03), 0.0, 0.9)
    raiz = vacio(None, "coloso_rojo", (0, 0, 0))

    # --- Pedestal de forja: hierro, engranajes, tubos, chimeneas y grietas de lava
    cilindro(raiz, hierro, 4.6, 4.4, 0.7, (0, 0, 0.35), lados=12, bisel=0.06)
    cilindro(raiz, roca, 4.1, 4.0, 0.3, (0, 0, 0.85), lados=12, bisel=0.04)
    cilindro(raiz, lava, 2.6, 2.6, 0.04, (0, 0, 1.0), lados=40, bisel=0.0)
    cilindro(raiz, roca, 2.3, 2.3, 0.06, (0, 0, 1.02), lados=40, bisel=0.0)
    for k in range(6):
        a = math.radians(30 + 60 * k)
        caja(raiz, lava, (0.08, 1.3, 0.04), (math.cos(a) * 3.3, math.sin(a) * 3.3, 1.0),
             rot=(0, 0, math.degrees(a) + 90 + (k % 2) * 25), bisel=0.0)
        caja(raiz, hierro, (0.5, 0.5, 0.9), (math.cos(a) * 4.45, math.sin(a) * 4.45, 0.45), bisel=0.05)
    for k, a in enumerate((50, 160, 260)):
        ar = math.radians(a)
        _engranaje(raiz, hierro, 0.75, (math.cos(ar) * 4.55, math.sin(ar) * 4.55, 0.8), rot=(90, 0, a + 90))
    for a in (110, 300):  # chimeneas con fuego
        ar = math.radians(a)
        x, y = math.cos(ar) * 3.7, math.sin(ar) * 3.7
        cilindro(raiz, hierro, 0.45, 0.4, 1.4, (x, y, 1.7), lados=12)
        _aro(raiz, hierro, 0.45, 0.08, (x, y, 2.4))
        cilindro(raiz, fuego, 0.32, 0.32, 0.05, (x, y, 2.38), lados=12, bisel=0.0)
        vacio(raiz, "fuego_chimenea", (x, y, 2.45))
    for a in (200, 20):  # tubos alrededor
        ar = math.radians(a)
        _aro(raiz, hierro, 4.65, 0.16, (0, 0, 0.35))
        break
    b = 1.05

    # --- Piernas de roca con lava entre las placas
    for s in (-1, 1):
        x = s * 1.45
        cilindro(raiz, lava, 0.55, 0.7, 4.6, (x, 0, b + 2.5), lados=8, bisel=0.0)  # núcleo de lava
        _roca(raiz, roca, 0.8, (x, -0.35, b + 0.35), esc=(1.0, 1.4, 0.5))  # pie
        _roca(raiz, roca, 0.75, (x, -0.1, b + 1.6), esc=(1.0, 1.0, 1.1), rot=(0, 0, 20))  # tobillo/greba
        _roca(raiz, roca, 0.7, (x, -0.25, b + 2.6), esc=(1.0, 0.9, 0.9), rot=(10, 0, 40))
        _roca(raiz, hierro, 0.55, (x, -0.55, b + 3.4), esc=(1.0, 0.8, 0.9))  # rodilla
        cilindro(raiz, roca, 0.18, 0.0, 0.8, (x, -1.0, b + 3.5), lados=5, rot=(-70, 0, 0), bisel=0.0)
        _roca(raiz, roca, 0.9, (x, 0, b + 4.6), esc=(1.0, 1.0, 1.2), rot=(0, 0, 15))  # muslo
        _roca(raiz, roca, 0.6, (x * 1.3, 0.1, b + 5.0), esc=(0.7, 1.0, 1.1))

    # --- Cadera, cinturón y taparrabo
    caja(raiz, hierro, (3.2, 1.8, 0.8), (0, 0, b + 6.0), bisel=0.12)
    caja(raiz, lava, (3.3, 0.06, 0.1), (0, -0.92, b + 6.0), bisel=0.0)
    cilindro(raiz, roca, 0.6, 0.0, 0.9, (0, -1.0, b + 6.0), lados=4, rot=(90, 45, 0), bisel=0.0)
    caja(raiz, tela, (1.2, 0.08, 2.0), (0, -0.95, b + 4.9), rot=(-5, 0, 0), bisel=0.0)
    caja(raiz, tela, (1.4, 0.08, 1.8), (0, 0.95, b + 5.0), rot=(5, 0, 0), bisel=0.0)

    # --- Torso: núcleo de lava cubierto de placas de roca
    _esfera(raiz, lava, 1.0, (0, 0.05, b + 8.4), esc=(1.9, 1.2, 1.7))
    placas = [((-0.85, -0.6, 8.9), (1.1, 0.7, 0.85), 15), ((0.85, -0.6, 8.9), (1.1, 0.7, 0.85), -15),
              ((-0.6, -0.75, 7.6), (0.75, 0.5, 0.6), 5), ((0.6, -0.75, 7.6), (0.75, 0.5, 0.6), -5),
              ((0, -0.8, 7.0), (0.9, 0.5, 0.5), 0), ((-1.5, 0, 8.4), (0.8, 1.1, 1.2), 0),
              ((1.5, 0, 8.4), (0.8, 1.1, 1.2), 0), ((0, 0.9, 8.6), (1.6, 0.6, 1.4), 0)]
    for (px, py, pz), esc, rz in placas:
        _roca(raiz, roca, 0.95, (px, py, b + pz - 1.0 + 1.0), esc=esc, rot=(0, 0, rz))
    cilindro(raiz, roca, 1.0, 1.25, 1.2, (0, 0, b + 6.8), lados=7)  # cintura
    _aro(raiz, hierro, 0.55, 0.1, (0, -1.2, b + 8.7), rot=(90, 0, 0))
    _esfera(raiz, fuego, 0.42, (0, -1.2, b + 8.7), nombre="nucleo_pecho")
    caja(raiz, roca, (1.7, 1.3, 0.6), (0, 0.1, b + 10.0), bisel=0.1)  # cuello

    # --- Cabeza demoníaca con cuernos en llamas
    _roca(raiz, roca, 0.7, (0, -0.05, b + 11.0), esc=(0.95, 1.0, 1.15), sub=2)
    caja(raiz, hierro, (1.0, 0.45, 0.35), (0, -0.55, b + 10.6), bisel=0.08)  # mandíbula
    caja(raiz, lava, (0.6, 0.05, 0.08), (0, -0.79, b + 10.65), bisel=0.0)  # boca
    for s in (-1, 1):
        caja(raiz, fuego, (0.25, 0.05, 0.09), (s * 0.24, -0.72, b + 11.15), rot=(0, s * 20, 0), bisel=0.0)  # ojos
        caja(raiz, roca, (0.4, 0.3, 0.14), (s * 0.25, -0.62, b + 11.32), rot=(0, s * 25, 0), bisel=0.0)  # cejas
        _cuerno(raiz, roca, (s * 0.45, 0, b + 11.5), s)
        vacio(raiz, f"fuego_cuerno_{'d' if s > 0 else 'i'}", (s * 1.5, 0, b + 13.2))
    cilindro(raiz, roca, 0.2, 0.0, 0.8, (0, -0.35, b + 11.75), lados=5, rot=(-20, 0, 0), bisel=0.0)
    vacio(raiz, "fuego_cabeza", (0, 0.1, b + 11.9))

    # --- Hombreras de roca con púas y fuego
    for s in (-1, 1):
        hx = s * 2.5
        _roca(raiz, roca, 1.1, (hx, 0.05, b + 9.9), esc=(1.25, 1.2, 0.9), sub=2)
        _roca(raiz, roca, 0.9, (hx + s * 0.4, 0.05, b + 9.3), esc=(1.0, 1.2, 0.7))
        caja(raiz, lava, (0.06, 1.6, 0.06), (hx + s * 0.3, 0, b + 9.7), rot=(0, s * 30, 0), bisel=0.0)
        for k in range(3):
            cilindro(raiz, roca, 0.28, 0.0, 1.4 - k * 0.25, (hx + s * (0.2 + k * 0.45), 0.2 - k * 0.3, b + 10.7 - k * 0.2),
                     lados=5, rot=(-10 + k * 10, s * (25 + k * 15), 0), bisel=0.0)
        vacio(raiz, f"fuego_hombro_{'d' if s > 0 else 'i'}", (hx + s * 0.8, 0.3, b + 10.6))

    # --- Brazos
    manos = {}
    for s, rot_hombro, rot_codo in ((-1, (-5, 20, 0), (-30, 0, 0)), (1, (-15, -22, 0), (-45, 0, 0))):
        h = _pivote(raiz, (s * 2.6, 0, b + 9.3), rot_hombro)
        cilindro(h, lava, 0.45, 0.4, 2.0, (0, 0, -1.0), lados=8, bisel=0.0)
        _roca(h, roca, 0.65, (0, 0, -0.8), esc=(1.0, 1.0, 1.4))
        _roca(h, roca, 0.5, (s * 0.35, 0, -1.6), esc=(0.8, 1.0, 1.0))
        c = _pivote(h, (0, 0, -2.05), rot_codo)
        _roca(c, hierro, 0.45, (0, 0, 0))
        cilindro(c, lava, 0.45, 0.55, 1.9, (0, 0, -1.0), lados=8, bisel=0.0)
        _roca(c, roca, 0.7, (0, 0, -1.0), esc=(1.0, 1.0, 1.5))
        cilindro(c, roca, 0.2, 0.0, 0.9, (s * 0.6, 0, -0.8), lados=5, rot=(0, s * 75, 0), bisel=0.0)
        mano = _pivote(c, (0, 0, -2.25), (0, 0, 0))
        _roca(mano, roca, 0.5, (0, 0, 0), esc=(1.0, 1.0, 0.9))
        for k in range(3):  # garras
            cilindro(mano, roca, 0.1, 0.0, 0.5, ((k - 1) * 0.25, -0.35, -0.35), lados=4, rot=(150, 0, 0), bisel=0.0)
        manos[s] = mano

    # --- Espada dentada de lava (apunta hacia abajo y adelante)
    bpy.context.view_layer.update()
    pm = manos[1].matrix_world.translation.copy()
    espada = _pivote(raiz, tuple(pm), (-150, 30, 0))
    cilindro(espada, hierro, 0.14, 0.14, 1.1, (0, 0, -0.1), lados=8)
    caja(espada, hierro, (1.4, 0.4, 0.3), (0, 0, 0.55), bisel=0.06)
    for s in (-1, 1):
        cilindro(espada, roca, 0.15, 0.0, 0.7, (s * 0.8, 0, 0.75), lados=4, rot=(0, s * 50, 0), bisel=0.0)
    caja(espada, roca, (0.75, 0.16, 5.0), (0, 0, 3.2), bisel=0.02)
    caja(espada, lava, (0.25, 0.18, 4.6), (0, 0, 3.1), bisel=0.0)
    for k in range(6):  # dientes del filo
        z = 1.3 + k * 0.75
        cilindro(espada, roca, 0.16, 0.0, 0.55, (0.45, 0, z), lados=4, rot=(0, 60, 0), bisel=0.0)
        if k % 2 == 0:
            cilindro(espada, roca, 0.12, 0.0, 0.4, (-0.42, 0, z + 0.3), lados=4, rot=(0, -60, 0), bisel=0.0)
    punta = cilindro(espada, lava, 0.38, 0.0, 1.3, (0, 0, 6.3), lados=4, bisel=0.0)
    punta.scale = (1.0, 0.25, 1.0)
    vacio(espada, "fuego_espada", (0, 0, 5.0))
    exportar(raiz, "coloso_rojo")
    return raiz


def main():
    for faccion in ("azul", "rojo"):
        limpiar()
        torre(faccion)
        limpiar()
        if faccion == "azul":
            coloso_cuantico()
        else:
            coloso_igneo()
        limpiar()
        pilon(faccion)
    limpiar()
    brasero()
    for variante in ("azul", "rojo", "nucleo"):
        limpiar()
        roca(variante)
    print("listo:", SALIDA)


if __name__ == "__main__":
    main()
