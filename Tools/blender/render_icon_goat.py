"""Renders the game's goat on a transparent background, for the app icon and Top Shelf art.

    /Applications/Blender.app/Contents/MacOS/Blender -b --python Tools/blender/render_icon_goat.py -- Tools/icons/art

Writes goat_<colour>.png, one per entry in GOATS. Tools/icons/make_icons.py lays them out.
"""
import bpy, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
source = open(os.path.join(HERE, "build_race_assets.py")).read().rstrip()
assert source.endswith("main()"), "build_race_assets.py no longer ends by calling main()"
assets = {"__name__": "icon_goat"}
exec(compile(source[:-len("main()")], "build_race_assets.py", "exec"), assets)

out_dir = sys.argv[sys.argv.index("--") + 1]

# Two moments of a gallop: legs flung out, and legs gathered under the body.
STRETCH = {"LegFL": -52, "ShinFL": 38, "LegFR": -30, "ShinFR": 58, "LegBL": 44, "ShinBL": -30, "LegBR": 26, "ShinBR": -52,
           "Body": -7, "Tail": 18, "Neck": 6}
GATHER = {"LegFL": 26, "ShinFL": 62, "LegFR": 8, "ShinFR": 78, "LegBL": -34, "ShinBL": -14, "LegBR": -18, "ShinBR": -40,
          "Body": 5, "Tail": 30, "Neck": -4}
GOATS = (("orange", "#E8611F", STRETCH), ("cobalt", "#3885E0", GATHER), ("mustard", "#F2CC47", STRETCH), ("tomato", "#E03838", GATHER))


def light(scene, name, energy, angles, color):
    data = bpy.data.lights.new(name, "SUN")
    data.energy, data.color, data.angle = energy, color, math.radians(12)
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    obj.rotation_euler = tuple(math.radians(a) for a in angles)


for tag, blanket, pose in GOATS:
    assets["reset_scene"]()
    assets["build_goat"]()
    for name, degrees in pose.items():
        bpy.data.objects[name].rotation_euler = (0, math.radians(degrees), 0)
    bpy.data.objects["Goat"].location = (0, 0, 0.16)
    mat = bpy.data.materials["Blanket"]
    rgba = (*assets["hex_rgb"](blanket), 1)
    shader = mat.node_tree.nodes.get("Principled BSDF") if mat.use_nodes else None
    if shader:
        shader.inputs["Base Color"].default_value = rgba
    else:
        mat.diffuse_color = rgba

    scene = bpy.context.scene
    light(scene, "Key", 2.3, (50, 0, 30), (1.0, 0.96, 0.88))
    light(scene, "Rim", 1.6, (62, 0, 205), (1.0, 0.74, 0.50))
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.50, 0.55, 0.72, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    scene.world = world
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 70
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (3.3, -5.4, 1.75)
    cam.rotation_euler = (Vector((0.16, 0, 0.92)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.resolution_x = scene.render.resolution_y = 2400
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.render.filepath = os.path.join(out_dir, "goat_%s.png" % tag)
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath)
