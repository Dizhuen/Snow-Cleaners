#!/usr/bin/env python3
"""Render EEVEE Inspection Suite v3 for winter_world (BLENDER_EEVEE, use_raytracing=False).

Cleanly frames ALL 10 districts (D0, D0b, D1, D2, D3, D4, D5, D6, D7, D8) with zero roof occlusion.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))
import build_winter_world as bww  # noqa: E402


def make_persp_cam(name: str, loc: tuple[float, float, float], target: tuple[float, float, float], vfov_deg: float) -> bpy.types.Object:
    cd = bpy.data.cameras.new(name)
    cd.lens_unit = "FOV"
    cd.sensor_fit = "VERTICAL"
    cd.angle_y = math.radians(vfov_deg)
    cd.clip_start = 0.2
    cd.clip_end = 1200.0
    co = bpy.data.objects.new(name, cd)
    co.location = loc
    co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(co)
    return co


def make_ortho_top_cam(name: str, cx: float, cy: float, z: float, ortho_scale: float) -> bpy.types.Object:
    cd = bpy.data.cameras.new(name)
    cd.type = "ORTHO"
    cd.ortho_scale = ortho_scale
    cd.clip_start = 0.5
    cd.clip_end = 800.0
    co = bpy.data.objects.new(name, cd)
    co.location = (cx, cy, z)
    co.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.scene.collection.objects.link(co)
    return co


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    force = "--force" in argv
    pos_args = [a for a in argv if not a.startswith("--")]
    blend_path = Path(pos_args[0]) if len(pos_args) > 0 else SCRIPT_DIR / "winter_world_v3.blend"
    out_dir = Path(pos_args[1]) if len(pos_args) > 1 else SCRIPT_DIR / "renders_v3"
    out_dir.mkdir(parents=True, exist_ok=True)
    tmp_dir = out_dir / "_tmp"
    tmp_dir.mkdir(parents=True, exist_ok=True)

    bpy.ops.wm.open_mainfile(filepath=str(blend_path))
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 4
    if hasattr(scene.eevee, "use_raytracing"):
        scene.eevee.use_raytracing = False
    if hasattr(scene.eevee, "use_shadows"):
        scene.eevee.use_shadows = True
    if hasattr(scene.eevee, "shadow_ray_count"):
        scene.eevee.shadow_ray_count = 1
    if hasattr(scene.eevee, "shadow_step_count"):
        scene.eevee.shadow_step_count = 4
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.image_settings.file_format = "PNG"

    # 1. 8-Azimuth Panoramic Flyaround (4x2)
    scene.render.resolution_x = 640
    scene.render.resolution_y = 360
    pano_manifest = []
    center = (0.0, 10.0, 4.0)
    radius = 215.0
    elev = 148.0
    compass = [
        ("01 South (0 deg)", -90.0),
        ("02 South-East (45 deg)", -45.0),
        ("03 East (90 deg)", 0.0),
        ("04 North-East (135 deg)", 45.0),
        ("05 North (180 deg)", 90.0),
        ("06 North-West (225 deg)", 135.0),
        ("07 West (270 deg)", 180.0),
        ("08 South-West (315 deg)", 225.0),
    ]
    for idx, (label, az_deg) in enumerate(compass):
        pth = tmp_dir / f"pano_{idx:02d}.png"
        pano_manifest.append([label, str(pth)])
        if pth.exists() and not force:
            continue
        rad = math.radians(az_deg)
        cam_loc = (center[0] + math.cos(rad) * radius, center[1] + math.sin(rad) * radius, elev)
        cam = make_persp_cam(f"Cam_Pano_{idx}", cam_loc, center, 34.0)
        scene.camera = cam
        scene.render.filepath = str(pth)
        bpy.ops.render.render(write_still=True)

    # 2. Strict Top-Down Orthographic Urban Map (1024x1024)
    top_path = out_dir / "map_topdown.png"
    if not top_path.exists() or force:
        scene.render.resolution_x = 1024
        scene.render.resolution_y = 1024
        cam_top = make_ortho_top_cam("Cam_TopDown_Ortho", 0.0, 14.0, 260.0, 240.0)
        scene.camera = cam_top
        scene.render.filepath = str(top_path)
        bpy.ops.render.render(write_still=True)

    # 3. ALL 10 Districts 2.5D Game-Camera Sheet (FOV 28 deg, unoccluded hero framing!)
    scene.render.resolution_x = 640
    scene.render.resolution_y = 360
    districts = [
        ("D0 Cozy Hub Courtyard", (0.0, 3.2), (0.0, -23.0, 26.0), 2.2),
        ("D0b Lantern Alley", (33.5, -1.8), (-15.5, -3.5, 18.5), 1.8),
        ("D1 Bakery Row & Corner Turret", (25.5, -23.5), (-19.5, 18.0, 25.5), 3.6),
        ("D2 West Park & Frozen Pond", (-34.5, 11.5), (-6.0, -25.5, 26.5), 1.5),
        ("D3 Town Hall & Winter Fair", (24.0, 43.0), (0.0, -40.5, 36.5), 4.6),
        ("D4 Alpine Chalet Hillside", (77.5, 3.5), (-23.0, -18.0, 24.5), 2.0),
        ("D5 Municipal Snow-Plow Depot", (-20.0, -72.5), (0.0, 30.5, 28.5), 2.4),
        ("D6 Cable Car Ridge", (63.5, 95.5), (-18.5, -23.0, 25.0), 2.0),
        ("D7 Coastal Lighthouse Cape", (-85.5, 110.5), (34.0, -30.0, 28.5), 7.2),
        ("D8 Western Pine Forest Lodge", (-84.5, 18.8), (18.5, -19.5, 21.5), 2.0),
    ]
    dist_manifest = []
    for idx, (label, (tx, ty), (ox, oy, oz), tz_aim) in enumerate(districts):
        pth = tmp_dir / f"dist_{idx:02d}.png"
        dist_manifest.append([label, str(pth)])
        if pth.exists() and not force:
            continue
        tz = bww.terrain_height(tx, ty)
        cam = make_persp_cam(f"Cam_Dist_{idx}", (tx + ox, ty + oy, tz + oz), (tx, ty, tz + tz_aim), 28.0)
        scene.camera = cam
        scene.render.filepath = str(pth)
        bpy.ops.render.render(write_still=True)

    (out_dir / "manifest.json").write_text(
        json.dumps({"tag": blend_path.stem, "pano": pano_manifest, "districts": dist_manifest}, indent=2)
    )
    print(f"EEVEE_SUITE_RENDERED out_dir={out_dir}")


if __name__ == "__main__":
    main()
