"""Studio renders of the Pit Lane bikes (Cycles), one image per build stage.

Run:  blender -b --factory-startup -P art/garage.py -- <bike> <out_dir> [samples] [res_x] [stages] [mode]
  stages: comma list of 0..40 (default all). 0 = nothing built, 40 = finished bike.
  mode:   render (default) | classify (flat colour per step, Workbench, seconds)
          | export: <out_dir>/<bike>.usdz for the app's live 3D view, one mesh per step (step_00 = stand,
            step_01..step_40), simplified to PL_TRIS triangles, textures at most PL_TEX px (512), Y up.
            Then run art/usdz_clean.py on it (plain 8-bit PNGs; SceneKit aborts on some source formats)
Look (PL_LOOK): ghost = parts to come are see-through in place | xghost = exploded + see-through
  | xreal = exploded with real materials (parts diagram) | next = ghost, but the next step floats out, real. PL_EXPLODE = how far parts float out (m).
No room: the bike stands on a dark floor in the dark, and post.py melts the frame into the app's carbon.
Every bike sits on a rear paddock stand (R1/R6 ship one; the others borrow the R1's).
Models live in art/models (git-ignored; see art/CREDITS.md).
Knobs: PL_KEY (overhead softbox W), PL_RIM (rim strips W), PL_FILL (camera-side fill W), PL_AZ (camera azimuth deg).
"""
import bpy, sys, os, math
from mathutils import Vector, Matrix
from bpy_extras.object_utils import world_to_camera_view

HERE = os.path.dirname(os.path.abspath(__file__))
args = sys.argv[sys.argv.index("--") + 1:]
BIKE, OUT = args[0], os.path.abspath(args[1])
SAMPLES = int(args[2]) if len(args) > 2 else 128
RES_X = int(args[3]) if len(args) > 3 else 1600
STAGES = [int(s) for s in args[4].split(",")] if len(args) > 4 and args[4] != "all" else list(range(41))
MODE = args[5] if len(args) > 5 else "render"
env = lambda k, d: float(os.environ.get(k, d))

# file, real length in metres, extra yaw (deg) so the front wheel points +X
BIKES = {
    "r1":      ("models/r1.glb", 2.055, 0),
    "r6":      ("models/r6.glb", 2.040, 0),
    "v4sp":    ("models/v4sp.glb", 2.110, 0),
    "zx6r":    ("models/zx6r.glb", 2.025, 0),
    "s1000rr": ("models/s1000rr.glb", 2.073, 180),
    "brutale": ("models/brutale.glb", 2.080, 180),
}
STAGE_NAMES = ["Frame", "Engine", "Suspension", "Wheels", "Exhaust", "Bodywork"]   # app's chapter order
STEPS = [6, 8, 6, 8, 4, 8]                            # build steps per chapter, 40 in all
LOOK = os.environ.get("PL_LOOK", "ghost")
EXPLODE = float(os.environ.get("PL_EXPLODE", "0.6"))

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

def matnames(o): return " ".join(s.material.name.lower() for s in o.material_slots if s.material)

def bbox(objs):
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return (Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)]))

def load(bike):
    """Import a bike, lay it along +X at real length, wheels on z=0. Returns (all new objects, body meshes,
    stand meshes, rear axle x). The rear axle sits over the rear tyre's contact patch."""
    path, length, yaw = BIKES[bike]
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, path))
    for o in [o for o in scene.objects if o not in before and o.type == "MESH" and o.name.startswith("Icosphere")]:
        bpy.data.objects.remove(o)
    new = [o for o in scene.objects if o not in before]
    body = [o for o in new if o.type == "MESH" and "stand" not in matnames(o)]
    stands = [o for o in new if o.type == "MESH" and "stand" in matnames(o)]
    rig = bpy.data.objects.new("rig_" + bike, None); scene.collection.objects.link(rig); new.append(rig)
    for o in new:
        if o.parent is None and o is not rig: o.parent = rig
    mn, mx = bbox(body)
    if (mx - mn).y > (mx - mn).x: rig.rotation_euler.z = math.radians(90)
    rig.rotation_euler.z += math.radians(yaw)
    mn, mx = bbox(body)
    s = length / (mx - mn).x
    rig.scale = (s, s, s)
    mn, mx = bbox(body)
    c = (mn + mx) / 2
    rig.location -= Vector((c.x, c.y, mn.z))
    bpy.context.view_layer.update()
    low = [(o.matrix_world @ v.co) for o in body for v in o.data.vertices]
    low = [p for p in low if p.x < -0.45]             # rear third: rear wheel, clear of the side stand (bike centred on x=0)
    zmin = min(p.z for p in low)                      # R1/R6 sit lifted on their stand, so not always 0
    contact = [p.x for p in low if p.z < zmin + 0.02]
    print(bike, "zmin", round(zmin, 3), "contact verts", len(contact))
    return new, body, stands, sum(contact) / len(contact)

new, meshes, stands, axle = load(BIKE)
if not stands:                                     # borrow the R1's paddock stand, slid to this bike's rear axle
    r1new, _, stands, r1axle = load("r1")
    for o in stands:
        mw = o.matrix_world.copy(); o.parent = None
        o.matrix_world = Matrix.Translation((axle - r1axle, 0, 0)) @ mw
    for o in r1new:
        if o not in stands: bpy.data.objects.remove(o)
mn, mx = bbox(meshes)
print("bike dims", tuple(round(v, 3) for v in (mx - mn)), "rear axle", round(axle, 3), "stands", len(stands))

# ---------- split every mesh into loose parts and give each part a build stage (1..6)
bpy.ops.object.select_all(action="DESELECT")
for o in meshes: o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="LOOSE")
bpy.ops.object.mode_set(mode="OBJECT")
parts = [o for o in scene.objects if o.type == "MESH"]

KW = [  # first match wins; checked against material + object names
    (4, ("tyre", "tire", "rim", "brake", "disk", "disc", "wheel", "chain")),
    (5, ("exman", "muffler", "exhaust", "silencer", "akra", "ex_")),
    (6, ("livery", "panel", "glass", "light", "decal", "cockpit", "dash", "dial", "gauge", "mirror",
         "plate", "licen", "seat", "windows", "plastic", "mvls")),
    (2, ("engine",)),
]
R = 0.31                                              # wheel radius, metres
rear, front = Vector((mn.x + R, 0, R)), Vector((mx.x - R, 0, R))

# per-model bodywork whose material names say nothing (found with a per-material highlight grid)
OVERRIDE = {"s1000rr": {"material.002": 6, "material.010": 6, "bmws_sign_1": 6},
            "brutale": {"vehicle_generic_smallspecmap_primary": 6, "material.026": 6}}

def stage_of(o):
    names = matnames(o) + " " + o.name.lower()
    if "stand" in matnames(o):
        return 0
    for st, words in [(v, (k,)) for k, v in OVERRIDE.get(BIKE, {}).items()] + KW:
        if any(w in names for w in words):
            return st
    a, b = bbox([o]); cen, ext = (a + b) / 2, b - a
    big = max(ext)
    for axle_c in (rear, front):                      # hubs, rims, discs, calipers
        if math.hypot(cen.x - axle_c.x, cen.z - axle_c.z) < R + 0.04 and big < 2.2 * R + 0.1 and abs(cen.y) < 0.18:
            return 4
    if cen.z > 0.95 and cen.x > front.x - 0.6:         # screen, mirrors
        return 6
    if big > 0.75:                                     # long spars: frame
        return 1
    if front.x - 0.45 < cen.x and 0.25 < cen.z < 0.95 and abs(cen.y) < 0.2:
        return 3                                       # forks + steering
    if rear.x < cen.x < rear.x + 0.7 and cen.z < 0.55:
        return 3                                       # swingarm + shock
    if rear.x + 0.6 < cen.x < front.x - 0.4 and 0.08 < cen.z < 0.62:
        return 2                                       # engine block
    return 1

stage = {o.name: stage_of(o) for o in parts}
print("stage counts", {n: sum(1 for v in stage.values() if v == i + 1) for i, n in enumerate(STAGE_NAMES)})

# ---------- 40 steps: each chapter splits into spatial clusters (k-means on part centres, weighted by
# size), built core-first. A step moves as one piece, so a caliper keeps its bolts.
import numpy as np
centre = {}
for o in parts:
    a, b = bbox([o]); centre[o.name] = ((a + b) / 2, max((b - a).length, 1e-3))
BIKE_C = Vector((0, 0, 0.55))
step, step_c = {}, {}                                 # part -> step 1..40, step -> centre
first = 1
for g, k in enumerate(STEPS, start=1):
    objs = [o for o in parts if stage[o.name] == g]
    if not objs: first += k; continue
    P = np.array([tuple(centre[o.name][0]) for o in objs]); W = np.array([centre[o.name][1] for o in objs])
    X = P
    if g == 4:                                        # wheels are rings: cluster by axle + radius, not position
        ax = np.array([tuple(rear), tuple(front)])
        near = np.argmin([np.hypot(P[:, 0] - a[0], P[:, 2] - a[2]) for a in ax], axis=0)
        rad = np.hypot(P[:, 0] - ax[near, 0], P[:, 2] - ax[near, 2])
        X = np.stack([near * 5.0, rad, np.abs(P[:, 1])], 1)
    k = min(k, len(objs)); rng = np.random.default_rng(0)
    C = [X[int(W.argmax())]]                          # k-means++ seeded on the biggest part
    for _ in range(1, k):
        d = np.min([((X - c) ** 2).sum(1) for c in C], axis=0) * W
        C.append(X[rng.choice(len(X), p=d / d.sum())])
    C = np.array(C)
    for _ in range(30):
        lab = ((X[:, None] - C[None]) ** 2).sum(-1).argmin(1)
        for j in range(k):
            m = lab == j
            if m.any(): C[j] = (X[m] * W[m, None]).sum(0) / W[m].sum()
    C = np.array([(P[lab == j] * W[lab == j, None]).sum(0) / W[lab == j].sum() if (lab == j).any() else P.mean(0) for j in range(k)])
    gc = (P * W[:, None]).sum(0) / W.sum()
    order = sorted(range(k), key=lambda j: np.linalg.norm(C[j] - gc))    # core first, outer bits last
    for rank, j in enumerate(order):
        step_c[first + rank] = Vector(C[j])
    for o, l in zip(objs, lab):
        step[o.name] = first + order.index(int(l))
    print(STAGE_NAMES[g - 1], "steps", [round(float(W[lab == j].sum() / W.sum()), 2) for j in order])
    first += STEPS[g - 1]
for o in parts:
    step.setdefault(o.name, 0)                        # the stand is always there

# exploded pose: each step floats out from the bike, in the camera's picture plane so nothing hides behind it
VIEW = Vector((math.cos(math.radians(env("PL_AZ", "52"))), -math.sin(math.radians(env("PL_AZ", "52"))), 0))
def offset(n):
    d = step_c[n] - BIKE_C; d -= d.dot(VIEW) * VIEW
    d.z = abs(d.z) + 0.35 * d.length                  # up and out, never into the floor
    return d.normalized() * EXPLODE if d.length > 1e-4 else Vector((0, 0, EXPLODE))
rest = {o.name: o.matrix_world.copy() for o in parts}

if MODE == "export":
    for o in [o for o in scene.objects if o.type != "MESH"]:
        for c in o.children: mw = c.matrix_world.copy(); c.parent = None; c.matrix_world = mw
        bpy.data.objects.remove(o)
    groups = {}
    for o in parts: groups.setdefault(step[o.name], []).append(o)
    for n, objs in sorted(groups.items()):
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs: o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1: bpy.ops.object.join()
        j = bpy.context.view_layer.objects.active
        j.name = j.data.name = f"step_{n:02d}"
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    joined = [o for o in scene.objects if o.type == "MESH"]
    tris = sum(len(p.vertices) - 2 for o in joined for p in o.data.polygons)
    ratio = min(1.0, int(os.environ.get("PL_TRIS", "250000")) / tris)
    for o in joined:
        if ratio < 1:
            m = o.modifiers.new("dec", "DECIMATE"); m.ratio = ratio; m.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="dec")
    after = sum(len(p.vertices) - 2 for o in joined for p in o.data.polygons)
    print("export tris", tris, "->", after, "objects", len(joined))
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, f"{BIKE}.usdz")
    bpy.ops.wm.usd_export(filepath=path, export_materials=True, generate_preview_surface=True,
                          convert_orientation=True, export_global_forward_selection="NEGATIVE_Z",
                          export_global_up_selection="Y", usdz_downscale_size=os.environ.get("PL_TEX", "512"), triangulate_meshes=True,
                          export_cameras=False, export_lights=False, root_prim_path="/bike")
    print("export:", path, os.path.getsize(path) // 1024, "KB")
    sys.exit(0)

# ---------- studio: black world, one dark satin floor, three soft sources. Nothing else.
w = bpy.data.worlds.new("world"); scene.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.0

bpy.ops.mesh.primitive_plane_add(size=60); floor = bpy.context.object; floor.name = "floor"
fm = bpy.data.materials.new("floor"); fm.use_nodes = True; fb = fm.node_tree.nodes["Principled BSDF"]
fb.inputs["Base Color"].default_value = (0.006, 0.006, 0.007, 1); fb.inputs["Roughness"].default_value = 0.45; fb.inputs["Specular IOR Level"].default_value = 0.3
# the floor only exists round the bike: a radial fade into pure black (no diffuse, no reflection)
ft = fm.node_tree; out = ft.nodes["Material Output"]
gtc = ft.nodes.new("ShaderNodeTexCoord"); gmap = ft.nodes.new("ShaderNodeMapping"); gmap.inputs["Scale"].default_value = (1 / 2.8, 1 / 1.7, 1)
grad = ft.nodes.new("ShaderNodeTexGradient"); grad.gradient_type = "SPHERICAL"
black = ft.nodes.new("ShaderNodeBsdfDiffuse"); black.inputs["Color"].default_value = (0, 0, 0, 1)
fmix = ft.nodes.new("ShaderNodeMixShader")
ft.links.new(gtc.outputs["Object"], gmap.inputs["Vector"]); ft.links.new(gmap.outputs["Vector"], grad.inputs["Vector"])
ft.links.new(grad.outputs["Fac"], fmix.inputs["Fac"]); ft.links.new(black.outputs[0], fmix.inputs[1])
ft.links.new(fb.outputs[0], fmix.inputs[2]); ft.links.new(fmix.outputs[0], out.inputs["Surface"])
floor.data.materials.append(fm)

def soft(name, size, loc, energy, at, color=(1.0, 1.0, 1.0)):
    L = bpy.data.objects.new(name, bpy.data.lights.new(name, "AREA")); scene.collection.objects.link(L)
    L.data.shape = "RECTANGLE"; L.data.size, L.data.size_y = size; L.data.energy = energy; L.data.color = color
    L.location = loc; L.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    L.visible_camera = False; return L

# overhead softbox: lights tank, seat and fairing tops and draws one long soft line in the paint
soft("key", (2.6, 1.1), (0.1, -0.5, 2.9), env("PL_KEY", "190"), (0.1, 0, 0.6), (1.0, 0.98, 0.95))
# two tall rim strips behind: trace the silhouette so a black bike still reads on a black page
soft("rim_l", (0.25, 1.4), (-2.4, 1.9, 1.5), env("PL_RIM", "70"), (-0.4, 0, 0.9), (0.85, 0.92, 1.0))
soft("rim_r", (0.25, 1.4), (2.5, 1.7, 1.5), env("PL_RIM", "70"), (0.6, 0, 0.9), (0.85, 0.92, 1.0))
# low camera-side fill so the shadow side keeps its detail
soft("fill", (3.0, 1.8), (3.2, -3.6, 1.1), env("PL_FILL", "24"), (0, 0, 0.5))

# ---------- parts still to come: a faint ghost so the bike keeps its shape and nothing floats
gm = bpy.data.materials.new("ghost"); gm.use_nodes = True
gt = gm.node_tree; gt.nodes.clear()
lw = gt.nodes.new("ShaderNodeLayerWeight"); lw.inputs["Blend"].default_value = 0.35
ramp = gt.nodes.new("ShaderNodeMapRange"); ramp.inputs["To Min"].default_value = 0.0; ramp.inputs["To Max"].default_value = 0.3
tr = gt.nodes.new("ShaderNodeBsdfTransparent")
ge = gt.nodes.new("ShaderNodeEmission"); ge.inputs["Color"].default_value = (0.75, 0.85, 1.0, 1); ge.inputs["Strength"].default_value = 0.35
gmix = gt.nodes.new("ShaderNodeMixShader"); gout = gt.nodes.new("ShaderNodeOutputMaterial")
gt.links.new(lw.outputs["Facing"], ramp.inputs["Value"]); gt.links.new(ramp.outputs["Result"], gmix.inputs["Fac"])
gt.links.new(tr.outputs[0], gmix.inputs[1]); gt.links.new(ge.outputs[0], gmix.inputs[2]); gt.links.new(gmix.outputs[0], gout.inputs[0])
original = {o.name: [sl.material for sl in o.material_slots] for o in parts}

def build(st):
    """Steps up to st are bolted on. The rest are ghosts (cast no shadow, reflect nowhere) and/or float out."""
    for o in parts:
        todo = step[o.name] > st
        nxt = LOOK == "next" and step[o.name] == st + 1   # next: only the part you're earning floats, for real
        o.matrix_world = (Matrix.Translation(offset(step[o.name])) @ rest[o.name]) if todo and (LOOK.startswith("x") or nxt) else rest[o.name]
        ghost = todo and LOOK != "xreal" and not nxt
        for i, sl in enumerate(o.material_slots):
            sl.material = gm if ghost else original[o.name][i]
        if not o.material_slots and ghost:
            o.data.materials.append(gm)
        o.visible_shadow = o.visible_diffuse = o.visible_glossy = o.visible_transmission = not ghost

# ---------- camera: front three-quarter at hip height, auto-framed so bike + stand fill SHARE of the frame
r = scene.render
r.resolution_x, r.resolution_y = RES_X, int(RES_X * 10 / 16)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); scene.collection.objects.link(cam); scene.camera = cam
cam.data.lens = 70                                    # long enough that the bike isn't stretched at the ends
SHARE = 0.84, 0.74                                    # width, height: taste fills ~0.84; height leaves floor for the shadow
AZ, H = math.radians(env("PL_AZ", "52")), 0.95       # azimuth off the bike's nose toward the camera side, height
target = Vector((0, 0, 0.55))
pts = [o.matrix_world @ v.co for o in parts + stands for v in list(o.data.vertices)[::25]]
if LOOK != "ghost":                                   # frame the fully exploded bike too: one camera for all 41 steps
    pts += [Matrix.Translation(offset(step[o.name])) @ o.matrix_world @ v.co
            for o in parts if step[o.name] for v in list(o.data.vertices)[::25]]
def frame(d):
    cam.location = target + Vector((math.cos(AZ) * d, -math.sin(AZ) * d, H - target.z))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()
    uv = [world_to_camera_view(scene, cam, p) for p in pts]
    return min(p.x for p in uv), max(p.x for p in uv), min(p.y for p in uv), max(p.y for p in uv)
lo, hi = 2.0, 20.0
for _ in range(30):                                   # distance where the tighter side just fills SHARE
    d = (lo + hi) / 2; x0, x1, y0, y1 = frame(d)
    if max((x1 - x0) / SHARE[0], (y1 - y0) / SHARE[1]) > 1: lo = d
    else: hi = d
x0, x1, y0, y1 = frame(hi)
cam.data.shift_x = (x0 + x1) / 2 - 0.5                # centre with lens shift: same perspective, no re-aim
cam.data.shift_y = ((y0 + y1) / 2 - 0.53) * r.resolution_y / r.resolution_x   # a touch high: the shadow sits below
cam.data.dof.use_dof = True
cam.data.dof.focus_distance = (target - cam.location).length
cam.data.dof.aperture_fstop = 5.6
print("camera", tuple(round(v, 2) for v in cam.location), "fill", round(x1 - x0, 3), round(y1 - y0, 3))

os.makedirs(OUT, exist_ok=True)

if MODE == "classify":
    import colorsys
    for o in parts: o.color = (*colorsys.hsv_to_rgb((step[o.name] * 0.618) % 1, 0.75, 0.95), 1)
    floor.hide_render = True
    r.engine = "BLENDER_WORKBENCH"
    scene.display.shading.color_type = "OBJECT"
    r.filepath = os.path.join(OUT, f"{BIKE}_classify.png")
    bpy.ops.render.render(write_still=True)
    print("render:", r.filepath)
    sys.exit(0)

r.engine = "CYCLES"; scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES; scene.cycles.use_denoising = True
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Base Contrast"
import time
for st in STAGES:
    t0 = time.time()
    build(st)
    r.filepath = os.path.join(OUT, f"{BIKE}_{st}.png")
    bpy.ops.render.render(write_still=True)
    print("render:", r.filepath, f"{time.time() - t0:.0f}s")
