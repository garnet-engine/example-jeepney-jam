"""Blender plumbing: meshes from numpy, decimation, materials, rigging, export and previews.

Game frame (x left, y up, z forward) maps to Blender as (x, -z, y); the glTF
exporter's +Y-up conversion maps it straight back.
"""
import math
import bpy
import numpy as np

PREVIEW = {
    "skin": (0.66, 0.42, 0.28), "hair": (0.05, 0.04, 0.035), "shirt": (0.9, 0.25, 0.3), "shirt2": (0.95, 0.85, 0.3),
    "pants": (0.15, 0.2, 0.4), "shoes": (0.15, 0.4, 0.95), "accent": (0.2, 0.75, 0.5), "eyes_white": (0.97, 0.97, 0.95),
    "eyes_dark": (0.04, 0.03, 0.03), "mouth": (0.18, 0.05, 0.06), "lips": (0.55, 0.27, 0.22), "iris": (0.16, 0.08, 0.04),
}


def to_blender(P):
    P = np.asarray(P, float)
    return np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1)


def from_blender(P):
    P = np.asarray(P, float)
    return np.stack([P[:, 0], P[:, 2], -P[:, 1]], 1)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        col = PREVIEW.get(name)
        if col is None and name.startswith("fixed_"):
            h = name.split("_")[1]
            col = tuple(((int(h[i:i + 2], 16) / 255.0) ** 2.2) for i in (0, 2, 4))
        col = col or (0.8, 0.8, 0.8)
        m.diffuse_color = (*col, 1)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (*col, 1)
            bsdf.inputs["Roughness"].default_value = 0.8
    return m


def mesh_object(name, verts, faces, link=True):
    me = bpy.data.meshes.new(name)
    V = to_blender(verts)
    faces = [list(map(int, f)) for f in faces]
    me.from_pydata(V.tolist(), [], faces)
    me.validate(clean_customdata=False)
    me.update()
    ob = bpy.data.objects.new(name, me)
    if link:
        bpy.context.scene.collection.objects.link(ob)
    return ob


def decimate(verts, faces, target_tris):
    """Collapse-decimate a mesh to about `target_tris` triangles in gentle stages (extreme single
    ratios make Blender collapse whole regions); returns game-frame verts and triangles."""
    V = np.asarray(verts, float)
    F = [list(map(int, f)) for f in faces]
    tris = sum(len(f) - 2 for f in F)
    while True:
        ob = mesh_object("_dec", V, F)
        if target_tris and tris > target_tris:
            mod = ob.modifiers.new("dec", "DECIMATE")
            mod.ratio = max(target_tris / tris, 0.2)
            mod.use_collapse_triangulate = True
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        me.calc_loop_triangles()
        Vb = np.zeros(len(me.vertices) * 3)
        me.vertices.foreach_get("co", Vb)
        T = np.zeros(len(me.loop_triangles) * 3, dtype=np.int64)
        me.loop_triangles.foreach_get("vertices", T)
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)
        V, T = from_blender(Vb.reshape(-1, 3)), T.reshape(-1, 3)
        F = T.tolist()
        if not target_tris or len(T) <= target_tris * 1.05 or len(T) >= tris * 0.97:
            return V, T
        tris = len(T)


def armature(pivots, bones, parent):
    arm = bpy.data.armatures.new("rig")
    ob = bpy.data.objects.new("rig", arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    eb = {}
    tails = {
        "pelvis": (0, 0.08, 0), "torso": (0, 0.3, 0), "head": (0, 0.25, 0),
    }
    for name in bones:
        b = arm.edit_bones.new(name)
        h = np.asarray(pivots[name], float)
        t = h + np.asarray(tails.get(name, (0, -0.2, 0)), float)
        b.head = tuple(to_blender([h])[0])
        b.tail = tuple(to_blender([t])[0])
        if parent[name]:
            b.parent = eb[parent[name]]
        b.use_deform = True
        eb[name] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def rigged_piece(name, verts, tris, mats, weights, rig, bones, smooth=True, normals=None):
    """A final mesh object: per-face materials, UVs, vertex groups and an armature modifier."""
    ob = mesh_object(name, verts, tris)
    me = ob.data
    names = sorted(set(mats))
    for n in names:
        me.materials.append(material(n))
    idx = np.array([names.index(m) for m in mats], dtype=np.int32)
    me.polygons.foreach_set("material_index", idx)
    me.polygons.foreach_set("use_smooth", np.full(len(me.polygons), smooth, dtype=bool))
    # Box-projected UVs drive the toon shader's wear atlas lookups.
    P = np.asarray(verts, float)
    uv = me.uv_layers.new(name="UVMap")
    loops = np.zeros(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", loops)
    q = P[loops]
    coords = np.stack([(q[:, 0] + q[:, 2]) * 1.5 + 0.5, q[:, 1] * 1.5], 1)
    uv.data.foreach_set("uv", coords.ravel())
    for j, bone in enumerate(bones):
        vg = ob.vertex_groups.new(name=bone)
        nz = np.nonzero(weights[:, j] > 0)[0]
        for w in np.unique(np.round(weights[nz, j], 4)):
            ids = nz[np.round(weights[nz, j], 4) == w]
            vg.add(ids.tolist(), float(w), "REPLACE")
    me.update()
    if normals is not None and np.isfinite(normals).any():
        # Sculpted parts carry normals from their distance field; others keep Blender's.
        vn = np.zeros(len(me.vertices) * 3)
        me.vertices.foreach_get("normal", vn)
        vn = vn.reshape(-1, 3)
        N = to_blender(np.nan_to_num(normals))
        bad = ~np.isfinite(normals).all(1)
        N[bad] = vn[bad]
        me.normals_split_custom_set_from_vertices([tuple(n) for n in N])
    mod = ob.modifiers.new("rig", "ARMATURE")
    mod.object = rig
    ob.parent = rig
    me.update()
    return ob


def export(path):
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=False, export_yup=True, export_apply=False,
        export_texcoords=True, export_normals=True, export_materials="EXPORT", export_skins=True,
        export_animations=False, export_morph=False, export_def_bones=True, export_extras=False,
        export_image_format="NONE",
    )


def preview(path, objects, views=((0, 0), (40, 0), (90, 0)), size=(1400, 900), center=(0, 0.85, 0), dist=3.2,
            ortho=2.0, lens=None):
    """Workbench render of the listed objects from several yaw angles side by side."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_object_outline = True
    scene.display.shading.show_cavity = False
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("w") if not scene.world else scene.world
    scene.world = world
    world.color = (0.75, 0.78, 0.8)
    for ob in scene.objects:
        if ob.type == "MESH":
            ob.hide_render = ob.name not in objects
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO" if lens is None else "PERSP"
    if lens is None:
        cam_data.ortho_scale = ortho
    else:
        cam_data.lens = lens
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    paths = []
    for i, (yaw, pitch) in enumerate(views):
        a, p = math.radians(yaw), math.radians(pitch)
        c = np.array(center, float)
        eye = c + np.array([math.sin(a) * math.cos(p), math.sin(p), math.cos(a) * math.cos(p)]) * dist
        cam.location = tuple(to_blender([eye])[0])
        d = to_blender([c - eye])[0]
        from mathutils import Vector
        cam.rotation_euler = Vector(d).to_track_quat("-Z", "Y").to_euler()
        out = path.replace(".png", f"_{i}.png")
        scene.render.filepath = out
        bpy.ops.render.render(write_still=True)
        paths.append(out)
    bpy.data.objects.remove(cam)
    combine(paths, path)
    return path


def combine(paths, out):
    """Pastes renders side by side into one PNG."""
    imgs = []
    for p in paths:
        im = bpy.data.images.load(p)
        w, h = im.size
        px = np.zeros(w * h * 4, dtype=np.float32)
        im.pixels.foreach_get(px)
        imgs.append(px.reshape(h, w, 4))
        bpy.data.images.remove(im)
    sheet = np.concatenate(imgs, axis=1)
    h, w = sheet.shape[:2]
    img = bpy.data.images.new("sheet", w, h, alpha=True)
    img.pixels.foreach_set(sheet.ravel())
    img.filepath_raw = out
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    import os
    for p in paths:
        os.remove(p)
