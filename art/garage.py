"""Workshop renders of the Pit Lane bikes (Cycles), one image per build stage.

Run:  blender -b --factory-startup -P art/garage.py -- <bike> <out_dir> [samples] [res_x] [stages] [mode]
  stages: comma list of 1..6 (default all). 6 = finished bike.
  mode:   render (default) | classify (flat colour per stage, Workbench, seconds)
Models live in art/models, the HDRI in art/hdri (both git-ignored; see art/CREDITS.md).
"""
import bpy, sys, os, math
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
args = sys.argv[sys.argv.index("--") + 1:]
BIKE, OUT = args[0], os.path.abspath(args[1])
SAMPLES = int(args[2]) if len(args) > 2 else 128
RES_X = int(args[3]) if len(args) > 3 else 1600
STAGES = [int(s) for s in args[4].split(",")] if len(args) > 4 and args[4] != "all" else [1, 2, 3, 4, 5, 6]
MODE = args[5] if len(args) > 5 else "render"

# file, real length in metres, extra yaw (deg) so the front wheel points +X
BIKES = {
    "r1":      ("models/r1.glb", 2.055, 0),
    "r6":      ("models/r6.glb", 2.040, 0),
    "v4sp":    ("models/v4sp.glb", 2.110, 0),
    "zx6r":    ("models/zx6r.glb", 2.025, 0),
    "s1000rr": ("models/s1000rr.glb", 2.073, 180),
    "brutale": ("models/brutale.glb", 2.080, 180),
}
STAGE_NAMES = ["Frame", "Engine", "Suspension", "Wheels", "Exhaust", "Bodywork"]   # app's BikePart order
path, length, yaw = BIKES[BIKE]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ---------- bike: import, drop leftovers + paddock stands, lay along +X, real length, wheels on floor
bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, path))
def matnames(o): return " ".join(s.material.name.lower() for s in o.material_slots if s.material)
for o in list(scene.objects):
    if o.type == "MESH" and (o.name.startswith("Icosphere") or "stand" in matnames(o)):
        bpy.data.objects.remove(o)
meshes = [o for o in scene.objects if o.type == "MESH"]
rig = bpy.data.objects.new("bike", None); scene.collection.objects.link(rig)
for o in [o for o in scene.objects if o.parent is None and o is not rig]:
    o.parent = rig

def bbox(objs):
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return (Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)]))

mn, mx = bbox(meshes)
if (mx - mn).y > (mx - mn).x:
    rig.rotation_euler.z = math.radians(90)
rig.rotation_euler.z += math.radians(yaw)
mn, mx = bbox(meshes)
s = length / (mx - mn).x
rig.scale = (s, s, s)
mn, mx = bbox(meshes)
c = (mn + mx) / 2
rig.location -= Vector((c.x, c.y, mn.z))
mn, mx = bbox(meshes)
print("bike dims", tuple(round(v, 3) for v in (mx - mn)))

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
    for st, words in [(v, (k,)) for k, v in OVERRIDE.get(BIKE, {}).items()] + KW:
        if any(w in names for w in words):
            return st
    a, b = bbox([o]); cen, ext = (a + b) / 2, b - a
    big = max(ext)
    for axle in (rear, front):                        # hubs, rims, discs, calipers
        if math.hypot(cen.x - axle.x, cen.z - axle.z) < R + 0.04 and big < 2.2 * R + 0.1 and abs(cen.y) < 0.18:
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

# ---------- workshop: a real auto shop (HDRI) for light + background. The floor under the bike is
# the same HDRI projected from the capture point onto a plane, so the bike stands on the photo's
# own concrete; an AO term gives the contact shadow, a thin glossy layer the reflection.
HDRI = os.path.join(HERE, "hdri/autoshop_01_4k.hdr")
ROT = math.radians(312)          # faces the deep hall with the lifts behind the bike
CAPTURE_H = 1.7                  # guessed tripod height of the HDRI, metres
img = bpy.data.images.load(HDRI)
w = bpy.data.worlds.new("world"); w.use_nodes = True; scene.world = w
nt = w.node_tree
env = nt.nodes.new("ShaderNodeTexEnvironment"); env.image = img
mapn = nt.nodes.new("ShaderNodeMapping"); mapn.inputs["Rotation"].default_value = (0, 0, ROT)
tc = nt.nodes.new("ShaderNodeTexCoord")
nt.links.new(tc.outputs["Generated"], mapn.inputs["Vector"])
nt.links.new(mapn.outputs["Vector"], env.inputs["Vector"])
nt.links.new(env.outputs["Color"], nt.nodes["Background"].inputs["Color"])

fm = bpy.data.materials.new("floor"); fm.use_nodes = True
ft = fm.node_tree; ft.nodes.clear()
geo = ft.nodes.new("ShaderNodeNewGeometry")
sub = ft.nodes.new("ShaderNodeVectorMath"); sub.operation = "SUBTRACT"; sub.inputs[1].default_value = (0, 0, CAPTURE_H)
fmap = ft.nodes.new("ShaderNodeMapping"); fmap.inputs["Rotation"].default_value = (0, 0, ROT)
fenv = ft.nodes.new("ShaderNodeTexEnvironment"); fenv.image = img
ao = ft.nodes.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = 1.0; ao.samples = 16
mul = ft.nodes.new("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"; mul.inputs["Factor"].default_value = 1.0
em = ft.nodes.new("ShaderNodeEmission")
gl = ft.nodes.new("ShaderNodeBsdfGlossy"); gl.inputs["Roughness"].default_value = 0.12
mix = ft.nodes.new("ShaderNodeMixShader"); mix.inputs["Fac"].default_value = 0.12
out = ft.nodes.new("ShaderNodeOutputMaterial")
L = ft.links.new
L(geo.outputs["Position"], sub.inputs[0]); L(sub.outputs[0], fmap.inputs["Vector"]); L(fmap.outputs["Vector"], fenv.inputs["Vector"])
L(fenv.outputs["Color"], mul.inputs[6]); L(ao.outputs["AO"], mul.inputs[7])
L(mul.outputs[2], em.inputs["Color"]); L(em.outputs[0], mix.inputs[1]); L(gl.outputs[0], mix.inputs[2]); L(mix.outputs[0], out.inputs[0])
bpy.ops.mesh.primitive_circle_add(vertices=96, radius=60, fill_type="NGON", location=(0, 0, 0))
floor = bpy.context.object; floor.name = "floor"; floor.data.materials.append(fm)

# ---------- parts still to come: a faint ghost so the bike keeps its shape and nothing floats
gm = bpy.data.materials.new("ghost"); gm.use_nodes = True
gt = gm.node_tree; gt.nodes.clear()
lw = gt.nodes.new("ShaderNodeLayerWeight"); lw.inputs["Blend"].default_value = 0.35
ramp = gt.nodes.new("ShaderNodeMapRange"); ramp.inputs["To Min"].default_value = 0.0; ramp.inputs["To Max"].default_value = 0.3
tr = gt.nodes.new("ShaderNodeBsdfTransparent")
ge = gt.nodes.new("ShaderNodeEmission"); ge.inputs["Color"].default_value = (0.75, 0.85, 1.0, 1); ge.inputs["Strength"].default_value = 0.6
gmix = gt.nodes.new("ShaderNodeMixShader"); gout = gt.nodes.new("ShaderNodeOutputMaterial")
gt.links.new(lw.outputs["Facing"], ramp.inputs["Value"]); gt.links.new(ramp.outputs["Result"], gmix.inputs["Fac"])
gt.links.new(tr.outputs[0], gmix.inputs[1]); gt.links.new(ge.outputs[0], gmix.inputs[2]); gt.links.new(gmix.outputs[0], gout.inputs[0])
original = {o.name: [sl.material for sl in o.material_slots] for o in parts}

def build(st):
    """Parts up to stage st are real; the rest are ghosts that cast no shadow and reflect nowhere."""
    for o in parts:
        ghost = stage[o.name] > st
        for i, sl in enumerate(o.material_slots):
            sl.material = gm if ghost else original[o.name][i]
        if not o.material_slots and ghost:
            o.data.materials.append(gm)
        o.visible_shadow = o.visible_diffuse = o.visible_glossy = o.visible_transmission = not ghost

# ---------- camera: low front three-quarter, shallow depth of field so the shop melts away
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); scene.collection.objects.link(cam); scene.camera = cam
cam.data.lens = 55
cam.location = (3.0, -3.6, 0.95)
target = Vector((0.0, 0, 0.55))
cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.dof.use_dof = True
cam.data.dof.focus_distance = (target - cam.location).length
cam.data.dof.aperture_fstop = 2.8

r = scene.render
r.resolution_x, r.resolution_y = RES_X, int(RES_X * 10 / 16)
os.makedirs(OUT, exist_ok=True)

if MODE == "classify":
    COLORS = [(0.9, 0.1, 0.1, 1), (1, 0.6, 0, 1), (0.1, 0.7, 1, 1), (0.2, 0.9, 0.2, 1), (0.7, 0.2, 0.9, 1), (0.95, 0.95, 0.95, 1)]
    for o in parts: o.color = COLORS[stage[o.name] - 1]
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
scene.view_settings.look = "AgX - Medium High Contrast"
import time
for st in STAGES:
    t0 = time.time()
    build(st)
    r.filepath = os.path.join(OUT, f"{BIKE}_{st}.png")
    bpy.ops.render.render(write_still=True)
    print("render:", r.filepath, f"{time.time() - t0:.0f}s")
