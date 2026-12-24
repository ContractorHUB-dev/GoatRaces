"""
Builds the 3D race assets for Goat Races and exports them as USDZ.

    /Applications/Blender.app/Contents/MacOS/Blender -b --python Tools/blender/build_race_assets.py -- \
        --out GoatRaces/Race3D/Models [--preview /tmp/previews]

Outputs:
    Goat.usdz  - one goat, split into rigid parts whose origins sit on the joints.
                 The app animates the parts in code (see GoatNode.swift), so there is no armature.
    Narragansett.usdz - the backdrop: Point Judith Lighthouse, the seawall and The Towers, and
                 Boon Street Market at the finish (CoastStatic), plus Ocean, Foam, Whitecaps, Boats,
                 Ferry, Gulls and Clouds as separate nodes the app shades or animates. Empties named
                 MarketLogoSign, MarketBandSign and VenueSign mark where the app hangs its signs.

Asset space is Blender's: +X forward (down the track), +Y to the goat's left / far side of the
track, +Z up. The app rotates the loaded root by -90 degrees about X to get SceneKit's Y-up.

Everything is generated from code so the look can be tuned and rebuilt without hand modelling.
"""

import bpy
import bmesh
import math
import os
import random
import sys
from mathutils import Matrix, Vector, noise

# ----------------------------------------------------------------------------- materials


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(srgb_to_linear(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4))


PALETTE = {
    # goat (Fur / FurLight / Blanket / Horn are re-tinted per goat in the app)
    "Fur": ("#F4F0E6", 0.9),
    "FurLight": ("#FFFDF7", 0.9),
    "Blanket": ("#E03838", 0.75),
    "BlanketTrim": ("#FFFFFF", 0.7),
    "Horn": ("#D9C7A0", 0.6),
    "Hoof": ("#3A2E2A", 0.5),
    "Nose": ("#5A3B3A", 0.5),
    "EyeWhite": ("#FFFFFF", 0.35),
    "EyeBlack": ("#17120F", 0.25),
    "Bell": ("#F2B632", 0.3),
    # coast
    "Granite": ("#BDB5A8", 0.95),
    "GraniteDark": ("#978F84", 0.95),
    "GraniteLight": ("#D6D0C4", 0.95),
    "SlateRoof": ("#5F6F6A", 0.8),
    "SlateRoofDark": ("#4A5854", 0.8),
    "Shingle": ("#ADA395", 0.95),
    "ShingleDark": ("#8F877B", 0.95),
    "ShingleBlue": ("#8FA6B2", 0.95),
    "BrickRed": ("#B5523F", 0.9),
    "RoofRed": ("#C2402F", 0.8),
    "BarnRed": ("#D4553B", 0.85),
    "Trim": ("#FFF8EA", 0.8),
    "Window": ("#3B4756", 0.35),
    "Asphalt": ("#61656C", 0.95),
    "Sidewalk": ("#DDD8CB", 0.95),
    "Rope": ("#EAD9AE", 0.9),
    "Piling": ("#8C6B4B", 0.9),
    "WoodDark": ("#7C4A2A", 0.85),
    "WoodLight": ("#D9A066", 0.85),
    "Rock": ("#77716F", 0.95),
    "RockDark": ("#5B5657", 0.95),
    "Sand": ("#EFD9A7", 1.0),
    "WetSand": ("#D3B47E", 0.6),
    "Water": ("#2E93CF", 0.25),
    "Foam": ("#FFFFFF", 0.9),
    "LighthouseWhite": ("#FAF7EF", 0.8),
    "LighthouseBrown": ("#7B4B39", 0.85),
    "LanternBlack": ("#222226", 0.5),
    "LanternGlass": ("#FFEFA8", 0.2),
    "HullBlue": ("#2D5FA8", 0.6),
    "HullRed": ("#C8402F", 0.6),
    "Sail": ("#FFFDF5", 0.9),
    "BuoyRed": ("#E5483A", 0.6),
    "BuoyYellow": ("#FFD23F", 0.6),
    "BuoyBlue": ("#3B8FE0", 0.6),
    "Trap": ("#D2BE45", 0.8),
    "TrapDark": ("#8C7B28", 0.8),
    "UmbrellaRed": ("#E94F3D", 0.8),
    "UmbrellaBlue": ("#2F86D6", 0.8),
    "UmbrellaYellow": ("#FFD23F", 0.8),
    "UmbrellaTeal": ("#2FB6A8", 0.8),
    "Teal": ("#4FB6C4", 0.7),
    "AwningRed": ("#E2503F", 0.8),
    "DuneGrass": ("#B9C46B", 0.95),
    "GullGrey": ("#C9CED6", 0.9),
    "Leaf1": ("#5DAA3A", 0.95),
    "Leaf2": ("#7CC24A", 0.95),
    "Leaf3": ("#3F8A34", 0.95),
    "Trunk": ("#8A5A36", 0.9),
    "Flower1": ("#F26B8A", 0.8),
    "Flower2": ("#FFD84A", 0.8),
    "Hill": ("#86C45C", 1.0),
    "HillFar": ("#8FC3B4", 1.0),
    "Cloud": ("#FFFFFF", 1.0),
    "Metal": ("#6F6A66", 0.4),
    # Boon Street Market
    "MarketWall": ("#B9804F", 0.95),        # honey cedar shingles
    "MarketWallDark": ("#96623A", 0.95),
    "MarketTrim": ("#2E2A2A", 0.7),         # dark window frames and railings
    "MarketBlue": ("#A9C4CF", 0.8),         # pale blue-grey posts, brackets and eave trim
    "MarketDoor": ("#A9CDE4", 0.8),         # light blue barn doors
    "MarketSoffit": ("#C98A52", 0.9),       # warm wood under the canopy
    "MarketRoof": ("#8E949B", 0.85),
    "MarketFence": ("#A0593A", 0.9),
    "Plaza": ("#CFC5B4", 0.95),
    "WarmGlass": ("#FFD98C", 0.3),
    "Bulb": ("#FFF4C8", 0.3),
}

_materials = {}


def material(name):
    if name in _materials:
        return _materials[name]
    hex_value, rough = PALETTE[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*hex_rgb(hex_value), 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if name == "Bell":
        bsdf.inputs["Metallic"].default_value = 0.8
    _materials[name] = m
    return m


# ----------------------------------------------------------------------------- mesh builder


def catmull(p0, p1, p2, p3, t):
    t2, t3 = t * t, t * t * t
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)


class Builder:
    """Accumulates primitives into one mesh. Faces are smooth; edges sharper than 42 degrees are split."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.slots = []

    def _slot(self, mat):
        if mat not in self.slots:
            self.slots.append(mat)
        return self.slots.index(mat)

    def _tag(self, verts, mat):
        idx = self._slot(mat)
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = idx
            f.smooth = True
        bmesh.ops.recalc_face_normals(self.bm, faces=list(faces))
        return faces

    @staticmethod
    def _matrix(loc, rot, scale):
        m = Matrix.Translation(Vector(loc))
        if rot is not None:
            m = m @ (Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X"))
        if scale is not None:
            m = m @ Matrix.Diagonal((*scale, 1.0))
        return m

    def box(self, size, loc, mat, rot=None):
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=self._matrix(loc, rot, size))
        return self._tag(r["verts"], mat)

    def cyl(self, r_bottom, r_top, depth, loc, mat, rot=None, segments=16):
        r = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segments,
                                  radius1=r_bottom, radius2=r_top, depth=depth, matrix=self._matrix(loc, rot, None))
        return self._tag(r["verts"], mat)

    def sphere(self, radius, loc, mat, scale=None, rot=None, subdiv=3, bump=0.0, bump_scale=1.0, seed=0.0):
        r = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=radius, matrix=self._matrix(loc, rot, scale))
        if bump:
            c = Vector(loc)
            for v in r["verts"]:
                d = v.co - c
                n = noise.noise((v.co + Vector((seed, seed * 1.7, seed * 0.3))) * bump_scale)
                v.co = c + d * (1.0 + bump * n)
        return self._tag(r["verts"], mat)

    def prism(self, profile, length, loc, mat, rot=None):
        """Extrudes a 2D profile (list of (y, z)) along X, centred on `loc`."""
        m = self._matrix(loc, rot, None)
        front = [self.bm.verts.new(m @ Vector((length / 2, y, z))) for y, z in profile]
        back = [self.bm.verts.new(m @ Vector((-length / 2, y, z))) for y, z in profile]
        n = len(profile)
        self.bm.faces.new(front)
        self.bm.faces.new(list(reversed(back)))
        for i in range(n):
            j = (i + 1) % n
            self.bm.faces.new([front[i], back[i], back[j], front[j]])
        return self._tag(front + back, mat)

    def loft(self, stations, mat, segments=14, ref=(0, 1, 0), samples=5, cap=(1.0, 1.0), ridges=0, ridge_amp=0.0):
        """
        Sweeps an elliptical section along a smooth spine.
        stations: [(position, ra, rb)] - ra is the radius along `ref`, rb along spine x ref.
        cap: roundness of the start/end cap (0 = flat disc, 1 = hemisphere).
        """
        pts = [(Vector(p), ra, rb) for p, ra, rb in stations]
        ext = [pts[0]] + pts + [pts[-1]]
        rings = []
        for i in range(len(pts) - 1):
            p0, p1, p2, p3 = ext[i], ext[i + 1], ext[i + 2], ext[i + 3]
            steps = samples if i < len(pts) - 2 else samples + 1
            for s in range(steps):
                t = s / samples
                rings.append((catmull(p0[0], p1[0], p2[0], p3[0], t),
                              max(0.001, catmull(p0[1], p1[1], p2[1], p3[1], t)),
                              max(0.001, catmull(p0[2], p1[2], p2[2], p3[2], t))))
        refv = Vector(ref).normalized()
        count = len(rings)
        frames = []
        for i, (p, ra, rb) in enumerate(rings):
            a = rings[max(i - 1, 0)][0]
            b = rings[min(i + 1, count - 1)][0]
            t = (b - a).normalized()
            side = (refv - t * refv.dot(t)).normalized()
            up = t.cross(side).normalized()
            if ridges:
                k = 1.0 + ridge_amp * math.sin(i / (count - 1) * ridges * math.tau)
                ra, rb = ra * k, rb * k
            frames.append((p, t, side, up, ra, rb))

        def ring(p, side, up, ra, rb):
            return [self.bm.verts.new(p + side * (ra * math.cos(j / segments * math.tau)) + up * (rb * math.sin(j / segments * math.tau)))
                    for j in range(segments)]

        loops = []
        # start cap
        p, t, side, up, ra, rb = frames[0]
        depth = cap[0] * min(ra, rb)
        start_pole = self.bm.verts.new(p - t * depth)
        if cap[0] > 0:
            for k in (2, 1):
                ang = k / 3 * (math.pi / 2)
                loops.append(ring(p - t * (depth * math.sin(ang)), side, up, ra * math.cos(ang), rb * math.cos(ang)))
        for p, t, side, up, ra, rb in frames:
            loops.append(ring(p, side, up, ra, rb))
        p, t, side, up, ra, rb = frames[-1]
        depth = cap[1] * min(ra, rb)
        if cap[1] > 0:
            for k in (1, 2):
                ang = k / 3 * (math.pi / 2)
                loops.append(ring(p + t * (depth * math.sin(ang)), side, up, ra * math.cos(ang), rb * math.cos(ang)))
        end_pole = self.bm.verts.new(p + t * depth)

        for a, b in zip(loops, loops[1:]):
            for j in range(segments):
                k = (j + 1) % segments
                self.bm.faces.new([a[j], a[k], b[k], b[j]])
        for j in range(segments):
            k = (j + 1) % segments
            self.bm.faces.new([start_pole, loops[0][k], loops[0][j]])
            self.bm.faces.new([end_pole, loops[-1][j], loops[-1][k]])
        verts = [start_pole, end_pole] + [v for l in loops for v in l]
        return self._tag(verts, mat)

    def finish(self, origin=(0, 0, 0), parent=None, collection=None):
        bm = self.bm
        bmesh.ops.translate(bm, verts=bm.verts, vec=-Vector(origin))
        bm.normal_update()
        limit = math.radians(50)
        for e in bm.edges:
            if len(e.link_faces) == 2:
                e.smooth = e.calc_face_angle(0.0) < limit
            else:
                e.smooth = False
        mesh = bpy.data.meshes.new(self.name)
        bm.to_mesh(mesh)
        bm.free()
        for name in self.slots:
            mesh.materials.append(material(name))
        obj = bpy.data.objects.new(self.name, mesh)
        (collection or bpy.context.scene.collection).objects.link(obj)
        place(obj, origin, parent)
        return obj


def place(obj, origin, parent):
    origin = Vector(origin)
    if parent is not None:
        obj.parent = parent
        obj.location = origin - parent.matrix_world.translation
    else:
        obj.location = origin
    bpy.context.view_layer.update()


def empty(name, origin, parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    place(obj, origin, parent)
    return obj


# ----------------------------------------------------------------------------- goat


def build_goat():
    root = empty("Goat", (0, 0, 0))
    body = empty("Body", (0, 0, 0), root)  # bounce + pitch pivot

    # torso
    b = Builder("Torso")
    b.loft([((-0.50, 0, 0.750), 0.160, 0.180),
            ((-0.36, 0, 0.750), 0.235, 0.255),
            ((-0.12, 0, 0.735), 0.255, 0.275),
            ((0.12, 0, 0.730), 0.255, 0.285),
            ((0.32, 0, 0.750), 0.235, 0.280),
            ((0.45, 0, 0.790), 0.170, 0.210)], "Fur", segments=20)
    b.finish(parent=body)

    # blanket: a snug band round the barrel with white piping, plus anchors for the number decals
    b = Builder("Blanket")
    b.loft([((-0.27, 0, 0.744), 0.258, 0.279),
            ((-0.12, 0, 0.735), 0.268, 0.289),
            ((0.04, 0, 0.732), 0.268, 0.296),
            ((0.21, 0, 0.741), 0.260, 0.297)], "Blanket", segments=24, cap=(0, 0))
    for x0, x1, z, ra, rb in ((-0.295, -0.262, 0.745, 0.264, 0.285), (0.202, 0.235, 0.742, 0.262, 0.300)):
        b.loft([((x0, 0, z), ra, rb), ((x1, 0, z), ra, rb)], "BlanketTrim", segments=24, samples=1, cap=(0.15, 0.15))
    b.finish(parent=body)
    empty("NumberL", (-0.03, 0.276, 0.745), body)
    empty("NumberR", (-0.03, -0.276, 0.745), body)

    # tail
    tail_origin = (-0.49, 0, 0.88)
    b = Builder("Tail")
    b.loft([((-0.47, 0, 0.86), 0.050, 0.050),
            ((-0.57, 0, 0.98), 0.052, 0.052),
            ((-0.62, 0, 1.10), 0.045, 0.045),
            ((-0.61, 0, 1.19), 0.018, 0.018)], "Fur", segments=10)
    b.finish(origin=tail_origin, parent=body)

    # neck + collar + bell
    neck_origin = (0.36, 0, 0.86)
    b = Builder("Neck")
    b.loft([((0.34, 0, 0.83), 0.135, 0.180),
            ((0.46, 0, 1.01), 0.118, 0.145),
            ((0.56, 0, 1.18), 0.105, 0.120)], "Fur", segments=16)
    b.loft([((0.425, 0, 0.955), 0.137, 0.168), ((0.452, 0, 0.995), 0.132, 0.160)], "Blanket", segments=18, samples=1, cap=(0.2, 0.2))
    b.sphere(0.052, (0.575, 0, 0.895), "Bell", subdiv=2)
    neck = b.finish(origin=neck_origin, parent=body)

    # head: big cranium, tapered muzzle, cartoon eyes, ringed horns, beard
    head_origin = (0.56, 0, 1.18)
    b = Builder("Head")
    b.loft([((0.47, 0, 1.275), 0.100, 0.110),
            ((0.56, 0, 1.265), 0.172, 0.178),
            ((0.66, 0, 1.245), 0.190, 0.188),
            ((0.77, 0, 1.200), 0.152, 0.150),
            ((0.87, 0, 1.150), 0.116, 0.110),
            ((0.95, 0, 1.110), 0.098, 0.090)], "Fur", segments=20)
    b.loft([((0.815, 0, 1.172), 0.136, 0.130),
            ((0.89, 0, 1.138), 0.124, 0.116),
            ((0.957, 0, 1.106), 0.104, 0.094)], "FurLight", segments=20)
    b.sphere(0.052, (1.012, 0, 1.128), "Nose", scale=(0.7, 1.25, 0.72), subdiv=2)
    b.loft([((0.885, 0, 1.045), 0.045, 0.052),
            ((0.880, 0, 0.950), 0.040, 0.046),
            ((0.862, 0, 0.855), 0.012, 0.012)], "FurLight", segments=10)
    for s in (1, -1):
        eye = Vector((0.745, s * 0.132, 1.285))
        look = Vector((0.62, s * 0.78, 0.06)).normalized()
        b.sphere(0.070, eye, "EyeWhite", subdiv=3)
        b.sphere(0.046, eye + look * 0.036, "EyeBlack", subdiv=3)
        b.sphere(0.015, eye + look * 0.070 + Vector((0.012, 0, 0.022)), "EyeWhite", subdiv=1)
        b.loft([((0.690, s * 0.118, 1.372), 0.026, 0.026), ((0.800, s * 0.160, 1.352), 0.024, 0.022)], "Fur", segments=8, samples=2)
        b.loft([((0.60, s * 0.075, 1.38), 0.050, 0.050),
                ((0.575, s * 0.100, 1.53), 0.045, 0.045),
                ((0.45, s * 0.140, 1.625), 0.035, 0.035),
                ((0.32, s * 0.175, 1.590), 0.023, 0.023),
                ((0.255, s * 0.195, 1.480), 0.008, 0.008)], "Horn", segments=10, samples=7, ridges=9, ridge_amp=0.07)
    head = b.finish(origin=head_origin, parent=neck)

    for s, name in ((1, "EarL"), (-1, "EarR")):
        ear_origin = (0.565, s * 0.165, 1.300)
        b = Builder(name)
        b.loft([((0.565, s * 0.150, 1.300), 0.034, 0.018),
                ((0.552, s * 0.255, 1.292), 0.078, 0.024),
                ((0.535, s * 0.360, 1.245), 0.072, 0.022),
                ((0.522, s * 0.435, 1.185), 0.020, 0.010)], "Fur", segments=10, ref=(1, 0, 0))
        b.finish(origin=ear_origin, parent=head)

    # legs: upper segment pivots at the hip, lower at the knee / hock
    def leg(tag, s, hip, upper, knee, lower, hoof_at):
        b = Builder("Leg" + tag)
        b.loft(upper, "Fur", segments=12)
        up = b.finish(origin=hip, parent=body)
        b = Builder("Shin" + tag)
        b.loft(lower, "Fur", segments=12)
        b.cyl(0.074, 0.058, 0.095, (hoof_at[0], hoof_at[1], 0.0475), "Hoof", segments=14)
        b.finish(origin=knee, parent=up)

    for s, side in ((1, "L"), (-1, "R")):
        y = s * 0.150
        leg("F" + side, s, (0.30, y, 0.62),
            [((0.30, y, 0.70), 0.095, 0.110), ((0.30, y, 0.52), 0.078, 0.086), ((0.30, y, 0.34), 0.056, 0.058)],
            (0.30, y, 0.34),
            [((0.30, y, 0.36), 0.054, 0.056), ((0.30, y, 0.20), 0.044, 0.046), ((0.305, y, 0.085), 0.050, 0.053)],
            (0.31, y))
        leg("B" + side, s, (-0.33, y, 0.64),
            [((-0.33, y, 0.72), 0.100, 0.140), ((-0.36, y, 0.54), 0.082, 0.100), ((-0.40, y, 0.36), 0.056, 0.060)],
            (-0.40, y, 0.36),
            [((-0.40, y, 0.38), 0.054, 0.056), ((-0.37, y, 0.20), 0.044, 0.046), ((-0.35, y, 0.085), 0.050, 0.053)],
            (-0.345, y))
    return root


# ----------------------------------------------------------------------------- Narragansett coast
#
# A stylised diorama, not a survey. The course runs along the beach from the water to town:
#   start (x = 0)   - open ocean on the far side: Point Judith Lighthouse on its rocky point,
#                     sailboats, a lobster boat and the Block Island ferry
#   mid-course      - the granite seawall and Ocean Road with The Towers
#   finish (x = 32) - Boon Street Market, right behind the finish line

LAND_TOP = 1.8        # height of the seawall / road level above the sand
SEAWALL_Y = 13.6      # beach-facing face of the seawall
SEA_EDGE_X = -4.0     # the land starts here; open water lies to the left of it
PLAZA_X = 24.0        # the seawall steps back here to make room for the market plaza
PLAZA_BACK_Y = 21.6


def plate(b, points, thickness, mat):
    """A thin double-sided plate through `points` (coplanar, convex)."""
    pts = [Vector(p) for p in points]
    n = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized() * (thickness / 2)
    front = [b.bm.verts.new(p + n) for p in pts]
    back = [b.bm.verts.new(p - n) for p in pts]
    b.bm.faces.new(front)
    b.bm.faces.new(list(reversed(back)))
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        b.bm.faces.new([front[i], back[i], back[j], front[j]])
    return b._tag(front + back, mat)


def bushy_tree(b, x, y, scale, rng, tall=False, base=0.0):
    h = (3.6 if tall else 2.2) * scale
    b.loft([((x, y, base), 0.34 * scale, 0.34 * scale), ((x + 0.05 * scale, y, base + h * 0.5), 0.24 * scale, 0.24 * scale),
            ((x, y, base + h), 0.20 * scale, 0.20 * scale)], "Trunk", segments=8, samples=2, cap=(0, 0.5))
    mats = ["Leaf1", "Leaf2", "Leaf3"]
    if tall:
        blobs = [((0, 0, h + 0.2 * scale), 1.35 * scale, (1, 1, 1.25)), ((0.2 * scale, 0, h + 1.7 * scale), 1.1 * scale, (1, 1, 1.3)),
                 ((-0.1 * scale, 0.1, h + 3.0 * scale), 0.8 * scale, (1, 1, 1.35))]
    else:
        blobs = [((0, 0, h + 0.9 * scale), 1.75 * scale, (1, 1, 0.9)), ((1.15 * scale, 0.2, h + 0.35 * scale), 1.25 * scale, (1, 1, 0.9)),
                 ((-1.2 * scale, -0.1, h + 0.45 * scale), 1.3 * scale, (1, 1, 0.9)), ((0.25 * scale, -0.5, h + 1.9 * scale), 1.2 * scale, (1, 1, 0.9)),
                 ((-0.3 * scale, 0.7, h + 1.2 * scale), 1.3 * scale, (1, 1, 0.9))]
    for i, (off, r, sc) in enumerate(blobs):
        b.sphere(r, (x + off[0], y + off[1], base + off[2]), mats[(i + rng.randrange(3)) % 3], scale=sc, subdiv=3,
                 bump=0.16, bump_scale=1.6 / scale, seed=rng.random() * 50)


def umbrella(b, x, y, colors, rng, towel="Teal"):
    lean = (rng.random() - 0.5) * 0.25
    top = Vector((x + lean * 2.2, y, 2.25))
    b.loft([((x, y, 0), 0.045, 0.045), (tuple(top), 0.04, 0.04)], "Trim", segments=6, samples=1, cap=(0, 0.5))
    axis = (top - Vector((x, y, 0))).normalized()
    side = axis.cross(Vector((0, 1, 0))).normalized()
    fwd = axis.cross(side).normalized()
    apex = b.bm.verts.new(top + axis * 0.18)
    n = 10
    rim = [b.bm.verts.new(top - axis * 0.42 + (side * math.cos(i / n * math.tau) + fwd * math.sin(i / n * math.tau)) * 1.55) for i in range(n)]
    under = b.bm.verts.new(top - axis * 0.30)
    for i in range(n):
        j = (i + 1) % n
        f = b.bm.faces.new([apex, rim[i], rim[j]])
        f.material_index = b._slot(colors[i % len(colors)])
        f.smooth = False
        g = b.bm.faces.new([under, rim[j], rim[i]])
        g.material_index = b._slot(colors[i % len(colors)])
        g.smooth = False
    bmesh.ops.recalc_face_normals(b.bm, faces=list({f for v in rim for f in v.link_faces}))
    b.sphere(0.07, top + axis * 0.2, "Trim", subdiv=1)
    b.box((1.05, 1.9, 0.04), (x + 0.5, y - 0.2, 0.02), towel, rot=(0, 0, rng.random() * 0.8 - 0.4))


def cottage(b, x, y, w, d, h, wall, rng, porch=True):
    base = LAND_TOP
    front = y - d / 2
    b.box((w, d, h), (x, y, base + h / 2), wall)
    for k in range(1, int(h / 0.45)):  # shingle courses
        b.box((w + 0.02, 0.03, 0.025), (x, front - 0.01, base + k * 0.45), "ShingleDark")
    for sx in (-1, 1):
        b.box((0.22, 0.22, h), (x + sx * (w / 2 - 0.05), front + 0.02, base + h / 2), "Trim")
    rh = d * 0.42
    half = d / 2 + 0.45
    b.prism([(-half, 0), (half, 0), (0, rh)], w + 0.9, (x, y, base + h), "SlateRoof")
    b.prism([(-half - 0.1, -0.12), (half + 0.1, -0.12), (half + 0.1, 0.02), (-half - 0.1, 0.02)], w + 1.1, (x, y, base + h), "Trim")
    b.box((0.8, 0.8, rh + 1.3), (x + w * 0.28, y + 0.6, base + h + rh * 0.55), "BrickRed")
    # dormer
    b.box((1.7, 1.6, 1.3), (x - w * 0.18, front + 1.0, base + h + 0.75), wall)
    b.prism([(-1.05, 0), (1.05, 0), (0, 0.75)], 1.9, (x - w * 0.18, front + 1.0, base + h + 1.4), "SlateRoofDark", rot=(0, 0, math.pi / 2))
    b.box((0.9, 0.1, 0.8), (x - w * 0.18, front + 0.16, base + h + 0.85), "Trim")
    b.box((0.7, 0.12, 0.6), (x - w * 0.18, front + 0.13, base + h + 0.85), "Window")
    # door and windows
    b.box((1.05, 0.1, 2.05), (x, front - 0.02, base + 1.02), "Trim")
    b.box((0.85, 0.12, 1.9), (x, front - 0.04, base + 0.95), "Teal" if rng.random() < 0.5 else "BarnRed")
    for sx in (-1, 1):
        wx = x + sx * w * 0.3
        b.box((1.25, 0.1, 1.35), (wx, front - 0.02, base + h * 0.55), "Trim")
        b.box((1.0, 0.12, 1.1), (wx, front - 0.04, base + h * 0.55), "Window")
        b.box((0.06, 0.14, 1.1), (wx, front - 0.06, base + h * 0.55), "Trim")
        b.box((1.0, 0.14, 0.06), (wx, front - 0.06, base + h * 0.55), "Trim")
    if porch:
        b.box((w + 0.3, 1.9, 0.16), (x, front - 0.95, base + 2.55), "SlateRoofDark", rot=(0.12, 0, 0))
        b.box((w + 0.1, 1.8, 0.2), (x, front - 0.9, base + 0.1), "Trim")
        for k in range(4):
            b.box((0.14, 0.14, 2.4), (x - w / 2 + 0.15 + k * (w - 0.3) / 3, front - 1.7, base + 1.25), "Trim")


def boat_hull(b, x, y, length, beam, mat, heading=0.0, stripe="Trim", height=1.0):
    rot = Matrix.Rotation(heading, 4, "Z")
    c = Vector((x, y, 0))

    def p(lx, lz):
        return tuple(c + rot @ Vector((lx, 0, lz)))

    ref = tuple(rot @ Vector((0, 1, 0)))
    b.loft([(p(-length / 2, 0.35 * height), beam * 0.42, 0.5 * height), (p(-length * 0.15, 0.3 * height), beam * 0.5, 0.55 * height),
            (p(length * 0.25, 0.32 * height), beam * 0.44, 0.55 * height), (p(length / 2, 0.5 * height), beam * 0.08, 0.38 * height)],
           mat, segments=14, ref=ref, cap=(0.4, 0.6))
    b.loft([(p(-length / 2, 0.72 * height), beam * 0.44, 0.1 * height), (p(-length * 0.15, 0.72 * height), beam * 0.52, 0.1 * height),
            (p(length * 0.25, 0.75 * height), beam * 0.46, 0.1 * height), (p(length / 2, 0.84 * height), beam * 0.09, 0.08 * height)],
           stripe, segments=14, ref=ref, cap=(0.4, 0.6))
    return c, rot


def sailboat(b, x, y, hull, heading, scale=1.0):
    c, rot = boat_hull(b, x, y, 5.2 * scale, 1.7 * scale, hull, heading, height=scale)

    def w(lx, ly, lz):
        return tuple(c + rot @ Vector((lx * scale, ly * scale, lz * scale)))

    b.loft([(w(0.3, 0, 0.6), 0.06 * scale, 0.06 * scale), (w(0.3, 0, 7.4), 0.04 * scale, 0.04 * scale)], "Trim", segments=6, samples=1)
    plate(b, [w(0.18, 0, 1.3), w(-2.5, 0, 1.3), w(0.18, 0, 7.1)], 0.05, "Sail")
    plate(b, [w(0.42, 0, 1.1), w(2.55, 0, 1.0), w(0.42, 0, 6.2)], 0.05, "Sail")
    b.box((1.2 * scale, 0.9 * scale, 0.5 * scale), w(-0.6, 0, 1.0), "Trim", rot=(0, 0, heading))


def solid(b, verts, faces, mat):
    """A closed solid from explicit vertices and face index lists."""
    vs = [b.bm.verts.new(v) for v in verts]
    for f in faces:
        b.bm.faces.new([vs[i] for i in f])
    return b._tag(vs, mat)


def hip_roof(b, cx, cy, hx, hy, z0, rise, ridge_half, mat):
    solid(b, [(cx - hx, cy - hy, z0), (cx + hx, cy - hy, z0), (cx + hx, cy + hy, z0), (cx - hx, cy + hy, z0),
              (cx - ridge_half, cy, z0 + rise), (cx + ridge_half, cy, z0 + rise)],
          [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4), (3, 2, 1, 0)], mat)


def roof_skirt(b, cx, cy, inner, z_in, outer, z_out, thick, mat, soffit):
    """The broad canopy round the market: a sloping ring from the wall line out to the eave."""
    (ix, iy), (ox, oy) = inner, outer
    ring = lambda hx, hy, z: [(cx - hx, cy - hy, z), (cx + hx, cy - hy, z), (cx + hx, cy + hy, z), (cx - hx, cy + hy, z)]
    verts = ring(ix, iy, z_in) + ring(ox, oy, z_out) + ring(ix, iy, z_in - thick) + ring(ox, oy, z_out - thick)
    faces = []
    for i in range(4):
        j = (i + 1) % 4
        faces += [(i, j, 4 + j, 4 + i), (8 + i, 12 + i, 12 + j, 8 + j), (4 + i, 4 + j, 12 + j, 12 + i), (i, 8 + i, 8 + j, j)]
    made = solid(b, verts, faces, mat)
    under = b._slot(soffit)
    for f in made:
        if f.normal.z < -0.3:
            f.material_index = under


def bulbs(b, a, c, spacing=0.45, r=0.075):
    a, c = Vector(a), Vector(c)
    n = max(1, int((c - a).length / spacing))
    for i in range(n + 1):
        b.sphere(r, a.lerp(c, i / n), "Bulb", subdiv=1)


def lantern(b, x, y, z):
    b.box((0.26, 0.26, 0.4), (x, y, z), "WarmGlass")
    b.box((0.34, 0.34, 0.07), (x, y, z + 0.23), "LanternBlack")
    b.box((0.3, 0.3, 0.05), (x, y, z - 0.22), "LanternBlack")
    b.cyl(0.16, 0.02, 0.16, (x, y, z + 0.34), "LanternBlack", segments=4)


def market(b, rng):
    """Boon Street Market: the old shingled depot with its sweeping canopy roof, right at the finish line."""
    # paved plaza at beach level
    b.box((44.0, PLAZA_BACK_Y - 7.7, 0.1), (PLAZA_X + 22.0, (PLAZA_BACK_Y + 7.7) / 2, 0.03), "Plaza")

    # --- main hall ---------------------------------------------------------------------------------
    hx0, hx1, hy0, hy1 = 30.8, 48.8, 11.6, 18.6
    mx, my = (hx0 + hx1) / 2, (hy0 + hy1) / 2
    half_x, half_y = (hx1 - hx0) / 2, (hy1 - hy0) / 2
    wall_h = 4.5
    b.box((hx1 - hx0, hy1 - hy0, 0.35), (mx, my, 0.17), "Granite")
    b.box((hx1 - hx0 - 0.1, hy1 - hy0 - 0.1, wall_h), (mx, my, wall_h / 2), "MarketWall")
    for k in range(1, 10):  # shingle courses on the front and the left end
        b.box((hx1 - hx0, 0.03, 0.03), (mx, hy0 + 0.04, 0.35 + k * 0.36), "MarketWallDark")
        b.box((0.03, hy1 - hy0, 0.03), (hx0 + 0.04, my, 0.35 + k * 0.36), "MarketWallDark")
    for cxn in (hx0 + 0.1, hx1 - 0.1):
        b.box((0.26, 0.26, wall_h), (cxn, hy0 + 0.08, wall_h / 2), "MarketBlue")
    # canopy skirt, then the steep upper roof with a gable at each end
    eave_out = 2.4
    roof_skirt(b, mx, my, (half_x + 0.15, half_y + 0.15), 4.55, (half_x + eave_out, half_y + eave_out), 3.45, 0.16, "MarketRoof", "MarketSoffit")
    hip_roof(b, mx, my, half_x + 0.5, half_y + 0.5, 4.4, 3.9, half_x - 3.4, "MarketRoof")
    b.box((2 * (half_x - 3.4) + 0.3, 0.28, 0.2), (mx, my, 8.32), "MarketBlue")
    front_eave = hy0 - eave_out
    for gx in (mx - 6.2, mx + 6.2):
        gy_front = hy0 - 0.7
        length = my - gy_front
        b.prism([(-2.5, 0), (2.5, 0), (0, 3.15)], length, (gx, gy_front + length / 2, 4.5), "MarketRoof", rot=(0, 0, math.pi / 2))
        b.prism([(-2.15, 0), (2.15, 0), (0, 2.7)], 0.14, (gx, gy_front - 0.03, 4.55), "MarketWall", rot=(0, 0, math.pi / 2))
        b.box((1.9, 0.12, 0.14), (gx, gy_front - 0.12, 5.15), "Trim")
        b.cyl(0.9, 0.9, 0.12, (gx, gy_front - 0.1, 5.2), "Trim", rot=(math.pi / 2, 0, 0), segments=20)
        b.cyl(0.74, 0.74, 0.16, (gx, gy_front - 0.11, 5.2), "Window", rot=(math.pi / 2, 0, 0), segments=20)
        b.box((2.4, 0.3, 0.95), (gx, gy_front - 0.02, 4.72), "MarketWall")
        b.box((2.1, 0.34, 0.1), (gx, gy_front - 0.06, 5.2), "Trim")
        bulbs(b, (gx - 2.5, gy_front - 0.12, 4.56), (gx, gy_front - 0.12, 7.7), 0.42)
        bulbs(b, (gx + 2.5, gy_front - 0.12, 4.56), (gx, gy_front - 0.12, 7.7), 0.42)
    b.cyl(0.13, 0.13, 1.6, (mx + 2.4, my + 0.8, 8.3), "Metal", segments=8)
    # string lights round the eaves
    ex0, ex1 = hx0 - eave_out, hx1 + eave_out
    bulbs(b, (ex0, front_eave - 0.05, 3.42), (ex1, front_eave - 0.05, 3.42))
    bulbs(b, (ex0 - 0.05, front_eave, 3.42), (ex0 - 0.05, hy1 + eave_out, 3.42))
    bulbs(b, (ex1 + 0.05, front_eave, 3.42), (ex1 + 0.05, hy1 + eave_out, 3.42))
    bulbs(b, (ex0, front_eave, 3.5), (hx0 - 0.15, hy0 - 0.15, 4.6), 0.42)
    bulbs(b, (ex1, front_eave, 3.5), (hx1 + 0.15, hy0 - 0.15, 4.6), 0.42)
    # canopy posts with braces
    px = hx0 + 0.9
    while px < hx1:
        b.box((0.24, 0.24, 3.3), (px, front_eave + 0.45, 1.65), "MarketBlue")
        b.box((0.16, 1.75, 0.16), (px, front_eave + 1.2, 2.95), "MarketBlue", rot=(0.62, 0, 0))
        for sgn in (-1, 1):
            b.box((0.9, 0.14, 0.14), (px + sgn * 0.36, front_eave + 0.45, 3.0), "MarketBlue", rot=(0, sgn * 0.75, 0))
        px += 3.24
    b.box((hx1 - hx0 + 2 * eave_out, 0.2, 0.26), (mx, front_eave + 0.08, 3.36), "MarketBlue")
    b.box((hx1 - hx0, 0.16, 0.22), (mx, front_eave + 0.45, 3.32), "MarketBlue")
    # doors, windows and lanterns along the front
    for sgn in (-1, 1):
        b.box((1.5, 0.1, 2.9), (mx - 0.6 + sgn * 1.95, hy0 - 0.06, 1.75), "MarketDoor")
        b.box((1.5, 0.12, 0.1), (mx - 0.6 + sgn * 1.95, hy0 - 0.08, 3.15), "MarketBlue")
    b.box((2.3, 0.12, 2.9), (mx - 0.6, hy0 - 0.02, 1.75), "MarketTrim")
    b.box((2.0, 0.14, 2.6), (mx - 0.6, hy0 - 0.05, 1.7), "WarmGlass")
    b.box((0.1, 0.18, 2.6), (mx - 0.6, hy0 - 0.07, 1.7), "MarketTrim")
    for wx in (mx - 4.4, mx + 3.4, mx + 5.2, mx + 7.0):
        b.box((1.4, 0.12, 2.2), (wx, hy0 - 0.02, 2.2), "MarketTrim")
        b.box((1.15, 0.14, 1.95), (wx, hy0 - 0.05, 2.2), "WarmGlass")
        b.box((0.07, 0.17, 1.95), (wx, hy0 - 0.07, 2.2), "MarketTrim")
        b.box((1.15, 0.17, 0.07), (wx, hy0 - 0.07, 2.5), "MarketTrim")
    for lx in (mx - 5.5, mx - 3.3, mx + 2.2, mx + 6.1, mx + 8.2):
        lantern(b, lx, hy0 - 0.28, 2.75)
    # the square logo sign by the corner, ringed with marquee bulbs (the app applies the logo itself)
    sx, sz, half = 32.75, 2.3, 1.42
    b.box((2 * half + 0.24, 0.16, 2 * half + 0.24), (sx, hy0 - 0.06, sz), "LanternBlack")
    empty("MarketLogoSign", (sx, hy0 - 0.16, sz))
    for a, c in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
        bulbs(b, (sx + a[0] * (half + 0.22), hy0 - 0.2, sz + a[1] * (half + 0.22)),
              (sx + c[0] * (half + 0.22), hy0 - 0.2, sz + c[1] * (half + 0.22)), 0.3, 0.062)

    # --- two-storey annex with the balcony sign -----------------------------------------------------
    ax0, ax1, ay0, ay1 = 24.9, 30.8, 10.6, 17.8
    acx = (ax0 + ax1) / 2
    b.box((ax1 - ax0, ay1 - ay0, 3.1), (acx, (ay0 + ay1) / 2, 1.55), "MarketWall")
    b.box((ax1 - ax0 + 0.5, 0.5, 0.22), (acx, ay0 - 0.12, 3.02), "MarketBlue")
    for k in range(4):  # shop windows
        wx = ax0 + 0.85 + k * 1.42
        b.box((1.2, 0.12, 2.1), (wx, ay0 - 0.03, 1.45), "WarmGlass")
        b.box((0.08, 0.16, 2.1), (wx + 0.66, ay0 - 0.05, 1.45), "MarketTrim")
    b.box((ax1 - ax0, 0.16, 0.3), (acx, ay0 - 0.03, 0.3), "MarketTrim")
    # balcony front carries the long sign; upper storey sits back behind the railing
    b.box((ax1 - ax0 + 0.2, 1.3, 0.16), (acx, ay0 + 0.6, 3.18), "MarketWallDark")
    b.box((ax1 - ax0 + 0.1, 0.14, 1.0), (acx, ay0 - 0.05, 3.75), "MarketWall")
    empty("MarketBandSign", (acx, ay0 - 0.14, 3.75))
    bulbs(b, (ax0, ay0 - 0.16, 3.18), (ax1, ay0 - 0.16, 3.18), 0.4, 0.062)
    b.box((ax1 - ax0 - 0.2, ay1 - ay0 - 1.6, 2.5), (acx, (ay0 + ay1) / 2 + 0.8, 4.35), "MarketWall")
    for wx in (acx - 1.5, acx + 1.5):
        b.box((1.5, 0.12, 1.3), (wx, ay0 + 1.56, 4.5), "MarketTrim")
        b.box((1.25, 0.14, 1.05), (wx, ay0 + 1.53, 4.5), "WarmGlass")
    b.box((ax1 - ax0 + 0.5, ay1 - ay0 - 1.0, 0.22), (acx, (ay0 + ay1) / 2 + 0.7, 5.7), "MarketRoof")
    for k in range(9):
        b.box((0.07, 0.07, 0.9), (ax0 + 0.1 + k * (ax1 - ax0 - 0.2) / 8, ay0 + 0.05, 4.7), "LanternBlack")
    b.box((ax1 - ax0, 0.08, 0.08), (acx, ay0 + 0.05, 5.15), "LanternBlack")
    # patio fence of horizontal boards, barrels and a sandwich board out front
    fy = 8.6
    for k in range(5):
        b.box((ax1 - ax0 + 1.6, 0.08, 0.2), (acx - 0.5, fy, 0.2 + k * 0.26), "MarketFence")
    for fx in (ax0 - 1.3, acx - 0.5, ax1 + 0.3):
        b.box((0.2, 0.2, 1.45), (fx, fy + 0.05, 0.72), "MarketTrim")
        lantern(b, fx, fy + 0.05, 1.7)
    for bx2, by2 in ((mx - 2.6, hy0 - 1.1), (mx + 1.5, hy0 - 1.2)):
        b.cyl(0.38, 0.38, 0.95, (bx2, by2, 0.52), "Piling", segments=12)
        b.cyl(0.42, 0.42, 0.5, (bx2, by2, 0.52), "WoodDark", segments=12)
        for z in (0.2, 0.84):
            b.cyl(0.4, 0.4, 0.06, (bx2, by2, z), "Metal", segments=12)
    for sgn in (-1, 1):
        b.box((0.8, 0.05, 1.2), (mx + 0.4, hy0 - 2.9 + sgn * 0.2, 0.6), "Trim", rot=(sgn * -0.28, 0, 0))
    for lpx in (52.5, 58.5):
        b.loft([((lpx, 9.2, 0), 0.09, 0.09), ((lpx, 9.2, 3.0), 0.06, 0.06)], "LanternBlack", segments=6, samples=1)
        lantern(b, lpx, 9.2, 3.25)


def build_coast():
    rng = random.Random(1888)
    b = Builder("CoastStatic")

    # --- rope-and-piling fence on the far side of the course -------------------------------------
    fence_y, x0, x1, step = 7.1, -22.0, 58.0, 3.2
    posts = []
    x = x0
    while x <= x1 + 0.01:
        h = 1.12 + rng.random() * 0.12
        b.cyl(0.17, 0.15, h, (x, fence_y, h / 2), "Piling", segments=10)
        b.cyl(0.165, 0.13, 0.16, (x, fence_y, h + 0.05), "Trim", segments=10)
        posts.append(x)
        x += step
    for a, c in zip(posts, posts[1:]):
        for z, sag in ((0.92, 0.2), (0.5, 0.14)):
            b.loft([((a, fence_y, z), 0.035, 0.035), (((a + c) / 2, fence_y, z - sag), 0.035, 0.035), ((c, fence_y, z), 0.035, 0.035)],
                   "Rope", segments=6, samples=4, cap=(0, 0))

    # --- land: granite seawall, sidewalk, Ocean Road ---------------------------------------------
    back, far_x = 260.0, 320.0
    aw = PLAZA_X - SEA_EDGE_X
    acx = (PLAZA_X + SEA_EDGE_X) / 2
    b.box((aw, back - SEAWALL_Y, LAND_TOP), (acx, (back + SEAWALL_Y) / 2, LAND_TOP / 2), "Granite")
    b.box((far_x - PLAZA_X, back - PLAZA_BACK_Y, LAND_TOP), ((far_x + PLAZA_X) / 2, (back + PLAZA_BACK_Y) / 2, LAND_TOP / 2), "Granite")
    b.box((far_x - SEA_EDGE_X - 0.2, back - PLAZA_BACK_Y - 0.2, 0.06), ((far_x + SEA_EDGE_X) / 2, (back + PLAZA_BACK_Y) / 2, LAND_TOP + 0.01), "Hill")
    b.box((aw, 2.1, 0.1), (acx, SEAWALL_Y + 1.05, LAND_TOP + 0.03), "Sidewalk")
    b.box((aw, PLAZA_BACK_Y - SEAWALL_Y - 2.1, 0.06), (acx, (PLAZA_BACK_Y + SEAWALL_Y + 2.1) / 2, LAND_TOP + 0.02), "Asphalt")
    x = SEA_EDGE_X + 1.5
    while x < PLAZA_X - 2:
        b.box((1.6, 0.14, 0.02), (x, SEAWALL_Y + 5.0, LAND_TOP + 0.06), "Flower2")
        x += 3.6

    def wall_face(start, end, fixed, along_x, sign):
        """Coping stones and staggered block seams along one face of the wall."""
        p, k = start, 0
        while p < end - 0.01:
            ln = min(1.9, end - p)
            mat = "GraniteLight" if k % 2 == 0 else "Granite"
            if along_x:
                b.box((ln, 0.7, 0.3), (p + ln / 2, fixed - sign * 0.2, LAND_TOP + 0.13), mat)
            else:
                b.box((0.7, ln, 0.3), (fixed - sign * 0.2, p + ln / 2, LAND_TOP + 0.13), mat)
            for row in range(3):
                off = 0.95 if row % 2 else 0.0
                if p + off < end:
                    if along_x:
                        b.box((0.06, 0.05, 0.52), (p + off, fixed + sign * 0.01, 0.3 + row * 0.56), "GraniteDark")
                    else:
                        b.box((0.05, 0.06, 0.52), (fixed + sign * 0.01, p + off, 0.3 + row * 0.56), "GraniteDark")
            k += 1
            p += 1.9
        for row in (1, 2):
            if along_x:
                b.box((end - start, 0.05, 0.05), ((start + end) / 2, fixed + sign * 0.01, row * 0.56 + 0.02), "GraniteDark")
            else:
                b.box((0.05, end - start, 0.05), (fixed + sign * 0.01, (start + end) / 2, row * 0.56 + 0.02), "GraniteDark")

    wall_face(SEA_EDGE_X, PLAZA_X, SEAWALL_Y, True, -1)          # facing the beach
    wall_face(SEAWALL_Y, 80.0, SEA_EDGE_X, False, -1)            # facing the sea
    wall_face(SEAWALL_Y, PLAZA_BACK_Y, PLAZA_X, False, 1)        # step down to the plaza
    wall_face(PLAZA_X, 90.0, PLAZA_BACK_Y, True, -1)             # behind the market
    for lxp in (-1.5, 4.5, 16.0, 22.0):  # old-style street lamps along the walk
        b.loft([((lxp, SEAWALL_Y + 1.7, LAND_TOP), 0.09, 0.09), ((lxp, SEAWALL_Y + 1.7, LAND_TOP + 3.1), 0.06, 0.06)], "LanternBlack", segments=6, samples=1)
        b.sphere(0.3, (lxp, SEAWALL_Y + 1.7, LAND_TOP + 3.35), "LanternGlass", subdiv=2)
        b.cyl(0.2, 0.05, 0.16, (lxp, SEAWALL_Y + 1.7, LAND_TOP + 3.7), "LanternBlack", segments=8)
    empty("VenueSign", (13.5, SEAWALL_Y - 0.12, 0.98))

    # --- The Towers --------------------------------------------------------------------------------
    cx, ty0, ty1 = 10.0, 24.6, 28.6
    tyc, tdepth = (ty0 + ty1) / 2, ty1 - ty0
    base = LAND_TOP
    half_open, spring, top = 2.9, base + 3.3, base + 9.2
    span = 4.3

    def slab(profile_xz, depth, y_centre, mat):
        # profile in (world x offset from cx, world z); prism() extrudes along local X, so rotate it onto Y
        b.prism([(-(px), pz) for px, pz in profile_xz], depth, (cx, y_centre, 0), mat, rot=(0, 0, math.pi / 2))

    for sgn in (-1, 1):
        a, c = sgn * half_open, sgn * span
        slab([(min(a, c), base), (max(a, c), base), (max(a, c), top), (min(a, c), top)], tdepth, tyc, "Granite")
    steps = 14
    for i in range(steps):
        xa = -half_open + 2 * half_open * i / steps
        xb = -half_open + 2 * half_open * (i + 1) / steps
        za = spring + math.sqrt(max(0.0, half_open ** 2 - xa ** 2))
        zb = spring + math.sqrt(max(0.0, half_open ** 2 - xb ** 2))
        slab([(xa, za), (xb, zb), (xb, top), (xa, top)], tdepth, tyc, "Granite")
    for i in range(steps):  # voussoir ring, proud of the wall
        a0 = math.pi * i / steps
        a1 = math.pi * (i + 1) / steps
        r0, r1 = half_open, half_open + 0.62
        slab([(r0 * math.cos(a0), spring + r0 * math.sin(a0)), (r1 * math.cos(a0), spring + r1 * math.sin(a0)),
              (r1 * math.cos(a1), spring + r1 * math.sin(a1)), (r0 * math.cos(a1), spring + r0 * math.sin(a1))],
             tdepth + 0.3, tyc, "GraniteLight" if i % 2 == 0 else "Granite")
    for sgn in (-1, 1):  # impost blocks under the arch ring
        b.box((0.8, tdepth + 0.34, 0.4), (cx + sgn * (half_open + 0.25), tyc, spring - 0.1), "GraniteLight")
    b.box((2 * span + 0.3, tdepth + 0.3, 0.35), (cx, tyc, top - 0.1), "GraniteLight")
    # gallery above the arch with a row of arched windows, then the slate roof and centre dormer
    gal_h = 2.5
    b.box((2 * span, tdepth + 0.1, gal_h), (cx, tyc, top + gal_h / 2), "Shingle")
    for k in range(5):
        wx = cx - 2.8 + k * 1.4
        for yy, sgn in ((ty0 - 0.08, 1), (ty1 + 0.08, -1)):
            b.box((0.95, 0.1, 1.2), (wx, yy, top + 1.0), "Trim")
            b.cyl(0.475, 0.475, 0.1, (wx, yy, top + 1.6), "Trim", rot=(math.pi / 2, 0, 0), segments=14)
            b.box((0.7, 0.14, 1.1), (wx, yy - sgn * 0.01, top + 1.0), "Window")
            b.cyl(0.35, 0.35, 0.14, (wx, yy - sgn * 0.01, top + 1.55), "Window", rot=(math.pi / 2, 0, 0), segments=14)
    roof_z = top + gal_h
    b.prism([(-2.75, 0), (2.75, 0), (0, 2.9)], 2 * span + 0.2, (cx, tyc, roof_z), "SlateRoof")
    b.box((2 * span + 0.4, tdepth + 1.0, 0.16), (cx, tyc, roof_z), "Trim")
    b.box((2.2, 1.9, 1.5), (cx, ty0 + 0.75, roof_z + 0.85), "Shingle")
    b.prism([(-1.35, 0), (1.35, 0), (0, 1.1)], 2.3, (cx, ty0 + 0.75, roof_z + 1.6), "SlateRoofDark", rot=(0, 0, math.pi / 2))
    b.box((1.1, 0.1, 0.9), (cx, ty0 - 0.22, roof_z + 0.9), "Window")
    # the two round towers with conical slate roofs
    tr, th = 2.75, 11.6
    for sgn in (-1, 1):
        tx = cx + sgn * (span + tr - 0.55)
        b.cyl(tr + 0.25, tr + 0.1, 0.8, (tx, tyc, base + 0.4), "GraniteLight", segments=24)
        b.cyl(tr, tr - 0.12, th, (tx, tyc, base + th / 2), "Granite", segments=24)
        for zz in (base + 4.3, base + 8.6):
            b.cyl(tr + 0.02, tr + 0.02, 0.22, (tx, tyc, zz), "GraniteDark", segments=24)
        b.cyl(tr + 0.2, tr + 0.3, 0.6, (tx, tyc, base + th + 0.2), "GraniteLight", segments=24)
        b.cyl(tr + 0.75, 0.0, 5.6, (tx, tyc, base + th + 0.5 + 2.8), "SlateRoof", segments=24)
        b.cyl(tr + 0.8, tr + 0.7, 0.18, (tx, tyc, base + th + 0.55), "SlateRoofDark", segments=24)
        b.sphere(0.24, (tx, tyc, base + th + 6.2), "Bell", subdiv=2)
        b.loft([((tx, tyc, base + th + 6.0), 0.05, 0.05), ((tx, tyc, base + th + 7.4), 0.03, 0.03)], "Bell", segments=5, samples=1)
        for ang in (-150, -120, -90, -60, -30, 30, 90, 150):
            a = math.radians(ang)
            for zz, hh in ((base + 2.6, 1.3), (base + 6.4, 1.5), (base + 10.1, 1.1)):
                r = tr - 0.12 * (zz - base) / th + 0.03
                b.box((0.62, 0.16, hh), (tx + math.cos(a) * r, tyc + math.sin(a) * r, zz), "Window", rot=(0, 0, a + math.pi / 2))
                b.box((0.82, 0.12, 0.16), (tx + math.cos(a) * r, tyc + math.sin(a) * r, zz - hh / 2 - 0.08), "GraniteLight", rot=(0, 0, a + math.pi / 2))
        # a low stone wing beyond each tower
        wx = tx + sgn * (tr + 0.9)
        b.box((2.6, 3.6, 4.4), (wx, tyc + 0.2, base + 2.2), "Granite")
        b.prism([(-2.2, 0), (2.2, 0), (0, 1.9)], 3.1, (wx, tyc + 0.2, base + 4.4), "SlateRoof")
        b.box((0.8, 0.12, 1.3), (wx, tyc - 1.62, base + 2.3), "Window")
    # the road runs through the arch
    b.box((4.6, back - PLAZA_BACK_Y, 0.06), (cx, (back + PLAZA_BACK_Y) / 2, LAND_TOP + 0.03), "Asphalt")
    b.loft([((cx - span - 0.4, ty0 - 0.6, base), 0.07, 0.07), ((cx - span - 0.4, ty0 - 0.6, base + 16.5), 0.04, 0.04)], "Trim", segments=6, samples=1)
    plate(b, [(cx - span - 0.4, ty0 - 0.6, base + 16.3), (cx - span - 0.4, ty0 - 0.6, base + 14.9), (cx - span + 1.9, ty0 - 0.6, base + 15.6)], 0.05, "AwningRed")

    # --- Boon Street Market at the finish ------------------------------------------------------------
    market(b, rng)

    # --- shingle cottages and trees ----------------------------------------------------------------
    cottage(b, 30.5, 32.0, 8.0, 6.0, 4.2, "Shingle", rng)
    cottage(b, 44.0, 34.0, 7.0, 5.6, 3.9, "ShingleBlue", rng)
    cottage(b, 57.5, 31.0, 8.6, 6.2, 4.4, "Trim", rng)
    cottage(b, 72.0, 33.0, 7.2, 5.6, 4.0, "Shingle", rng, porch=False)
    for tx, ty, sc, tall in ((0.5, 38.0, 1.6, False), (-1.0, 50.0, 1.8, True), (20.5, 39.0, 1.7, False), (10.0, 52.0, 1.9, False),
                             (24.5, 30.0, 1.1, False), (37.5, 40.0, 1.6, True), (51.0, 41.0, 1.8, False), (64.5, 38.0, 1.6, True),
                             (80.0, 30.0, 1.6, False), (88.0, 40.0, 1.8, True), (97.0, 28.0, 1.5, False), (30.0, 54.0, 1.9, False),
                             (60.0, 56.0, 2.0, False), (110.0, 36.0, 1.7, False)):
        bushy_tree(b, tx, ty, sc, rng, tall, base=LAND_TOP)
    for tx, ty, sc in ((53.5, 17.0, 1.25), (60.5, 12.5, 1.0), (66.0, 18.5, 1.4)):
        bushy_tree(b, tx, ty, sc, rng, False, base=0.05)
    for hx, hy, r, mat in ((70, 95, 40, "Hill"), (10, 115, 46, "Hill"), (150, 100, 50, "HillFar"), (50, 170, 60, "HillFar"),
                           (230, 120, 60, "HillFar")):
        b.sphere(r, (hx, hy, LAND_TOP - r * 0.16), mat, scale=(1.6, 1.0, 0.34), subdiv=3)

    # --- shoreline rocks at the seawall corner ------------------------------------------------------
    for _ in range(18):
        rx = SEA_EDGE_X - 0.3 - rng.random() * 3.8
        ry = SEAWALL_Y - 0.4 + rng.random() * 10.0
        r = 0.6 + rng.random() * 0.9
        b.sphere(r, (rx, ry, r * 0.25), "Rock" if rng.random() < 0.6 else "RockDark", scale=(1.2, 1.0, 0.75), subdiv=2,
                 bump=0.35, bump_scale=1.1, seed=rng.random() * 40)

    # --- Point Judith Lighthouse on its rocky point --------------------------------------------------
    px, py = -40.0, 50.0
    for _ in range(26):
        a = rng.random() * math.tau
        rr = 0.75 + rng.random() * 0.4
        r = 1.6 + rng.random() * 2.4
        b.sphere(r, (px - 1 + math.cos(a) * 13 * rr, py + math.sin(a) * 7.5 * rr, r * 0.2), "Rock" if rng.random() < 0.55 else "RockDark",
                 scale=(1.25, 1.0, 0.7), subdiv=2, bump=0.35, bump_scale=0.6, seed=rng.random() * 40)
    b.sphere(11.5, (px - 1, py, 0.2), "Hill", scale=(1.15, 0.62, 0.2), subdiv=3)
    lz = 2.2
    b.cyl(2.75, 2.6, 0.7, (px, py, lz + 0.35), "GraniteLight", segments=8)
    b.cyl(2.45, 2.02, 7.0, (px, py, lz + 0.7 + 3.5), "LighthouseWhite", segments=8)
    b.cyl(2.02, 1.62, 6.4, (px, py, lz + 7.7 + 3.2), "LighthouseBrown", segments=8)
    gz = lz + 14.1
    b.cyl(1.9, 2.5, 0.45, (px, py, gz + 0.2), "LanternBlack", segments=8)
    for k in range(8):
        a = k / 8 * math.tau + math.pi / 8
        b.box((0.08, 0.08, 0.95), (px + math.cos(a) * 2.35, py + math.sin(a) * 2.35, gz + 0.9), "LanternBlack")
    b.cyl(2.42, 2.42, 0.08, (px, py, gz + 1.38), "LanternBlack", segments=8)
    b.cyl(1.3, 1.3, 2.1, (px, py, gz + 1.5), "LanternGlass", segments=8)
    for k in range(8):
        a = k / 8 * math.tau + math.pi / 8
        b.box((0.1, 0.1, 2.1), (px + math.cos(a) * 1.3, py + math.sin(a) * 1.3, gz + 1.5), "LanternBlack")
    b.cyl(1.65, 0.0, 1.5, (px, py, gz + 3.3), "LanternBlack", segments=8)
    b.sphere(0.24, (px, py, gz + 4.15), "LanternBlack", subdiv=2)
    for zz in (lz + 3.4, lz + 9.6):
        b.box((0.6, 0.2, 1.1), (px, py - 2.2 + (zz - lz) * 0.062, zz), "Window")
    b.box((6.0, 4.2, 3.0), (px + 6.4, py + 0.6, lz + 1.5), "LighthouseWhite")
    b.prism([(-2.5, 0), (2.5, 0), (0, 1.8)], 6.6, (px + 6.4, py + 0.6, lz + 3.0), "RoofRed")
    for k in range(3):
        b.box((0.9, 0.12, 1.1), (px + 4.5 + k * 1.9, py - 1.52, lz + 1.7), "Window")
    b.box((2.4, 2.2, 2.2), (px - 4.8, py + 0.8, lz + 0.9), "BrickRed")
    b.prism([(-1.4, 0), (1.4, 0), (0, 1.0)], 2.8, (px - 4.8, py + 0.8, lz + 2.0), "SlateRoof")
    # low land running off behind the point, and the far shore across the bay
    for hx, hy, r, mat in ((-84, 80, 30, "Hill"), (-135, 72, 34, "Hill"), (-200, 86, 40, "HillFar"),
                           (-120, 420, 70, "HillFar"), (-300, 440, 90, "HillFar"), (-480, 430, 80, "HillFar")):
        b.sphere(r, (hx, hy, -r * 0.1), mat, scale=(1.9, 0.8, 0.2), subdiv=3)
    for tx, ty, sc in ((-76, 74, 1.6), (-92, 82, 1.9), (-112, 74, 1.7), (-128, 80, 1.8)):
        bushy_tree(b, tx, ty, sc, rng, False, base=2.0)

    # --- on the beach, between the rope fence and the water / seawall ----------------------------------
    umbrella(b, -19.5, 9.6, ("UmbrellaYellow", "Trim"), rng, towel="Teal")
    umbrella(b, -12.8, 10.3, ("UmbrellaRed", "Trim"), rng, towel="UmbrellaBlue")
    umbrella(b, 0.2, 10.6, ("UmbrellaBlue", "UmbrellaYellow"), rng, towel="Flower1")
    umbrella(b, 8.6, 10.2, ("UmbrellaTeal", "Trim"), rng, towel="Flower2")
    umbrella(b, 17.6, 10.6, ("UmbrellaRed", "UmbrellaYellow"), rng, towel="Teal")
    b.sphere(0.34, (2.4, 9.4, 0.34), "AwningRed", subdiv=2)
    b.sphere(0.345, (2.4, 9.4, 0.34), "Trim", scale=(1, 0.38, 1), subdiv=2)
    # surfboards against the seawall
    for k, mat in enumerate(("UmbrellaYellow", "Teal", "AwningRed", "Trim", "UmbrellaBlue")):
        sx = 3.6 + k * 0.95
        b.sphere(1.0, (sx, SEAWALL_Y - 0.55, 1.2), mat, scale=(0.3, 0.055, 1.22), rot=(-0.3, 0, (k - 2) * 0.06), subdiv=3)
        b.box((0.05, 0.02, 2.0), (sx, SEAWALL_Y - 0.62, 1.2), "Trim" if mat != "Trim" else "Teal", rot=(-0.3, 0, (k - 2) * 0.06))
    # lifeguard chair by the water
    gx, gy = -9.2, 11.4
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.loft([((gx + sx * 0.95, gy + sy * 0.95, 0), 0.07, 0.07), ((gx + sx * 0.55, gy + sy * 0.55, 2.3), 0.06, 0.06)],
                   "Trim", segments=4, samples=1, cap=(0, 0))
    for zz, r in ((0.8, 0.84), (1.55, 0.7)):
        for sx, sy, w, d in ((0, -1, 1, 0), (0, 1, 1, 0), (-1, 0, 0, 1), (1, 0, 0, 1)):
            b.box((2 * r * w + 0.1, 2 * r * d + 0.1, 0.1), (gx + sx * r, gy + sy * r, zz), "Trim")
    b.box((1.5, 1.5, 0.12), (gx, gy, 2.33), "Trim")
    b.box((1.3, 0.12, 1.1), (gx, gy + 0.62, 2.9), "Trim")
    for sx in (-1, 1):
        b.box((0.12, 1.3, 0.12), (gx + sx * 0.66, gy, 2.85), "Trim")
    b.loft([((gx - 0.1, gy - 0.72, 2.42), 0.13, 0.13), ((gx + 0.5, gy - 0.72, 2.42), 0.11, 0.11)], "AwningRed", segments=8, samples=1)
    b.loft([((gx + 0.7, gy + 0.7, 2.3), 0.035, 0.035), ((gx + 0.7, gy + 0.7, 4.6), 0.03, 0.03)], "Trim", segments=5, samples=1)
    plate(b, [(gx + 0.7, gy + 0.7, 4.55), (gx + 0.7, gy + 0.7, 3.85), (gx + 1.7, gy + 0.7, 4.2)], 0.04, "Leaf2")
    # lobster traps and buoys
    for row, n in ((0, 3), (1, 2), (2, 1)):
        for k in range(n):
            tx = -1.6 + (k - (n - 1) / 2) * 1.08
            tz = 0.26 + row * 0.5
            b.box((1.0, 0.62, 0.46), (tx, 12.6, tz), "Trap")
            b.box((1.04, 0.66, 0.06), (tx, 12.6, tz + 0.22), "TrapDark")
            b.box((1.04, 0.66, 0.06), (tx, 12.6, tz - 0.22), "TrapDark")
            for sx in (-0.5, 0, 0.5):
                b.box((0.05, 0.66, 0.46), (tx + sx, 12.6, tz), "TrapDark")
    for k, (m1, m2) in enumerate((("BuoyRed", "Trim"), ("BuoyYellow", "BuoyBlue"), ("Trim", "BuoyRed"), ("BuoyBlue", "BuoyYellow"))):
        bx2, by2 = -3.4 + k * 0.52, 11.7 + (k % 2) * 0.35
        b.loft([((bx2, by2, 0.12), 0.16, 0.16), ((bx2 + 0.05, by2, 0.5), 0.19, 0.19), ((bx2 + 0.1, by2, 0.85), 0.07, 0.07)], m1, segments=10, samples=3)
        b.cyl(0.195, 0.195, 0.14, (bx2 + 0.05, by2, 0.48), m2, segments=10)
        b.loft([((bx2 + 0.1, by2, 0.8), 0.03, 0.03), ((bx2 + 0.16, by2, 1.25), 0.03, 0.03)], "Piling", segments=5, samples=1)
    # a dory pulled up on the sand
    dc, drot = boat_hull(b, -16.4, 10.4, 4.0, 1.5, "Teal", heading=2.8, stripe="Trim", height=0.95)
    b.sphere(1.0, (-16.4, 10.4, 0.86), "WoodDark", scale=(1.55, 0.52, 0.06), rot=(0, 0, 2.8), subdiv=2)
    for lxo in (-0.8, 0.5):
        b.box((0.3, 1.1, 0.06), tuple(dc + drot @ Vector((lxo, 0, 0.9))), "WoodLight", rot=(0, 0, 2.8))
    # sandcastle
    scx, scy = 13.0, 9.5
    b.cyl(1.0, 0.85, 0.5, (scx, scy, 0.25), "Sand", segments=14)
    for sx, sy in ((-0.6, -0.6), (0.6, -0.6), (-0.6, 0.6), (0.6, 0.6), (0, 0)):
        h = 1.25 if (sx, sy) == (0, 0) else 0.85
        b.cyl(0.26, 0.22, h, (scx + sx, scy + sy, 0.5 + h / 2), "Sand", segments=10)
        b.cyl(0.28, 0.0, 0.4, (scx + sx, scy + sy, 0.5 + h + 0.2), "Sand", segments=10)
    b.loft([((scx, scy, 2.1), 0.02, 0.02), ((scx, scy, 2.7), 0.02, 0.02)], "Trim", segments=4, samples=1)
    plate(b, [(scx, scy, 2.7), (scx, scy, 2.42), (scx + 0.42, scy, 2.56)], 0.03, "AwningRed")
    # low dunes with beach grass
    for dx, dy, r in ((-22.5, 9.4, 2.2), (-6.0, 8.7, 1.2), (5.2, 8.6, 1.1), (21.0, 8.8, 1.3), (62.0, 9.6, 2.2), (-27.0, 11.0, 2.4)):
        b.sphere(r, (dx, dy, -r * 0.12), "Sand", scale=(1.3, 1.0, 0.32), subdiv=2, bump=0.12, bump_scale=0.8, seed=dx)
        for _ in range(int(r * 5)):
            gx2 = dx + (rng.random() - 0.5) * r * 1.9
            gy2 = dy + (rng.random() - 0.5) * r * 1.3
            for _ in range(5):
                lean = Vector(((rng.random() - 0.5) * 0.5, (rng.random() - 0.5) * 0.5, 0.75 + rng.random() * 0.5))
                b.loft([((gx2, gy2, r * 0.12), 0.035, 0.035), (tuple(Vector((gx2, gy2, r * 0.12)) + lean), 0.006, 0.006)],
                       "DuneGrass" if rng.random() < 0.7 else "Leaf2", segments=4, samples=1, cap=(0, 0))
    # darker, wave-washed sand along the water's edge
    xs = [SEA_EDGE_X - i * 4.0 for i in range(60)][::-1]

    def shore(xv):
        return 13.3 + 0.7 * math.sin(xv * 0.11) + 0.35 * math.sin(xv * 0.29 + 1.0)

    wet_i = b._slot("WetSand")
    for a, c in zip(xs, xs[1:]):
        f = b.bm.faces.new([b.bm.verts.new((a, shore(a) - 2.0, 0.012)), b.bm.verts.new((c, shore(c) - 2.0, 0.012)),
                            b.bm.verts.new((c, shore(c) + 0.6, 0.012)), b.bm.verts.new((a, shore(a) + 0.6, 0.012))])
        f.material_index = wet_i
    b.finish()

    # --- ocean surface, foam line and whitecaps (separate nodes: the app animates / shades them) ------
    o = Builder("Ocean")
    wi = o._slot("Water")
    for a, c in zip(xs, xs[1:]):
        o.bm.faces.new([o.bm.verts.new((a, shore(a), 0.03)), o.bm.verts.new((c, shore(c), 0.03)),
                        o.bm.verts.new((c, 900, 0.03)), o.bm.verts.new((a, 900, 0.03))]).material_index = wi
    o.bm.faces.new([o.bm.verts.new((-900, -200, 0.03)), o.bm.verts.new((xs[0], -200, 0.03)),
                    o.bm.verts.new((xs[0], 900, 0.03)), o.bm.verts.new((-900, 900, 0.03))]).material_index = wi
    o.bm.faces.new([o.bm.verts.new((SEA_EDGE_X, 259, 0.03)), o.bm.verts.new((900, 259, 0.03)),
                    o.bm.verts.new((900, 900, 0.03)), o.bm.verts.new((SEA_EDGE_X, 900, 0.03))]).material_index = wi
    o.finish()

    f = Builder("Foam")
    fi = f._slot("Foam")
    fine = [SEA_EDGE_X - i * 1.0 for i in range(236)][::-1]
    for a, c in zip(fine, fine[1:]):
        wa = 0.38 + 0.2 * math.sin(a * 1.3)
        wc = 0.38 + 0.2 * math.sin(c * 1.3)
        f.bm.faces.new([f.bm.verts.new((a, shore(a) - wa, 0.05)), f.bm.verts.new((c, shore(c) - wc, 0.05)),
                        f.bm.verts.new((c, shore(c) + 0.35, 0.05)), f.bm.verts.new((a, shore(a) + 0.35, 0.05))]).material_index = fi
    f.finish()

    w = Builder("Whitecaps")
    for _ in range(46):
        wx = SEA_EDGE_X - 4 - rng.random() * 170
        wy = 17 + rng.random() ** 1.6 * 150
        ln = 1.5 + rng.random() * 3.5 + wy * 0.02
        w.loft([((wx - ln, wy, 0.04), 0.05, 0.03), ((wx, wy + 0.25, 0.05), 0.2 + wy * 0.002, 0.04), ((wx + ln, wy, 0.04), 0.05, 0.03)],
               "Foam", segments=6, samples=3, ref=(0, 1, 0))
    w.finish()

    # --- boats -----------------------------------------------------------------------------------------
    s = Builder("Boats")
    sailboat(s, -14.0, 44.0, "Trim", 2.9, 1.0)
    sailboat(s, -27.0, 82.0, "HullBlue", 0.35, 1.25)
    sailboat(s, -64.0, 62.0, "HullRed", 0.2, 1.1)
    sailboat(s, -92.0, 120.0, "Trim", 2.6, 1.5)
    # lobster boat with its string of buoys
    lc, lrot = boat_hull(s, -18.0, 27.0, 6.2, 2.2, "Trim", heading=0.4, stripe="Leaf3", height=1.15)
    s.box((2.0, 1.6, 1.5), tuple(lc + lrot @ Vector((0.9, 0, 1.6))), "Trim", rot=(0, 0, 0.4))
    s.box((2.2, 1.8, 0.12), tuple(lc + lrot @ Vector((0.9, 0, 2.4))), "Leaf3", rot=(0, 0, 0.4))
    s.box((1.6, 1.64, 0.55), tuple(lc + lrot @ Vector((1.0, 0, 1.85))), "Window", rot=(0, 0, 0.4))
    for k, mat in enumerate(("BuoyRed", "BuoyYellow", "BuoyBlue", "BuoyRed", "Trim", "BuoyYellow")):
        bx3, by3 = -8.5 - k * 3.1 - rng.random(), 20.5 + rng.random() * 5
        s.sphere(0.3, (bx3, by3, 0.1), mat, subdiv=2)
        s.loft([((bx3, by3, 0.2), 0.035, 0.035), ((bx3 + 0.1, by3, 0.85), 0.03, 0.03)], "Trim", segments=5, samples=1)
    s.finish()

    # the Block Island ferry; origin amidships, bow towards +X, so the app can sail it in
    fb = Builder("Ferry")
    boat_hull(fb, 0.0, 0.0, 30.0, 7.5, "Trim", heading=0.0, stripe="HullBlue", height=2.6)
    fb.box((19.0, 6.4, 2.3), (-0.5, 0, 3.5), "Trim")
    fb.box((13.0, 5.4, 2.0), (-1.5, 0, 5.6), "Trim")
    fb.box((19.4, 6.44, 0.5), (-0.5, 0, 2.7), "HullBlue")
    for k in range(11):
        fb.box((1.0, 6.5, 0.8), (7.6 - k * 1.62, 0, 3.9), "Window")
    for k in range(7):
        fb.box((1.0, 5.5, 0.7), (3.4 - k * 1.62, 0, 5.9), "Window")
    fb.box((4.0, 4.4, 1.5), (6.5, 0, 7.3), "Trim")
    fb.box((0.6, 4.5, 0.6), (8.4, 0, 7.5), "Window")
    fb.cyl(1.1, 0.95, 2.6, (-3.5, 0, 7.8), "HullBlue", segments=14)
    fb.cyl(0.98, 0.96, 0.5, (-3.5, 0, 8.5), "Trim", segments=14)
    fb.loft([((5.5, 0, 8.0), 0.07, 0.07), ((5.5, 0, 11.0), 0.04, 0.04)], "Trim", segments=5, samples=1)
    fb.finish(origin=(0, 0, 0))

    # --- gulls wheeling over the water (origin at the centre of their circle) ---------------------------
    g = Builder("Gulls")
    for k in range(7):
        a = k / 7 * math.tau + rng.random() * 0.5
        r = 9 + rng.random() * 9
        c = Vector((math.cos(a) * r, math.sin(a) * r, (rng.random() - 0.5) * 5))
        tangent = Vector((-math.sin(a), math.cos(a), 0))
        out = Vector((math.cos(a), math.sin(a), 0))
        g.loft([(tuple(c - tangent * 0.35), 0.09, 0.09), (tuple(c + tangent * 0.3), 0.11, 0.1), (tuple(c + tangent * 0.5), 0.04, 0.04)],
               "Trim", segments=6, samples=2)
        for sgn in (-1, 1):
            tip = c + out * (sgn * 1.25) + Vector((0, 0, 0.32)) - tangent * 0.15
            mid = c + out * (sgn * 0.6) + Vector((0, 0, 0.26))
            plate(g, [tuple(c + tangent * 0.22), tuple(mid + tangent * 0.2), tuple(mid - tangent * 0.2), tuple(c - tangent * 0.2)], 0.03, "Trim")
            plate(g, [tuple(mid + tangent * 0.2), tuple(tip), tuple(mid - tangent * 0.2)], 0.03, "GullGrey")
    g.finish(origin=(0, 0, 0))

    # --- clouds (separate so they can drift) -------------------------------------------------------------
    c = Builder("Clouds")
    for cx2, cy2, cz, sc in ((-150, 260, 66, 1.4), (-60, 300, 82, 1.7), (40, 280, 60, 1.3), (130, 320, 78, 1.8), (230, 290, 66, 1.4),
                             (-250, 300, 74, 1.5), (330, 330, 84, 1.6), (0, 220, 96, 1.2)):
        for ox, oz, r in ((0, 0, 9), (9, -1, 7), (-9, -1.5, 6.5), (4, 3.5, 6), (-4, 3, 5.5), (16, -2, 4.5)):
            c.sphere(r * sc, (cx2 + ox * sc, cy2 + rng.random() * 3, cz + oz * sc), "Cloud", scale=(1.25, 0.8, 0.62), subdiv=2)
    c.finish()


# ----------------------------------------------------------------------------- export + preview


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _materials.clear()


def export(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.wm.usd_export(filepath=path, export_animation=False, export_lights=False, export_cameras=False,
                          export_uvmaps=False, export_mesh_colors=False, export_custom_properties=False,
                          convert_world_material=False, triangulate_meshes=True)
    print("EXPORTED", path, os.path.getsize(path))


def render_preview(path, cam_loc, look_at, lens=50, ground=True, resolution=(1280, 720), ground_mat="Hill"):
    scene = bpy.context.scene
    if ground:
        g = Builder("PreviewGround")
        g.box((1800, 1800, 0.02), (0, 0, -0.011), ground_mat)
        g.finish()
    sun_data = bpy.data.lights.new("PreviewSun", "SUN")
    sun_data.energy = 4.0
    sun_data.angle = math.radians(6)
    sun = bpy.data.objects.new("PreviewSun", sun_data)
    scene.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(52), 0, math.radians(-28))
    world = bpy.data.worlds.new("PreviewWorld")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.68, 1.0, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.1
    scene.world = world
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = lens
    cam_data.clip_end = 2000
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = cam_loc
    direction = Vector(look_at) - Vector(cam_loc)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = resolution
    scene.render.filepath = path
    scene.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)
    for o in (sun, cam):
        bpy.data.objects.remove(o)
    if ground:
        bpy.data.objects.remove(bpy.data.objects["PreviewGround"])
    print("RENDERED", path)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else None
    preview_dir = argv[argv.index("--preview") + 1] if "--preview" in argv else None

    reset_scene()
    build_goat()
    if out_dir:
        export(os.path.join(out_dir, "Goat.usdz"))
    if preview_dir:
        render_preview(os.path.join(preview_dir, "goat_side.png"), (0.6, -4.2, 1.3), (0.15, 0, 0.8), lens=60)
        render_preview(os.path.join(preview_dir, "goat_front.png"), (3.4, -2.6, 1.7), (0.3, 0, 0.9), lens=60)

    reset_scene()
    build_coast()
    parked = {"Ferry": (-70, 150, 0), "Gulls": (-22, 38, 17)}  # the app positions these; park them for previews
    if out_dir:
        export(os.path.join(out_dir, "Narragansett.usdz"))
    if preview_dir:
        for name, loc in parked.items():
            bpy.data.objects[name].location = loc
        render_preview(os.path.join(preview_dir, "coast_wide.png"), (12, -30, 9.0), (12, 14, 3.5), lens=22, ground_mat="Sand")
        render_preview(os.path.join(preview_dir, "coast_market.png"), (33, -5, 3.2), (37, 14, 3.6), lens=26, ground_mat="Sand")
        render_preview(os.path.join(preview_dir, "coast_start.png"), (2, -8, 3.5), (-22, 40, 5.0), lens=30, ground_mat="Sand")

main()
