"""Rochers et tas de galets de PROPAGULE, entièrement par calcul (aucun modèle téléchargé).

    "T:/blander/blender.exe" --background --python tools/blender/rocks.py

Écrit godot/landscape/models/{rock_0..4,pebbles_0}.glb : deux niveaux de détail par fichier
(<nom>_LOD0 sous 3 000 triangles, <nom>_LOD1), UV, couleur par sommet (R = creux, lu par
solid.gdshader). Rayon à peu près 1, origine au niveau du sol, base plate enterrée.
"""

import math
import pathlib
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

OUT = pathlib.Path(__file__).resolve().parents[2] / "godot" / "landscape" / "models"


def smin(a, b, k):
    h = max(k - abs(a - b), 0.0) / k
    return min(a, b) - h * h * k * 0.25


def shaped(seed, level, cuts, rough, squash):
    """Sphère déplacée : bosses larges, pans de cassure émoussés, grain, fissures."""
    rng = random.Random(seed)
    shift = Vector((rng.uniform(-50, 50), rng.uniform(-50, 50), rng.uniform(-50, 50)))
    planes = []
    for _ in range(cuts):
        n = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.7))).normalized()
        planes.append((n, rng.uniform(0.66, 0.98)))
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=level, radius=1.0)
    for v in bm.verts:
        d = v.co.normalized()
        far = 1.0 + rough * noise.fractal(d * 1.1 + shift, 1.0, 2.0, 3)
        for n, off in planes:
            toward = d.dot(n)
            if toward > 0.2:
                far = smin(far, off / toward, 0.10)
        v.co = d * far
        warp = noise.noise_vector(v.co * 1.7 + shift) * 0.07
        v.co += warp
        v.co += d * 0.028 * noise.fractal(v.co * 4.0 + shift, 1.0, 2.0, 4)
        crack = abs(noise.noise(v.co * 1.6 + shift * 0.5))
        v.co -= d * 0.018 * max(0.0, 1.0 - crack / 0.06)
        v.co.z *= squash
    return bm


def erode(bm, turns):
    """Érosion douce : les arêtes saillantes s'usent, les creux restent."""
    bm.normal_update()
    for _ in range(turns):
        moves = []
        for v in bm.verts:
            mean = sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges)
            if (v.co - mean).dot(v.normal) > 0.0:
                moves.append((v, mean))
        for v, mean in moves:
            v.co = v.co.lerp(mean, 0.6)
        bm.normal_update()


def seat(bm, floor, buried):
    """Base plate un peu élargie ; l'origine passe au niveau du sol."""
    low = min(v.co.z for v in bm.verts)
    high = max(v.co.z for v in bm.verts)
    cut = low + (high - low) * floor
    for v in bm.verts:
        if v.co.z < 0.0:
            flare = 1.0 + 0.14 * min(-v.co.z / -cut, 1.0)
            v.co.x *= flare
            v.co.y *= flare
        v.co.z = max(v.co.z, cut)
    ground = cut + (high - cut) * buried
    for v in bm.verts:
        v.co.z -= ground


def mesh_object(name, bm, faces):
    bm.normal_update()
    cavity = []
    for v in bm.verts:
        mean = sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges)
        size = sum(e.calc_length() for e in v.link_edges) / len(v.link_edges)
        dip = (mean - v.co).dot(v.normal) / size
        cavity.append(max(0.45, min(1.0, 0.95 - dip * 1.6)))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    colors = mesh.color_attributes.new("cavity", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(cavity):
        colors.data[i].color = (c, c, c, 1.0)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    count = sum(len(p.vertices) - 2 for p in mesh.polygons)
    if count > faces:
        mod = obj.modifiers.new("decimate", "DECIMATE")
        mod.ratio = faces / count
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in obj.data.polygons:
        p.use_smooth = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    return obj


def export(name):
    for obj in bpy.context.scene.collection.objects:
        obj.select_set(True)
        print("ROCKS:", obj.name, sum(len(p.vertices) - 2 for p in obj.data.polygons), "triangles")
    bpy.ops.export_scene.gltf(
        filepath=str(OUT / (name + ".glb")),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_materials="NONE",
        export_vertex_color="ACTIVE",
        export_active_vertex_color_when_no_material=True,
    )


def rock(index):
    cuts, rough, squash = [(9, 0.20, 0.80), (13, 0.14, 0.70), (6, 0.24, 0.95), (11, 0.18, 0.58), (15, 0.16, 0.85)][index]
    bm = shaped(1000 + index, 6, cuts, rough, squash)
    erode(bm, 4)
    seat(bm, 0.12, 0.22)
    name = "rock_%d" % index
    for lod, faces in enumerate((2800, 600)):
        mesh_object("%s_LOD%d" % (name, lod), bm.copy(), faces)
    export(name)


def pebbles(index):
    """Un tas de galets roulés posés sur le sol, sans s'interpénétrer franchement."""
    rng = random.Random(2000 + index)
    placed = []
    stones = []
    for _ in range(600):
        if len(placed) >= 22:
            break
        size = 0.30 * (1.0 - 0.7 * len(placed) / 22) * rng.uniform(0.6, 1.15)
        at = Vector((rng.gauss(0, 0.45), rng.gauss(0, 0.45), 0.0))
        if any((at - p).length < (size + s) * 0.88 for p, s in placed):
            continue
        placed.append((at, size))
        stones.append((at, size, rng.randrange(10**6), rng.uniform(0, math.tau), rng.uniform(-0.2, 0.2)))
    name = "pebbles_%d" % index
    for lod, (level, faces) in enumerate(((3, 2900), (2, 700))):
        whole = bmesh.new()
        for at, size, seed, turn, tip in stones:
            bm = shaped(seed, level, 4, 0.10, 0.55)
            erode(bm, 2)
            seat(bm, 0.05, 0.28)
            matrix = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(tip, 4, "X") @ Matrix.Scale(size, 4)
            bm.transform(matrix)
            temp = bpy.data.meshes.new("temp")
            bm.to_mesh(temp)
            whole.from_mesh(temp)
            bpy.data.meshes.remove(temp)
            bm.free()
        mesh_object("%s_LOD%d" % (name, lod), whole, faces)
    export(name)


def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)


OUT.mkdir(parents=True, exist_ok=True)
for i in range(5):
    fresh()
    rock(i)
fresh()
pebbles(0)
