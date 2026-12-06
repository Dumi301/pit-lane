"""Generic sportbike for Pit Lane. No brand, no logos.

Run:  blender -b --factory-startup -P art/sportbike.py -- <out.usdz> [preview_dir]
Writes a Y-up USDZ whose top-level prims are named exactly like BikePart:
frame, engine, wheels, fairings. The app lights them up by those names.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(args[0] if args else "Bike.usdz")
PREVIEW = args[1] if len(args) > 1 else None

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ---------- materials (base color / metallic / roughness only: that is what UsdPreviewSurface keeps)
def srgb(c): return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
def mat(name, rgb, metal=0.0, rough=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[srgb(c) for c in rgb], 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    return m

PAINT  = mat("paint",  (0.90, 0.22, 0.16), 0.0, 0.22)   # Theme.red
GLOSS  = mat("gloss",  (0.05, 0.05, 0.06), 0.0, 0.30)   # black plastic
SATIN  = mat("satin",  (0.10, 0.10, 0.11), 0.0, 0.60)
ALU    = mat("alu",    (0.72, 0.73, 0.75), 1.0, 0.32)
STEEL  = mat("steel",  (0.45, 0.46, 0.48), 1.0, 0.40)
CHROME = mat("chrome", (0.86, 0.86, 0.88), 1.0, 0.12)
RUBBER = mat("rubber", (0.03, 0.03, 0.03), 0.0, 0.90)
SMOKE  = mat("smoke",  (0.08, 0.09, 0.10), 0.0, 0.05)   # windscreen
GOLD   = mat("gold",   (0.80, 0.62, 0.25), 1.0, 0.30)   # fork tubes

# ---------- part groups: one empty per BikePart, every mesh parented under it
groups = {}
for n in ("frame", "engine", "wheels", "fairings"):
    e = bpy.data.objects.new(n, None)
    scene.collection.objects.link(e)
    groups[n] = e

def finish(o, part, m, bevel=0.0, smooth=True, sub=0):
    o.parent = groups[part]
    o.data.materials.append(m)
    if bevel:
        bm = o.modifiers.new("bevel", "BEVEL"); bm.width = bevel; bm.segments = 2; bm.limit_method = "ANGLE"
    if sub:
        o.modifiers.new("sub", "SUBSURF").levels = sub
    if smooth:
        for p in o.data.polygons: p.use_smooth = True
    return o

def box(name, part, m, loc, size, rot=(0, 0, 0), bevel=0.01, sub=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object; o.name = name; o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, part, m, bevel=bevel, sub=sub, smooth=bool(sub))

def cyl(name, part, m, loc, r, depth, rot=(0, 0, 0), verts=32, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    o = bpy.context.object; o.name = name
    return finish(o, part, m, bevel=bevel)

def tube(name, part, m, a, b, r, verts=16):
    """Cylinder from point a to point b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=d.length, location=(a + b) / 2)
    o = bpy.context.object; o.name = name
    o.rotation_mode = "QUATERNION"; o.rotation_quaternion = d.to_track_quat("Z", "Y")
    return finish(o, part, m)

def blob(name, part, m, loc, size, sub=2):
    """Soft body panel: a subdivided cube, shaped by scale."""
    return box(name, part, m, loc, size, bevel=0, sub=sub)

def loft(name, part, m, sections, sub=2):
    """Panel lofted through cross-sections: list of (x, z_bottom, z_top, half_width)."""
    me = bpy.data.meshes.new(name); bm = bmesh.new(); rings = []
    for x, z0, z1, hw in sections:
        rings.append([bm.verts.new(v) for v in ((x, -hw, z0), (x, hw, z0), (x, hw, z1), (x, -hw, z1))])
    for r0, r1 in zip(rings, rings[1:]):
        for i in range(4):
            bm.faces.new((r0[i], r0[(i + 1) % 4], r1[(i + 1) % 4], r1[i]))
    bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); scene.collection.objects.link(o)
    return finish(o, part, m, sub=sub)

# ---------- geometry (Blender Z-up, bike faces +X, meters)
R_WHEEL, WB = 0.31, 1.40
REAR, FRONT = Vector((-WB / 2, 0, R_WHEEL)), Vector((WB / 2, 0, R_WHEEL))
HEAD = Vector((0.52, 0, 0.86))          # steering head
PIVOT = Vector((-0.22, 0, 0.42))        # swingarm pivot
Y90 = (math.pi / 2, 0, 0)               # cylinder axis along Y (wheel axles)

# wheels: tire, rim, hub, spokes, discs
for tag, c in (("rear", REAR), ("front", FRONT)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R_WHEEL - 0.055, minor_radius=0.058, major_segments=48, minor_segments=16, location=c, rotation=Y90)
    t = bpy.context.object; t.name = f"tire_{tag}"; t.scale = (1, 1, 1.25 if tag == "rear" else 1.0)
    finish(t, "wheels", RUBBER)
    bpy.ops.mesh.primitive_torus_add(major_radius=R_WHEEL - 0.11, minor_radius=0.018, major_segments=48, minor_segments=8, location=c, rotation=Y90)
    r = bpy.context.object; r.name = f"rim_{tag}"; finish(r, "wheels", SATIN)
    cyl(f"hub_{tag}", "wheels", ALU, c, 0.055, 0.12, rot=Y90)
    for i in range(5):
        a = i * 2 * math.pi / 5
        tip = c + Vector((math.cos(a), 0, math.sin(a))) * (R_WHEEL - 0.12)
        tube(f"spoke_{tag}_{i}", "wheels", SATIN, c, tip, 0.012, verts=8)
    discs = (-0.085, 0.085) if tag == "front" else (0.085,)
    for k, dy in enumerate(discs):
        cyl(f"disc_{tag}_{k}", "wheels", STEEL, c + Vector((0, dy, 0)), 0.115 if tag == "front" else 0.09, 0.006, rot=Y90, verts=40)

# frame: twin spars, swingarm, fork, clip-ons, subframe
for s in (-1, 1):
    y = 0.11 * s
    tube(f"spar_{s}", "frame", ALU, HEAD + Vector((0, y * 0.5, -0.04)), PIVOT + Vector((0.06, y, 0.10)), 0.032)
    tube(f"spar_low_{s}", "frame", ALU, PIVOT + Vector((0.06, y, 0.10)), PIVOT + Vector((0.02, y, -0.02)), 0.032)
    tube(f"swingarm_{s}", "frame", ALU, PIVOT + Vector((0, y, 0)), REAR + Vector((0, y * 0.9, 0)), 0.026)
    tube(f"fork_{s}", "frame", GOLD, HEAD + Vector((0.03, 0.085 * s, 0.10)), FRONT + Vector((0, 0.085 * s, 0)), 0.024)
    tube(f"fork_low_{s}", "frame", SATIN, FRONT + Vector((0.035, 0.085 * s, 0.24)), FRONT + Vector((0, 0.085 * s, 0)), 0.03)
    tube(f"clipon_{s}", "frame", SATIN, HEAD + Vector((0.0, 0.10 * s, 0.10)), HEAD + Vector((-0.12, 0.30 * s, 0.07)), 0.011, verts=8)
    tube(f"subframe_{s}", "frame", SATIN, PIVOT + Vector((0.02, y * 0.8, 0.22)), Vector((-0.78, y * 0.6, 0.80)), 0.014, verts=8)
tube("headstock", "frame", ALU, HEAD + Vector((0.04, 0, 0.12)), HEAD + Vector((-0.03, 0, -0.08)), 0.04)
cyl("pivot_axle", "frame", STEEL, PIVOT, 0.022, 0.30, rot=Y90, verts=16)
box("shock", "frame", GOLD, PIVOT + Vector((0.05, 0, 0.20)), (0.045, 0.045, 0.22), rot=(0, -0.3, 0), bevel=0.01)

# engine: inline-four block, head, cover, headers into an underslung can
box("crankcase", "engine", SATIN, (0.02, 0, 0.36), (0.36, 0.30, 0.20), bevel=0.025)
box("cylinders", "engine", STEEL, (0.10, 0, 0.53), (0.22, 0.28, 0.20), rot=(0, -0.45, 0), bevel=0.02)
box("cam_cover", "engine", GLOSS, (0.17, 0, 0.66), (0.20, 0.27, 0.07), rot=(0, -0.45, 0), bevel=0.02)
cyl("clutch_cover", "engine", ALU, (-0.04, 0.16, 0.36), 0.085, 0.03, rot=Y90, bevel=0.006)
box("radiator", "engine", SATIN, (0.34, 0, 0.56), (0.04, 0.34, 0.24), rot=(0, 0.25, 0), bevel=0.008)
for i, y in enumerate((-0.09, -0.03, 0.03, 0.09)):
    tube(f"header_{i}", "engine", CHROME, (0.27, y, 0.50), (0.30, y * 0.7, 0.22), 0.016, verts=12)
    tube(f"header_run_{i}", "engine", CHROME, (0.30, y * 0.7, 0.22), (0.08, y * 0.4, 0.15), 0.016, verts=12)
tube("link_pipe", "engine", CHROME, (0.08, 0.0, 0.15), (-0.26, 0.17, 0.36), 0.03)
cyl("muffler", "engine", CHROME, (-0.42, 0.17, 0.42), 0.065, 0.36, rot=(0, math.pi / 2 + 0.3, 0), bevel=0.01)

# fairings: tank, seat, tail, nose with screen, side panels, fenders
loft("tank", "fairings", PAINT, [(0.50, 0.76, 0.90, 0.10), (0.30, 0.72, 0.98, 0.17), (0.06, 0.70, 0.94, 0.16), (-0.16, 0.72, 0.82, 0.11)])
loft("seat", "fairings", GLOSS, [(-0.12, 0.76, 0.85, 0.13), (-0.44, 0.78, 0.87, 0.12)])
loft("tail", "fairings", PAINT, [(-0.10, 0.62, 0.79, 0.13), (-0.42, 0.66, 0.83, 0.11), (-0.62, 0.72, 0.93, 0.09), (-0.88, 0.82, 0.95, 0.04)])
loft("nose", "fairings", PAINT, [(0.38, 0.56, 1.00, 0.18), (0.60, 0.64, 0.98, 0.15), (0.80, 0.74, 0.88, 0.08)])
loft("belly", "fairings", PAINT, [(0.46, 0.30, 0.72, 0.19), (0.20, 0.20, 0.54, 0.20), (-0.10, 0.24, 0.42, 0.15)])
loft("screen", "fairings", SMOKE, [(0.50, 0.98, 1.06, 0.12), (0.66, 0.92, 0.99, 0.09)], sub=1)
loft("fender_front", "fairings", PAINT, [(0.52, 0.62, 0.66, 0.06), (0.72, 0.64, 0.68, 0.07), (0.90, 0.52, 0.56, 0.05)])
box("headlight", "fairings", SMOKE, (0.76, 0, 0.82), (0.06, 0.16, 0.05), rot=(0, 0.6, 0), bevel=0.015)

# ---------- export: Y-up USDZ, root prims named after BikePart
bpy.ops.object.select_all(action="SELECT")
bpy.ops.wm.usd_export(
    filepath=OUT, selected_objects_only=False, export_materials=True, export_normals=True,
    export_uvmaps=False, export_animation=False, generate_preview_surface=True,
    convert_orientation=True, export_global_forward_selection="NEGATIVE_Z", export_global_up_selection="Y",
    evaluation_mode="RENDER",
)
print("export:", OUT, os.path.getsize(OUT), "bytes")

# ---------- optional previews for the critique loop
if PREVIEW:
    os.makedirs(PREVIEW, exist_ok=True)
    scene.render.engine = "CYCLES"; scene.cycles.samples = 48; scene.cycles.device = "CPU"
    scene.render.resolution_x, scene.render.resolution_y = 960, 600
    scene.render.film_transparent = False
    w = bpy.data.worlds.new("w"); w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.02, 0.02, 0.025, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = w
    for name, loc, energy in (("key", (2.5, -3, 4), 900), ("fill", (-3, 2.5, 2), 350), ("rim", (-1, 4, 3), 500)):
        L = bpy.data.lights.new(name, "AREA"); L.energy = energy; L.size = 3
        lo = bpy.data.objects.new(name, L); scene.collection.objects.link(lo); lo.location = loc
        lo.rotation_mode = "QUATERNION"; lo.rotation_quaternion = (Vector((0, 0, 0.5)) - Vector(loc)).to_track_quat("-Z", "Y")
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); scene.collection.objects.link(cam); scene.camera = cam
    cam.data.lens = 50
    for view, loc in (("side", (0, -4.2, 0.6)), ("three_quarter", (2.6, -3.0, 1.4)), ("rear", (-3.0, -2.4, 1.2))):
        cam.location = loc
        cam.rotation_mode = "QUATERNION"; cam.rotation_quaternion = (Vector((0, 0, 0.55)) - Vector(loc)).to_track_quat("-Z", "Y")
        scene.render.filepath = os.path.join(PREVIEW, f"{view}.png")
        bpy.ops.render.render(write_still=True)
        print("preview:", scene.render.filepath)
