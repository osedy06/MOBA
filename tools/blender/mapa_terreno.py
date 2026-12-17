"""Mapa de terreno completo (solo escenario, sin personajes ni estructuras de juego).

Distribución inspirada en la referencia de Edu, espejada en X y en Y para que
sea justa: bases a izquierda (azul, Aethel-Prime) y derecha (naranja, Ignis-V),
arena tipo coliseo en el centro, fosos de lava arriba y abajo, 3 carriles
(arriba, medio por la arena, abajo) más caminos de jungla, pasto, árboles,
estanques, ruinas, murallas con antorchas y acantilados con niebla.

Uso:
  blender -b -P tools/blender/mapa_terreno.py -- --out DIR [--render] [--samples N]
  python tools/blender/mapa_terreno.py --out DIR --render   (con `pip install bpy`)
Salida: DIR/mapa_terreno.blend, DIR/mapa_terreno.glb y (con --render) PNGs.
"""
import math
import random
import sys

import bpy
from mathutils import Vector, noise

# --------------------------------------------------------------------------
# Distribución (unidades = metros). X: izquierda/derecha, Y: abajo/arriba.
# --------------------------------------------------------------------------
PLAY_A, PLAY_B = 100.0, 68.0      # elipse de la zona jugable
BASE_X = 80.0                    # centro de cada base
BASE_R = 17.0
ARENA_R = 19.0                   # coliseo: cabe la pelea 5v5 contra el jefe final
PIT_Y = 40.0                     # guaridas de jefe (pentágonos) entre las zonas de pelea
PIT_R = 5.5
PONDS = [(28.0, 13.0, 5.0, 3.0), (50.0, 33.0, 5.0, 3.0)]   # (x, y, rx, ry) por cuadrante
RUINS = [(22.0, 40.0), (47.0, 13.0)]
# 5 carriles (5v5, un duelo por carril): exterior arriba, interior arriba, central
# (cruza la arena), interior abajo y exterior abajo. Se definen en el cuadrante
# x>=0, y>=0 y se espejan solos en X y en Y.
LANE_HW = 4.0
LANES = [
    [(BASE_X, 0.0), (66.0, 38.0), (36.0, 53.0), (0.0, 53.0)],   # exterior
    [(BASE_X, 0.0), (58.0, 16.0), (42.0, 27.0), (0.0, 27.0)],   # interior
    [(BASE_X, 0.0), (0.0, 0.0)],                                # central
]
SEGMENTS = [(l[i], l[i + 1], LANE_HW) for l in LANES for i in range(len(l) - 1)]
# Zonas de pelea (rectángulos del boceto): donde cada carril llega a la columna central
# chocan los dos equipos. El carril central pelea dentro de la arena (ahí sale el jefe final).
PLAZAS = [(0.0, 53.0), (0.0, 27.0)]   # (x, y) del centro; se espejan en Y
PLAZA_HX, PLAZA_HY = 9.0, 4.5
# Salidas de los carriles en el muro de la base (grados desde la dirección al centro).
LANE_EXITS = [0.0]
for _l in LANES[:2]:
    _dx, _dy = _l[1][0] - _l[0][0], _l[1][1] - _l[0][1]
    _a = math.degrees(math.atan2(_dy, -_dx))
    LANE_EXITS += [_a, -_a]


def smooth(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def seg_dist(p, a, b):
    ax, ay = a
    bx, by = b
    px, py = p
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def ellipse_dist(x, y, a, b):
    r = math.sqrt((x / a) ** 2 + (y / b) ** 2)
    return abs(r - 1.0) * (a * b) / math.sqrt((a * a + b * b) / 2)


def path_mask(x, y):
    """1 = camino de tierra, 0 = pasto. Simétrico en X y Y."""
    x, y = abs(x), abs(y)
    wob = 1.4 * noise.noise(Vector((x * 0.22, y * 0.22, 3.0)))
    m = 0.0
    for a, b, w in SEGMENTS:
        m = max(m, 1 - smooth(w - 0.6, w + 1.2, seg_dist((x, y), a, b) + wob))
    return m


def zone(x, y):
    ax, ay = abs(x), abs(y)
    if math.hypot(ax - BASE_X, ay) < BASE_R + 1.5:
        return "base"
    if math.hypot(ax, ay) < ARENA_R + 1:
        return "arena"
    if any(abs(ax - px) < PLAZA_HX and abs(ay - py) < PLAZA_HY for px, py in PLAZAS):
        return "plaza"
    if math.hypot(ax, ay - PIT_Y) < PIT_R + 2:
        return "foso"
    return "campo"


def play_r(x, y):
    return math.sqrt((x / PLAY_A) ** 2 + (y / PLAY_B) ** 2)


def pond_depth(x, y):
    ax, ay = abs(x), abs(y)
    best = 0.0
    for px, py, rx, ry in PONDS:
        r = math.sqrt(((ax - px) / rx) ** 2 + ((ay - py) / ry) ** 2)
        best = max(best, 1 - smooth(0.6, 1.0, r))
    return best


def height(x, y):
    r = play_r(x, y)
    h = 0.0
    z = zone(x, y)
    if z == "campo" and r < 0.98:
        h += 0.15 * noise.noise(Vector((x * 0.08, y * 0.08, 1.0))) * (1 - path_mask(x, y))
        h -= 1.6 * pond_depth(x, y)
    if z == "foso":
        d = math.hypot(abs(x), abs(y) - PIT_Y)
        h -= 2.2 * (1 - smooth(PIT_R - 1.2, PIT_R + 0.5, d))
    # acantilado fuera de la zona jugable
    drop = smooth(1.0, 1.07, r)
    h -= 28.0 * drop
    rough = noise.noise(Vector((x * 0.06, y * 0.06, 7.0)))
    h += drop * 6.0 * rough
    h += drop * (1 - smooth(1.07, 1.12, r)) * 2.5 * noise.noise(Vector((x * 0.4, y * 0.4, 5.0)))
    # montañas al fondo (arriba) y laderas a los lados: solo decoración
    if r > 1.18:
        side = smooth(0.0, 1.0, (y + 20) / 80.0) * 0.8 + 0.2
        h += (r - 1.18) * 70.0 * side * (0.6 + 0.4 * noise.noise(Vector((x * 0.03, y * 0.03, 2.0))) + 0.4)
    return h


# --------------------------------------------------------------------------
# Utilidades de Blender
# --------------------------------------------------------------------------
def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, color, rough=0.8, metal=0.0, emit=None, strength=0.0, alpha=1.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
        m.blend_method = "BLEND"
    return m


def link(obj, coll):
    coll.objects.link(obj)
    return obj


def coll(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def prim(kind, coll_, name, loc, scale=(1, 1, 1), rot=(0, 0, 0), material=None, **kw):
    fn = {
        "cube": bpy.ops.mesh.primitive_cube_add,
        "cyl": bpy.ops.mesh.primitive_cylinder_add,
        "cone": bpy.ops.mesh.primitive_cone_add,
        "ico": bpy.ops.mesh.primitive_ico_sphere_add,
        "uv": bpy.ops.mesh.primitive_uv_sphere_add,
        "torus": bpy.ops.mesh.primitive_torus_add,
    }[kind]
    fn(location=loc, rotation=rot, **kw)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    if material:
        o.data.materials.append(material)
    for c in o.users_collection:
        c.objects.unlink(o)
    coll_.objects.link(o)
    return o


def instance(src, coll_, name, loc, rot_z=0.0, s=1.0):
    o = src.copy()  # comparte la malla: archivo liviano
    o.name = name
    o.location = loc
    o.rotation_euler = (0, 0, rot_z)
    o.scale = (s, s, s)
    coll_.objects.link(o)
    return o


def mirror4(x, y):
    return [(x, y), (-x, y), (x, -y), (-x, -y)]


# --------------------------------------------------------------------------
# Terreno
# --------------------------------------------------------------------------
GRASS = Vector((0.13, 0.30, 0.08))
GRASS2 = Vector((0.22, 0.36, 0.10))
DIRT = Vector((0.40, 0.27, 0.15))
STONE = Vector((0.36, 0.37, 0.40))
CLIFF = Vector((0.20, 0.17, 0.14))
LAVA_ROCK = Vector((0.10, 0.07, 0.06))


def terrain(c):
    span_x, span_y = 150.0, 105.0
    nx, ny = 420, 300
    verts, cols = [], []
    for j in range(ny + 1):
        y = -span_y + 2 * span_y * j / ny
        for i in range(nx + 1):
            x = -span_x + 2 * span_x * i / nx
            h = height(x, y)
            verts.append((x, y, h))
            r = play_r(x, y)
            z = zone(x, y)
            n = noise.noise(Vector((x * 0.15, y * 0.15, 0.0))) * 0.5 + 0.5
            col = GRASS.lerp(GRASS2, n)
            pm = path_mask(x, y)
            col = col.lerp(DIRT * (0.85 + 0.3 * n), pm)
            if z == "base":
                # losas de piedra con juntas
                gx = abs(math.fmod(x + 300, 3.0) - 1.5) > 1.38
                gy = abs(math.fmod(y + 300, 3.0) - 1.5) > 1.38
                col = STONE * (0.9 + 0.2 * n) * (0.6 if (gx or gy) else 1.0)
            elif z == "plaza":
                gx = abs(math.fmod(x + 300, 2.25) - 1.125) > 1.02
                gy = abs(math.fmod(y + 300, 2.25) - 1.125) > 1.02
                col = Vector((0.40, 0.38, 0.36)) * (0.9 + 0.2 * n) * (0.6 if (gx or gy) else 1.0)
            elif z == "arena":
                col = Vector((0.45, 0.40, 0.32)) * (0.85 + 0.25 * n)
            elif z == "foso":
                d = math.hypot(abs(x), abs(y) - PIT_Y)
                col = col.lerp(LAVA_ROCK, 1 - smooth(PIT_R - 1, PIT_R + 2, d))
            if pond_depth(x, y) > 0.05:
                col = col.lerp(Vector((0.12, 0.14, 0.10)), pond_depth(x, y))
            if r > 0.995:
                strata = 0.75 + 0.35 * (0.5 + 0.5 * math.sin(height(x, y) * 1.3 + n * 2))
                col = col.lerp(CLIFF * strata * (0.8 + 0.4 * n), smooth(0.99, 1.012, r))
            if r > 1.15:
                col = col.lerp(Vector((0.12, 0.22, 0.09)) * (0.8 + 0.4 * n), smooth(1.15, 1.3, r))
            cols.append((*col, 1.0))
    faces = []
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    me = bpy.data.meshes.new("terreno")
    me.from_pydata(verts, [], faces)
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for k, cval in enumerate(cols):
        attr.data[k].color = cval
    for p in me.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new("Terreno", me)
    c.objects.link(o)

    m = bpy.data.materials.new("Terreno")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    a = nt.nodes.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = 1.6
    tex.inputs["Detail"].default_value = 8
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    nt.links.new(tex.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    # El color va directo del atributo para que el .glb lo exporte (COLOR_0) y Godot lo use.
    nt.links.new(a.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.92
    me.materials.append(m)
    return o


def water(c):
    m = mat("Agua", (0.03, 0.12, 0.16), rough=0.04)
    m.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0.8
    for px, py, rx, ry in PONDS:
        for x, y in mirror4(px, py):
            prim("cyl", c, "Estanque", (x, y, -0.55), (rx * 0.92, ry * 0.92, 0.05), material=m, vertices=40)


def lava_mat():
    m = bpy.data.materials.new("Lava")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.feature = "DISTANCE_TO_EDGE"
    vor.inputs["Scale"].default_value = 7.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (1.0, 0.35, 0.05, 1)
    ramp.color_ramp.elements[1].position = 0.05
    ramp.color_ramp.elements[1].color = (0.0, 0.0, 0.0, 1)
    nt.links.new(vor.outputs["Distance"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 6.0
    bsdf.inputs["Base Color"].default_value = (0.05, 0.03, 0.02, 1)
    bsdf.inputs["Roughness"].default_value = 0.7
    return m


def pits(c):
    lava = lava_mat()
    rock = mat("RocaOscura", (0.09, 0.07, 0.06), rough=0.9)
    rnd = random.Random(7)
    for sy in (1, -1):
        prim("cyl", c, "GuaridaJefe", (0, sy * PIT_Y, -1.95), (PIT_R - 0.4, PIT_R - 0.4, 0.05),
             rot=(0, 0, math.radians(90 if sy > 0 else -90)),
             material=lava, vertices=5)
    # púas de roca a los lados del foso (no tapan los carriles de arriba y abajo);
    # mismas medidas en los 4 lados para que quede espejado.
    spikes = [(math.radians(a), PIT_R + 1.0 + rnd.uniform(0, 0.6), rnd.uniform(2.5, 4.5)) for a in (-45, -22, 0, 22, 45)]
    for ang, r, h in spikes:
        for sx in (1, -1):
            for sy in (1, -1):
                x = sx * math.cos(ang) * r
                y = sy * (PIT_Y + math.sin(ang) * r)
                prim("cone", c, "Pua", (x, y, h / 2 - 0.5), (0.9, 0.9, h / 2), material=rock, vertices=6)


# --------------------------------------------------------------------------
# Arquitectura
# --------------------------------------------------------------------------
def wall_arc(c, center, radius, a0, a1, height, m, gaps=(), seg=6.0, torch=None, pillars=True):
    """Muro en arco de a0 a a1 (grados) con huecos (centro, medio ancho en grados).
    Cada tramo entre huecos se reparte en piezas iguales, así el muro queda espejado
    si los huecos lo están."""
    cx, cy = center
    cuts = []
    for g, w in gaps:
        for k in (-1, 0, 1):
            cuts.append((g + 360 * k - w, g + 360 * k + w))
    cuts.sort()
    spans, start = [], a0
    for lo, hi in cuts:
        if hi <= start or lo >= a1:
            continue
        if lo > start:
            spans.append((start, lo))
        start = max(start, hi)
    if start < a1:
        spans.append((start, a1))
    for s0, s1 in spans:
        n = max(1, round(math.radians(s1 - s0) * radius / seg))
        step = (s1 - s0) / n
        for k in range(n + 1):
            ang = s0 + k * step
            rad = math.radians(ang)
            px, py = cx + math.cos(rad) * radius, cy + math.sin(rad) * radius
            if pillars:
                prim("cube", c, "Pilar", (px, py, height / 2 + 0.3), (0.9, 0.9, height / 2 + 0.3), rot=(0, 0, rad), material=m)
            if torch is not None and k % 2 == 0:
                torch(px, py, height + 0.6)
            if k < n:
                mid = math.radians(ang + step / 2)
                mx, my = cx + math.cos(mid) * radius, cy + math.sin(mid) * radius
                l = math.radians(step) * radius
                prim("cube", c, "Muro", (mx, my, height / 2), (0.45, l / 2 + 0.05, height / 2), rot=(0, 0, mid), material=m)


def make_torch(c, color, light_color, energy=120):
    flame = mat("Llama_%s" % (color,), color, emit=color, strength=4)
    stone = mat("PiedraMuro", (0.30, 0.30, 0.32), rough=0.85)

    def torch(x, y, z):
        prim("cyl", c, "Brasero", (x, y, z), (0.5, 0.5, 0.25), material=stone, vertices=8)
        prim("ico", c, "Llama", (x, y, z + 0.55), (0.35, 0.35, 0.6), material=flame, subdivisions=1)
        bpy.ops.object.light_add(type="POINT", location=(x, y, z + 1.4))
        L = bpy.context.active_object
        L.data.color = light_color
        L.data.energy = energy
        L.data.shadow_soft_size = 0.4
        for cc in L.users_collection:
            cc.objects.unlink(L)
        c.objects.link(L)

    return torch


def bases(c):
    stone = mat("PiedraMuro", (0.30, 0.30, 0.32), rough=0.85)
    trim = mat("Oro", (0.6, 0.45, 0.2), rough=0.35, metal=1.0)
    # Como en el boceto de Edu: base roja a la izquierda, azul a la derecha.
    for side, col, lcol, name in ((1, (0.25, 0.7, 1.0), (0.4, 0.75, 1.0), "Azul"),
                                  (-1, (1.0, 0.45, 0.12), (1.0, 0.55, 0.25), "Roja")):
        cx = side * BASE_X
        torch = make_torch(c, col, lcol, 90)
        face = 180 if side > 0 else 0  # hacia el centro
        gaps = [(face + side * e, 10) for e in LANE_EXITS]
        a0, a1 = (face - 100, face + 100)
        wall_arc(c, (cx, 0), BASE_R + 1.5, a0, a1, 2.6, stone, gaps=gaps, seg=5.0, torch=torch)
        # pedestal + cristal
        prim("cyl", c, "Pedestal" + name, (cx, 0, 0.5), (4.0, 4.0, 0.5), material=stone, vertices=8)
        prim("cyl", c, "PedestalOro" + name, (cx, 0, 1.05), (3.2, 3.2, 0.1), material=trim, vertices=8)
        cr = mat("Cristal" + name, col, rough=0.1, emit=col, strength=2.5)
        prim("ico", c, "Cristal" + name, (cx, 0, 4.2), (1.5, 1.5, 3.0), material=cr, subdivisions=1)
        for k in range(4):
            a = math.radians(45 + 90 * k)
            prim("ico", c, "Esquirla" + name, (cx + math.cos(a) * 2.2, math.sin(a) * 2.2, 2.0),
                 (0.5, 0.5, 1.1), rot=(math.cos(a) * 0.4, -math.sin(a) * 0.4, 0), material=cr, subdivisions=1)
        bpy.ops.object.light_add(type="POINT", location=(cx, 0, 6))
        L = bpy.context.active_object
        L.data.color = lcol
        L.data.energy = 3000
        for cc in L.users_collection:
            cc.objects.unlink(L)
        c.objects.link(L)
        # portal trasero
        bx = cx + side * (BASE_R + 1.5)
        prim("cube", c, "Portal" + name, (bx, 0, 4), (0.8, 4.5, 4), material=stone)
        prim("cube", c, "PortalLuz" + name, (bx - side * 0.85, 0, 3.6), (0.05, 3.0, 3.0), material=cr)


def arena(c):
    stone = mat("PiedraArena", (0.42, 0.39, 0.34), rough=0.85)
    gold = mat("Runa", (1, 0.8, 0.4), emit=(1.0, 0.7, 0.3), strength=5)
    gaps = [(0, 10), (90, 10), (180, 10), (270, 10)]
    # graderías escalonadas
    for i in range(3):
        wall_arc(c, (0, 0), ARENA_R - 2.5 + i * 1.6, 0, 360, 0.8 + i * 0.9, stone, gaps=gaps, seg=3.5,
                 pillars=False)
    # columnata exterior con dintel
    for k in range(36):
        ang = k * 10
        if any(abs((ang - g + 180) % 360 - 180) < w for g, w in gaps):
            continue
        a = math.radians(ang)
        prim("cyl", c, "Columna", (math.cos(a) * ARENA_R, math.sin(a) * ARENA_R, 2.6),
             (0.6, 0.6, 2.6), material=stone, vertices=10)
        a2 = math.radians(ang + 5)
        if not any(abs((ang + 5 - g + 180) % 360 - 180) < w for g, w in gaps):
            half = ARENA_R * math.radians(10) / 2 + 0.3
            prim("cube", c, "Dintel", (math.cos(a2) * ARENA_R, math.sin(a2) * ARENA_R, 5.4),
                 (0.7, half, 0.35), rot=(0, 0, a2), material=stone)
            # segundo piso de arcos, como un coliseo romano
            prim("cube", c, "Cornisa", (math.cos(a2) * ARENA_R, math.sin(a2) * ARENA_R, 8.9),
                 (0.7, half, 0.3), rot=(0, 0, a2), material=stone)
        prim("cyl", c, "Columna2", (math.cos(a) * ARENA_R, math.sin(a) * ARENA_R, 7.2),
             (0.45, 0.45, 1.5), material=stone, vertices=10)
    # círculo de runas en el piso
    prim("torus", c, "AnilloRunas", (0, 0, 0.05), (1, 1, 0.08), material=gold,
         major_radius=9.0, minor_radius=0.15, major_segments=64)
    prim("torus", c, "AnilloRunas2", (0, 0, 0.05), (1, 1, 0.08), material=gold,
         major_radius=5.5, minor_radius=0.1, major_segments=48)
    for k in range(8):
        a = math.radians(22.5 + 45 * k)
        prim("cyl", c, "Runa", (math.cos(a) * 9, math.sin(a) * 9, 0.08), (0.7, 0.7, 0.05),
             material=gold, vertices=12)


def plazas(c):
    """Zonas de pelea: losas, obeliscos con fuego en las esquinas y el estrado del jefe final."""
    stone = mat("PiedraMuro", (0.30, 0.30, 0.32), rough=0.85)
    torch = make_torch(c, (1.0, 0.75, 0.3), (1.0, 0.75, 0.4), 60)
    for px, py in PLAZAS:
        for sy in (1, -1):
            for sx in (1, -1):
                for dy in (PLAZA_HY + 0.8, -PLAZA_HY - 0.8):
                    x, y = sx * (PLAZA_HX + 0.8), sy * py + dy
                    prim("cube", c, "Obelisco", (x, y, 1.6), (0.6, 0.6, 1.6), material=stone)
                    torch(x, y, 3.4)
    # Estrado del jefe final en el centro de la arena (rectángulo azul del boceto).
    glow = mat("JefeFinal", (0.2, 0.6, 1.0), emit=(0.25, 0.65, 1.0), strength=3)
    prim("cube", c, "EstradoJefeFinal", (0, 0, 0.25), (4.5, 2.8, 0.25), material=stone)
    prim("cube", c, "EstradoBorde", (0, 0, 0.52), (4.3, 2.6, 0.03), material=glow)


def ruins(c):
    stone = mat("PiedraRuina", (0.38, 0.40, 0.36), rough=0.9)
    moss = mat("Musgo", (0.12, 0.26, 0.07), rough=1.0)
    rnd = random.Random(3)
    base = RUINS
    hs = [rnd.uniform(2.0, 4.5) for _ in range(6)]
    for bx, by in base:
        for x, y in mirror4(bx, by):
            for k, (dx, dy) in enumerate([(-2, -1.5), (2, -1.5), (-2, 1.5), (2, 1.5)]):
                h = hs[k]
                prim("cyl", c, "ColumnaRota", (x + dx, y + dy, h / 2), (0.55, 0.55, h / 2),
                     material=stone, vertices=8)
                prim("cyl", c, "MusgoCol", (x + dx, y + dy, h), (0.6, 0.6, 0.12), material=moss, vertices=8)
            prim("cube", c, "Arco", (x, y - 1.5 * (1 if y > 0 else -1), hs[0] + 0.3),
                 (2.6, 0.5, 0.35), material=stone)
            prim("cube", c, "Losa", (x, y, 0.1), (3.0, 2.4, 0.12), material=stone)


def boundary(c):
    stone = mat("PiedraMuro", (0.30, 0.30, 0.32), rough=0.85)
    torch = make_torch(c, (1.0, 0.55, 0.15), (1.0, 0.6, 0.3), 70)
    a, b = PLAY_A * 0.94, PLAY_B * 0.94
    n = 64
    for k in range(n):
        t0 = 2 * math.pi * k / n
        t1 = 2 * math.pi * (k + 1) / n
        # sin muro frente a las bases (detrás van los portales)
        if abs(math.cos((t0 + t1) / 2)) > 0.93:
            continue
        p0 = Vector((a * math.cos(t0), b * math.sin(t0), 0))
        p1 = Vector((a * math.cos(t1), b * math.sin(t1), 0))
        mid = (p0 + p1) / 2
        d = p1 - p0
        kk = min(k % 32, 31 - k % 32)  # índice plegado: mismo patrón en los 4 cuadrantes
        if kk % 3 == 2:
            continue  # tramos derrumbados
        prim("cube", c, "MuroBorde", (mid.x, mid.y, 0.9), (d.length / 2, 0.5, 0.9),
             rot=(0, 0, math.atan2(d.y, d.x)), material=stone)
        if kk % 4 == 0:
            torch(mid.x, mid.y, 2.0)


# --------------------------------------------------------------------------
# Vegetación y rocas
# --------------------------------------------------------------------------
def prototypes(c):
    trunk = mat("Tronco", (0.18, 0.11, 0.06))
    pine = mat("Pino", (0.05, 0.17, 0.08), rough=0.9)
    autumn = mat("Otono", (0.55, 0.25, 0.06), rough=0.9)
    leaf = mat("Hoja", (0.12, 0.30, 0.08), rough=0.9)
    rock = mat("Roca", (0.22, 0.20, 0.18), rough=0.9)
    hidden = bpy.data.collections.new("Prototipos")
    bpy.context.scene.collection.children.link(hidden)
    protos = {}
    # pino
    parts = [prim("cyl", hidden, "t", (0, 0, 0.8), (0.25, 0.25, 0.8), material=trunk, vertices=6)]
    for i, (z, r) in enumerate([(1.8, 1.6), (3.0, 1.25), (4.1, 0.9)]):
        parts.append(prim("cone", hidden, "c", (0, 0, z), (r, r, 0.9 + i * 0.05), material=pine, vertices=8))
    protos["pino"] = join(parts, "ProtoPino")
    for key, m in (("arbol", leaf), ("otono", autumn)):
        parts = [prim("cyl", hidden, "t", (0, 0, 1.0), (0.3, 0.3, 1.0), material=trunk, vertices=6)]
        for dx, dy, dz, r in [(0, 0, 2.8, 1.5), (0.8, 0.3, 2.3, 1.0), (-0.7, -0.4, 2.4, 1.1), (0.1, 0.6, 3.4, 0.9)]:
            parts.append(prim("ico", hidden, "h", (dx, dy, dz), (r, r, r * 0.85), material=m, subdivisions=1))
        protos[key] = join(parts, "Proto" + key)
    o = join([prim("ico", hidden, "ProtoRoca", (0, 0, 0.3), (1, 1, 0.7), material=rock, subdivisions=1)],
             "ProtoRoca")
    rnd = random.Random(11)
    for v in o.data.vertices:
        v.co *= rnd.uniform(0.75, 1.2)
    protos["roca"] = o
    bpy.context.scene.collection.children.unlink(hidden)
    return protos


def join(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    for cc in list(o.users_collection):
        cc.objects.unlink(o)
    return o


def scatter(c, protos):
    rnd = random.Random(2026)
    pts = []
    step = 3.2
    y = 0.5
    while y < 110:
        x = 0.5
        while x < 155:
            px, py = x + rnd.uniform(-1.3, 1.3), y + rnd.uniform(-1.3, 1.3)
            pts.append((px, py, rnd.random(), rnd.random(), rnd.random()))
            x += step
        y += step
    count = 0
    t = 0.02
    while t < math.pi / 2:
        for rr in (1.03,):
            px = PLAY_A * rr * math.cos(t)
            py = PLAY_B * rr * math.sin(t)
            s = rnd.uniform(2.2, 4.5)
            rz = rnd.uniform(0, 6.28)
            for x, y in mirror4(px, py):
                instance(protos["roca"], c, "RocaBorde", (x, y, height(x, y) - 1.2), rz, s)
                count += 1
        t += rnd.uniform(0.06, 0.12)
    for px, py, r1, r2, r3 in pts:
        r = play_r(px, py)
        if zone(px, py) != "campo" or pond_depth(px, py) > 0.01:
            continue
        if math.hypot(px, py) < ARENA_R + 5 or math.hypot(px - BASE_X, py) < BASE_R + 5:
            continue
        if any(math.hypot(px - rx, py - ry) < 5.5 for rx, ry in RUINS):
            continue
        if any(math.hypot((px - qx) / rx, (py - qy) / ry) < 1.7 for qx, qy, rx, ry in PONDS) or math.hypot(px, py - PIT_Y) < PIT_R + 5:
            continue
        if 0.985 < r < 1.09:
            continue  # cara del acantilado
        if r < 0.985:
            pm = path_mask(px, py)
            if pm > 0.02:
                continue
            # claros: cerca de los caminos hay pasto abierto
            if r1 > 0.8 or noise.noise(Vector((px * 0.12, py * 0.12, 9.0))) < -0.3:
                continue
        else:
            if r1 > 0.5:
                continue
        kind = "pino" if r2 < 0.6 else ("otono" if r2 < 0.75 else "arbol")
        if r < 0.985 and r3 < 0.12:
            kind = "roca"
        s = 1.4 + r3 * 0.8 if kind != "roca" else 1.0 + r3 * 2.0
        for x, y in mirror4(px, py):
            h = height(x, y)
            instance(protos[kind], c, kind, (x, y, h - 0.1), rnd.uniform(0, 6.28), s)
            count += 1
    return count


# --------------------------------------------------------------------------
# Luz, niebla, cámara, render
# --------------------------------------------------------------------------
def environment(c):
    scn = bpy.context.scene
    world = bpy.data.worlds.new("Cielo")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.16, 0.21, 0.27, 1)
    bg.inputs["Strength"].default_value = 0.7
    scn.world = world
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(48), math.radians(12), math.radians(-35)))
    sun = bpy.context.active_object
    sun.name = "Sol"
    sun.data.energy = 4.2
    sun.data.color = (1.0, 0.93, 0.82)
    sun.data.angle = math.radians(3)
    # niebla baja en el valle bajo los acantilados
    fog = mat("Niebla", (0.45, 0.52, 0.58), rough=1.0, alpha=0.18)
    fog.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (0.6, 0.66, 0.72, 1)
    fog.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.08
    for z in (-26,):
        prim("cube", c, "Niebla", (0, 0, z), (170, 120, 0.02), material=fog)


def camera(name, loc, target, ortho=None, lens=35):
    cam = bpy.data.cameras.new(name)
    if ortho:
        cam.type = "ORTHO"
        cam.ortho_scale = ortho
    else:
        cam.lens = lens
    cam.clip_end = 1000
    o = bpy.data.objects.new(name, cam)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    d = Vector(target) - Vector(loc)
    o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return o


def render(out, samples):
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = samples
    scn.cycles.use_denoising = True
    scn.cycles.max_bounces = 4
    scn.render.resolution_x = 1920
    scn.render.resolution_y = 1080
    scn.view_settings.view_transform = "AgX"
    scn.view_settings.look = "AgX - Medium High Contrast"
    shots = {
        "mapa_vista": camera("CamVista", (0, -150, 150), (0, -4, 0), ortho=225),
        "mapa_cenital": camera("CamCenital", (0, 0, 220), (0, 0.01, 0), ortho=240),
        "mapa_arena": camera("CamArena", (32, -58, 36), (0, 4, 0), lens=30),
        "mapa_base": camera("CamBase", (-40, -32, 30), (-80, 4, 0), lens=30),
    }
    for fname, cam in shots.items():
        scn.camera = cam
        scn.render.filepath = "%s/%s.png" % (out, fname)
        bpy.ops.render.render(write_still=True)
        print("render", scn.render.filepath)
    scn.camera = shots["mapa_vista"]


BLOCK_R = {"pino": 0.9, "arbol": 1.0, "otono": 1.0, "roca": 0.9}


def colisiones(path):
    """Huellas que bloquean el paso, para que Godot arme colisiones y la malla de navegación.
    Coordenadas de Godot: x = x de Blender, z = -y de Blender."""
    import json
    circles, boxes = [], []
    for o in bpy.context.scene.objects:
        if o.type != "MESH":
            continue
        x, y = o.location.x, o.location.y
        if play_r(x, y) > 0.99:
            continue
        kind = o.name.split(".")[0]
        if kind in BLOCK_R:
            circles.append([round(x, 2), round(-y, 2), round(BLOCK_R[kind] * o.scale.x, 2)])
            continue
        if not o.users_collection or o.users_collection[0].name != "Arquitectura":
            continue
        zs = [(o.matrix_world @ Vector(c)).z for c in o.bound_box]
        if min(zs) > 1.0 or max(zs) < 0.6:
            continue  # elevado (dinteles) o a ras del piso (losas, runas)
        prim_name = o.data.name.split(".")[0]
        if prim_name.startswith("Cube"):
            boxes.append([round(x, 2), round(-y, 2), round(abs(o.scale.x), 2), round(abs(o.scale.y), 2),
                          round(o.rotation_euler.z, 4)])
        else:
            circles.append([round(x, 2), round(-y, 2), round(max(abs(o.scale.x), abs(o.scale.y)), 2)])
    data = {"play_a": PLAY_A, "play_b": PLAY_B, "circles": circles, "boxes": boxes}
    with open(path, "w") as f:
        json.dump(data, f)
    print("colisiones:", len(circles), "circulos,", len(boxes), "cajas")


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out = argv[argv.index("--out") + 1] if "--out" in argv else "."
    samples = int(argv[argv.index("--samples") + 1]) if "--samples" in argv else 48
    clear()
    c_ter = coll("Terreno")
    c_arq = coll("Arquitectura")
    c_veg = coll("Vegetacion")
    c_amb = coll("Ambiente")
    terrain(c_ter)
    water(c_ter)
    pits(c_ter)
    bases(c_arq)
    arena(c_arq)
    plazas(c_arq)
    ruins(c_arq)
    boundary(c_arq)
    n = scatter(c_veg, prototypes(c_veg))
    print("vegetacion:", n)
    environment(c_amb)
    if "--render" in argv:
        render(out, samples)
    else:
        camera("CamVista", (0, -150, 150), (0, -4, 0), ortho=225)
    bpy.ops.wm.save_as_mainfile(filepath="%s/mapa_terreno.blend" % out)
    colisiones("%s/mapa_colisiones.json" % out)
    bpy.ops.export_scene.gltf(filepath="%s/mapa_terreno.glb" % out, export_yup=True,
                              export_apply=True, export_lights=False, export_cameras=False,
                              export_vertex_color="ACTIVE")


main()
