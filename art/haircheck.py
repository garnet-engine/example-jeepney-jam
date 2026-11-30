"""Looks at the hairstyles: EEVEE sheets of each style's scalp cap and hair
cards on the base person and on random people (face fields and body sliders
blended from the morph targets the way the game does).

Cards get an alpha-hashed material over `hair_strands.png` shaded roughly as
the game's hair shader does (root darkening, per-strand brightness, a highlight
along the strands); the cap and skin are flat colours or read the atlas.

    blender -b --python art/haircheck.py
    JJ_HAIR_OUT=dir            where the sheets go (default /tmp/jj_hair)
    JJ_HAIR_STYLES=short,long  styles to show (default all)
    JJ_HAIR_SEX=male|female    one sex (default both)
    JJ_HAIR_GLB=dir            read people_<sex>.glb/.png/people.json from dir
                               (default: build the pieces from the sources, base person only)
    JJ_HAIR_RANDOM=2           random people per style (GLB mode)
    JJ_HAIR_STRANDS=png        the strand texture (default assets/characters/hair_strands.png)
    JJ_HAIR_COLOR=r,g,b        linear hair colour
    JJ_HAIR_HAT=hat_cap        also put this piece on (GLB mode)
    JJ_HAIR_VIEWS=0:5,35:5     yaw:pitch views of the head rows
    JJ_HAIR_ONLY=cards+skin    draw only these kinds (cards, hair, skin, white, dark, accent)
    JJ_HAIR_NOALPHA=1          cards without their alpha test (to see the strips)

GLB mode adds a gameplay-distance row (the whole person about 170 px tall,
shown at 2x) and shades the cap from the people atlas.
"""
import json
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402
import bpy  # noqa: E402

import bl  # noqa: E402

ASSETS = os.path.normpath(os.path.join(HERE, "..", "assets", "characters"))
OUT = os.environ.get("JJ_HAIR_OUT", "/tmp/jj_hair")
STRANDS = os.environ.get("JJ_HAIR_STRANDS", os.path.join(ASSETS, "hair_strands.png"))
COLOR = tuple(float(x) for x in os.environ.get("JJ_HAIR_COLOR", "0.13,0.075,0.04").split(","))
ATLAS = None          # the people atlas (GLB mode): the cap reads its strand relief and occlusion
SKIN = (0.5, 0.3, 0.2)
ALL = ["short", "buzz", "spiky", "messy", "high_tight", "bald", "long", "bun", "bob", "ponytail", "styled", "dreads"]


# --- Materials --------------------------------------------------------------------------

def flat(name, col, rough=0.6):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    return m


def cap_material(col, name="hair_cap_preview"):
    """The scalp cap as the person shader sees it: hair colour x occlusion (G),
    bump-mapped from the relief (R, 0.5 + h / 6 mm)."""
    if ATLAS is None:
        return flat(name + "_flat", col, 0.5)
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(ATLAS, check_existing=True)
    img.colorspace_settings.name = "Non-Color"
    tex.image = img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex.outputs["Color"], sep.inputs["Color"])
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    mul.inputs["A"].default_value = (col[0] * 0.95, col[1] * 0.95, col[2] * 0.95, 1)
    comb = nt.nodes.new("ShaderNodeCombineColor")
    for ch in ("Red", "Green", "Blue"):
        nt.links.new(sep.outputs["Green"], comb.inputs[ch])
    nt.links.new(comb.outputs["Color"], mul.inputs["B"])
    nt.links.new(mul.outputs["Result"], bsdf.inputs["Base Color"])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Distance"].default_value = 0.006
    nt.links.new(sep.outputs["Red"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.5
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def card_material(col):
    """Alpha-hashed strands: albedo x (0.7 + 0.6 G), roots darker (R), an
    anisotropic highlight along v."""
    m = bpy.data.materials.get("hair_card_preview") or bpy.data.materials.new("hair_card_preview")
    m.use_nodes = True
    try:
        m.surface_render_method = "DITHERED"
    except AttributeError:
        m.blend_method = "HASHED"
    m.use_backface_culling = False
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(STRANDS, check_existing=True)
    img.colorspace_settings.name = "Non-Color"
    img.alpha_mode = "STRAIGHT"
    tex.image = img
    tex.interpolation = "Cubic"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex.outputs["Color"], sep.inputs["Color"])
    # brightness = 0.7 + 0.6 G
    g = nt.nodes.new("ShaderNodeMath")
    g.operation = "MULTIPLY_ADD"
    g.inputs[1].default_value = 0.6
    g.inputs[2].default_value = 0.7
    nt.links.new(sep.outputs["Green"], g.inputs[0])
    # root darkening: mix(0.55, 1, smoothstep(0, 0.35, R))
    rr = nt.nodes.new("ShaderNodeMapRange")
    rr.interpolation_type = "SMOOTHSTEP"
    rr.inputs["From Min"].default_value = 0.0
    rr.inputs["From Max"].default_value = 0.35
    rr.inputs["To Min"].default_value = 0.55
    rr.inputs["To Max"].default_value = 1.0
    nt.links.new(sep.outputs["Red"], rr.inputs["Value"])
    k = nt.nodes.new("ShaderNodeMath")
    k.operation = "MULTIPLY"
    nt.links.new(g.outputs[0], k.inputs[0])
    nt.links.new(rr.outputs["Result"], k.inputs[1])
    col_n = nt.nodes.new("ShaderNodeMix")
    col_n.data_type = "RGBA"
    col_n.blend_type = "MULTIPLY"
    col_n.inputs["Factor"].default_value = 1.0
    col_n.inputs["A"].default_value = (*col, 1)
    comb = nt.nodes.new("ShaderNodeCombineColor")
    for ch in ("Red", "Green", "Blue"):
        nt.links.new(k.outputs[0], comb.inputs[ch])
    nt.links.new(comb.outputs["Color"], col_n.inputs["B"])
    nt.links.new(col_n.outputs["Result"], bsdf.inputs["Base Color"])
    # Alpha test at 0.5, as the game does up close.
    a = nt.nodes.new("ShaderNodeMath")
    a.operation = "GREATER_THAN"
    a.inputs[1].default_value = 0.5
    nt.links.new(tex.outputs["Alpha"], a.inputs[0])
    if not os.environ.get("JJ_HAIR_NOALPHA"):
        nt.links.new(a.outputs[0], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.38
    try:
        tan = nt.nodes.new("ShaderNodeTangent")
        tan.direction_type = "UV_MAP"
        tan.uv_map = "UVMap"
        nt.links.new(tan.outputs["Tangent"], bsdf.inputs["Tangent"])
        bsdf.inputs["Anisotropic"].default_value = 0.85
        bsdf.inputs["Anisotropic Rotation"].default_value = 0.25
    except (KeyError, TypeError):
        pass
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def obj(name, P, N, T, UV=None, mat=None):
    ob = bl.mesh_object(name, P, [list(map(int, t)) for t in T])
    me = ob.data
    me.polygons.foreach_set("use_smooth", np.ones(len(T), bool))
    if UV is not None:
        uv = me.uv_layers.new(name="UVMap")
        loops = np.zeros(len(me.loops), np.int64)
        me.loops.foreach_get("vertex_index", loops)
        uv.data.foreach_set("uv", np.stack([UV[loops, 0], 1 - UV[loops, 1]], 1).ravel())
    me.normals_split_custom_set_from_vertices([tuple(n) for n in bl.to_blender(N)])
    if mat is not None:
        me.materials.append(mat)
    me.update()
    return ob


# --- Rendering ------------------------------------------------------------------------------

def render(path, names, center, ortho, views, size=(420, 480)):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = size
    try:
        scene.eevee.taa_render_samples = 48
    except AttributeError:
        pass
    world = scene.world or bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.6, 0.64, 0.7, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
    for ob in scene.objects:
        if ob.type == "MESH":
            ob.hide_render = ob.name not in names
    if "sun" not in bpy.data.objects:
        sun = bpy.data.lights.new("sun", "SUN")
        sun.energy = 3.2
        sun.angle = math.radians(3)
        sob = bpy.data.objects.new("sun", sun)
        sob.rotation_euler = (math.radians(40), 0, math.radians(25))
        scene.collection.objects.link(sob)
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    from mathutils import Vector
    paths = []
    for i, (yaw, pitch) in enumerate(views):
        a, p = math.radians(yaw), math.radians(pitch)
        c = np.array(center, float)
        eye = c + np.array([math.sin(a) * math.cos(p), math.sin(p), math.cos(a) * math.cos(p)]) * 3.0
        cam.location = tuple(bl.to_blender([eye])[0])
        cam.rotation_euler = Vector(bl.to_blender([c - eye])[0]).to_track_quat("-Z", "Y").to_euler()
        out = path.replace(".png", f"_{i}.png")
        scene.render.filepath = out
        bpy.ops.render.render(write_still=True)
        paths.append(out)
    bl.combine(paths, path)
    bpy.data.objects.remove(cam)


VIEWS = tuple(tuple(map(float, v.split(":"))) for v in os.environ["JJ_HAIR_VIEWS"].split(",")) if os.environ.get("JJ_HAIR_VIEWS") else ((0, 5), (35, 5), (90, 0), (180, 5), (-140, 20))


def sheet(tag, people, head):
    """people: [(label, [(name, P, N, T, UV, kind)])]; one row per person, stacked."""
    import peoplecheck as PC
    rows = []
    for j, (label, pieces) in enumerate(people):
        for ob in list(bpy.data.objects):
            if ob.type == "MESH":
                bpy.data.objects.remove(ob)
        names = []
        for name, P, N, T, UV, kind in pieces:
            if os.environ.get("JJ_HAIR_ONLY") and kind not in os.environ["JJ_HAIR_ONLY"].split("+"):
                continue
            if kind == "cards":
                mat = card_material(COLOR)
            elif kind == "hair":
                mat = cap_material(COLOR)
            elif kind == "skin":
                mat = cap_material(SKIN, "skin_atlas_preview")
            elif kind == "white":
                mat = flat("white_flat", (0.8, 0.8, 0.78), 0.3)
            elif kind == "accent":
                mat = flat("accent_flat", (0.2, 0.5, 0.35), 0.6)
            else:
                mat = flat("dark_flat", (0.03, 0.03, 0.03), 0.4)
            ob = obj(name, P, N, T, UV, mat)
            names.append(ob.name)
        hc = head(label)
        p = os.path.join(OUT, f"_{tag}_{j}.png")
        render(p, names, hc + np.array([0, -0.02, 0]), 0.42, VIEWS)
        rows.append(p)
        # A close-up, three-quarter from above.
        p2 = os.path.join(OUT, f"_{tag}_{j}c.png")
        render(p2, names, hc + np.array([0, 0.04, 0]), 0.24, ((30, 12), (150, 25)), size=(520, 520))
        rows.append(p2)
        allP = np.vstack([pc[1] for pc in pieces])
        if allP[:, 1].min() < 0.3:
            # Gameplay distance: the whole person about 170 px tall, shown 2x.
            H = allP[:, 1].max()
            p3 = os.path.join(OUT, f"_{tag}_{j}g.png")
            render(p3, names, np.array([0.0, H / 2, 0.0]), H * 1.15, ((0, 4), (35, 8), (120, 8), (180, 4)),
                   size=(110, 196))
            upscale(p3, 2)
            rows.append(p3)
    PC.stack(rows, os.path.join(OUT, f"{tag}.png"))


def upscale(path, k):
    im = bpy.data.images.load(path)
    w, h = im.size
    px = np.zeros(w * h * 4, np.float32)
    im.pixels.foreach_get(px)
    bpy.data.images.remove(im)
    px = px.reshape(h, w, 4).repeat(k, 0).repeat(k, 1)
    img = bpy.data.images.new("up", w * k, h * k, alpha=True)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


# --- Sources: from the build ------------------------------------------------------------------

def dev_people(female, styles):
    """Base person: skin, eyes and each style's pieces evaluated from the sources."""
    os.environ.setdefault("JJ_PEOPLE_CACHE", "/tmp/jj_people_cache")
    import people as PP
    import personbase as PB
    import meshkit as MK
    import bodymesh as BM
    import headmesh as HM
    import outfits
    BM.template()
    HM.template()
    dist, fields, base_s, base_f, specs = PP.target_specs(female)
    skin = PB.Skin()
    res = PP.run_jobs([(female, base_s, base_f, True)], None)
    base = PB.assemble(skin, res[0], None, "base")
    ctx = MK.Ctx(skin, base)
    S = base.S
    upper = [f for f in skin.faces if min(S[v][1] for v in f) > ctx.hc[1] - 0.6]
    T = PP.triangulate_corners(upper, [None] * len(upper), S)[0]
    eyes = PP.EyesPart(base)
    Pe = eyes.eval(base)
    Te = PP.triangulate_corners(eyes.faces, [None] * len(eyes.faces), Pe)[0]
    common = [("skin", S, base.N, T, None, "skin"), ("eyes", Pe, eyes.normals(base, Pe), Te, None, "dark")]
    out = {}
    for s in styles:
        import time
        t0 = time.time()
        parts = outfits.hair(ctx, s)
        pieces = list(common)
        for p in parts:
            P = p.eval(base)
            N = p.normals(base, P) if hasattr(p, "normals") else PB.mesh_normals(P, p.faces)
            if hasattr(p, "uv_gl"):
                T2 = PP.triangulate_corners(p.faces, [None] * len(p.faces), P)[0]
                pieces.append((p.name, P, N, T2, p.uv_gl, "cards"))
                print(f"{s}: {p.name} {len(T2)} triangles")
            else:
                for mat in sorted(set(p.mats)):
                    fs = [f for f, m in zip(p.faces, p.mats) if m == mat]
                    T2 = PP.triangulate_corners(fs, [None] * len(fs), P)[0]
                    pieces.append((p.name + mat, P, N, T2, None, "hair" if mat == "hair" else "accent"))
        print(f"{s}: built in {time.time() - t0:.1f}s")
        out[s] = pieces
    return out, ctx.hc


def glb_people(female, styles, src, n_random):
    import peoplecheck as PC
    tag = "female" if female else "male"
    meta = json.load(open(os.path.join(src, "people.json")))[tag]
    glb = PC.Glb(os.path.join(src, f"people_{tag}.glb"))
    nodes, names = glb.meshes()
    rng = random.Random(7 + female)
    people = [("base", {}, {})]
    for i in range(n_random):
        face, body = PC.sample_person(rng, meta, female, extreme=(i % 2 == 1))
        people.append((f"rand{i}", face, body))
    piv0 = np.asarray(meta["pivots"]["head"])
    hat = os.environ.get("JJ_HAIR_HAT")
    out = {}
    heads = {}
    for s in styles:
        rows = []
        for label, face, body in people:
            w = PC.weights_for(meta, face, body) if face else {}
            piv = piv0 + sum(v * np.asarray(meta["pivot_deltas"][n]["head"]) for n, v in w.items()) if w else piv0
            heads[label] = piv + np.array([0, 0.19, 0])
            chosen = ["hair_" + s] + ([hat] if hat else [])
            shown = PC.resolve(nodes.keys(), chosen)
            pieces = []
            for k in shown:
                if k.startswith("body~") and not k.startswith(("body~,", "body~hair", "body~hat")) and k != "body~":
                    pass
                for mat, P, N, UV, T in PC.blend(nodes[k], names, w):
                    kind = {"hair_card": "cards", "hair": "hair", "skin": "skin", "lips": "skin", "accent": "accent",
                            "eyes_white": "white"}.get(mat, "dark")
                    if k.startswith("hat_"):
                        kind = "accent"
                    pieces.append((k + mat, P, N, T, UV, kind))
            rows.append((label, pieces))
        out[s] = rows
    return out, heads


def main():
    os.makedirs(OUT, exist_ok=True)
    styles = [s for s in os.environ.get("JJ_HAIR_STYLES", ",".join(ALL)).split(",") if s]
    sexes = [os.environ["JJ_HAIR_SEX"]] if os.environ.get("JJ_HAIR_SEX") else ["male", "female"]
    src = os.environ.get("JJ_HAIR_GLB")
    global ATLAS
    for sex in sexes:
        female = sex == "female"
        bl.reset()
        if src:
            ATLAS = os.path.join(src, f"people_{sex}.png")
            per, heads = glb_people(female, styles, src, int(os.environ.get("JJ_HAIR_RANDOM", "2")))
            for s in styles:
                sheet(f"{sex}_{s}", per[s], lambda label: heads[label])
        else:
            per, hc = dev_people(female, styles)
            for s in styles:
                sheet(f"{sex}_{s}_dev", [("base", per[s])], lambda label: hc + np.array([0, 0.0, 0]))


if __name__ == "__main__":
    main()
