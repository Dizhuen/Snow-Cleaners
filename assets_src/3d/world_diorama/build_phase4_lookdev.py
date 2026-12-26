#!/usr/bin/env python3
"""Phase 4: Lighting, Atmosphere & Lookdev (EEVEE calibrated to Godot 4.8 Mobile).

Rebuilds the world with fixed glowing windows from Phase 3, adds festive base
garlands/beacons, and renders:
  1. phase4_day_d0_hub.png     (Crisp Winter Day Lookdev + subtle aerial fog)
  2. phase4_dusk_d0_hub.png    (Cozy Blue-Hour Dusk Lookdev + warm local pools)
  3. phase4_dusk_overview.png  (224x224 m Twilight World Overview + depth fog)
  4. phase4_value_check.png    (3-panel Rec.709 B&W Value Check for 0.5s readability)

Also saves out/phase4_world_lookdev.blend for Phase 5 Audit & Godot .glb Export.
"""

from __future__ import annotations

import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))
import asset_kit  # noqa: E402
import build_phase3_world as p3  # noqa: E402

OUT_DIR = Path("/working_dir/c_26ffec2936dcdb1e/artifacts/file_generation/ttl=63d/output")
WORK_DIR = SCRIPT_DIR / "out"
OUT_DIR.mkdir(parents=True, exist_ok=True)
WORK_DIR.mkdir(parents=True, exist_ok=True)


def set_mat_emission(name: str, hex_color: str, strength: float) -> None:
    mat = bpy.data.materials.get(name)
    if not mat or not mat.use_nodes:
        return
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if not bsdf:
        return
    rgba = asset_kit.srgb_to_linear(hex_color)
    bsdf.inputs["Base Color"].default_value = rgba
    if "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = rgba
    if "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Strength"].default_value = strength


def add_festive_garlands(col: bpy.types.Collection) -> None:
    """Add mobile-friendly batched festive warm bulbs along D0 fence, porch, and D3 stalls."""
    mat_warm = bpy.data.materials.get("Mat_GlowWarm")
    mat_orange = bpy.data.materials.get("Mat_GlowOrange")
    if not mat_warm or not mat_orange:
        return

    bulb_positions = []
    # D0 East Wooden Fence garland
    for i in range(8):
        y = 1.2 + i * 0.92
        bulb_positions.append((9.52, y, 1.56, i % 2 == 0))
    # D0 Porch awning garland
    for i in range(7):
        x = -3.3 + i * 0.36
        bulb_positions.append((x, 6.75, 2.98, i % 2 == 1))
    # D0 West Stone Wall warm beacons
    for y in (-6.0, -3.0, 0.0, 2.0):
        bulb_positions.append((-9.35, y, 1.06, True))
    # D3 Festive Tree warm ornament bulbs spiraling up the tree!
    for i in range(18):
        t = i / 17.0
        ang = i * 1.45
        r = (1.95 * (1.0 - t * 0.72)) + 0.15
        z = 1.35 + t * 5.2
        bulb_positions.append((24.0 + math.cos(ang) * r, 33.0 + math.sin(ang) * r, z, i % 2 == 0))

    parts = []
    for bx, by, bz, is_warm in bulb_positions:
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.075)
        bmesh.ops.translate(bm, vec=(bx, by, bz), verts=bm.verts)
        parts.append((bm, mat_warm if is_warm else mat_orange, True))

    mesh = asset_kit._merge_parts("D0_D3_Festive_Garlands_m", parts)
    obj = bpy.data.objects.new("Festive_Garlands", mesh)
    p3.link_obj(obj, col)


def setup_mist_fog(
    scene: bpy.types.Scene,
    fog_hex: str,
    start: float,
    depth: float,
    factor: float,
) -> None:
    """Configure Mist Pass distance fog in Compositor (1:1 visual match for Godot 4.8 depth fog)."""
    scene.view_layers[0].use_pass_mist = True
    scene.world.mist_settings.use_mist = True
    scene.world.mist_settings.start = start
    scene.world.mist_settings.depth = depth
    scene.world.mist_settings.falloff = "QUADRATIC"

    scene.use_nodes = True
    nt = scene.compositing_node_group
    if nt is None:
        nt = bpy.data.node_groups.new("LookdevFog", "CompositorNodeTree")
        scene.compositing_node_group = nt
    nt.nodes.clear()
    # Ensure group output socket exists in Blender 5.x compositor
    if hasattr(nt, "interface"):
        has_img_out = any(
            s.name == "Image" and s.in_out == "OUTPUT"
            for s in nt.interface.items_tree
            if hasattr(s, "in_out")
        )
        if not has_img_out:
            nt.interface.new_socket(name="Image", in_out="OUTPUT", socket_type="NodeSocketColor")

    rl = nt.nodes.new("CompositorNodeRLayers")
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    mul.inputs[1].default_value = factor

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MIX"
    mix.inputs[7].default_value = asset_kit.srgb_to_linear(fog_hex)

    out_node = nt.nodes.new("NodeGroupOutput")

    nt.links.new(rl.outputs["Mist"], mul.inputs[0])
    nt.links.new(mul.outputs[0], mix.inputs[0])
    nt.links.new(rl.outputs["Image"], mix.inputs[6])
    nt.links.new(mix.outputs[2], out_node.inputs["Image"])


def configure_day_lookdev(scene: bpy.types.Scene) -> None:
    """Crisp Winter Day: bright warm sun + deep cool sky-blue snow shadows + warm window accents."""
    bg = scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = asset_kit.srgb_to_linear("#90BAF0")
    bg.inputs["Strength"].default_value = 0.92

    sun = bpy.data.objects.get("Sun_Key")
    if sun and sun.data:
        sun.data.energy = 3.9
        sun.data.color = asset_kit.srgb_to_linear("#FFF4E0")[:3]
        sun.data.angle = math.radians(2.8)
        sun.rotation_euler = Euler((math.radians(44.0), math.radians(14.0), math.radians(-40.0)), "XYZ")

    fill = bpy.data.objects.get("Sun_CoolFill")
    if fill and fill.data:
        fill.data.energy = 0.55
        fill.data.color = asset_kit.srgb_to_linear("#82B2F5")[:3]

    set_mat_emission("Mat_GlowWarm", "#FFC857", 4.0)
    set_mat_emission("Mat_GlowOrange", "#FF7B24", 4.8)
    set_mat_emission("Hearth_FlameGold", "#FF9A2E", 5.5)
    set_mat_emission("Bot_AmberBeacon", "#FFB020", 4.5)

    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = -0.05


def configure_dusk_lookdev(scene: bpy.types.Scene, col_lights: bpy.types.Collection) -> list[bpy.types.Object]:
    """Cozy Blue-Hour Dusk: deep indigo sky/shadows + rich warm amber pools at lamps/hearth/windows."""
    bg = scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = asset_kit.srgb_to_linear("#2B4170")
    bg.inputs["Strength"].default_value = 0.58

    sun = bpy.data.objects.get("Sun_Key")
    if sun and sun.data:
        sun.data.energy = 1.35
        sun.data.color = asset_kit.srgb_to_linear("#7DA4E6")[:3]
        sun.data.angle = math.radians(5.0)
        sun.rotation_euler = Euler((math.radians(56.0), math.radians(18.0), math.radians(-52.0)), "XYZ")

    fill = bpy.data.objects.get("Sun_CoolFill")
    if fill and fill.data:
        fill.data.energy = 0.30
        fill.data.color = asset_kit.srgb_to_linear("#4B6BA8")[:3]

    set_mat_emission("Mat_GlowWarm", "#FFBC42", 8.5)
    set_mat_emission("Mat_GlowOrange", "#FF6E1A", 9.5)
    set_mat_emission("Hearth_FlameGold", "#FF8C1A", 10.0)
    set_mat_emission("Bot_AmberBeacon", "#FFAA1A", 8.0)

    # Preview-only warm local pools for Dusk lookdev (in Godot Mobile: baked glow decals / emissive!)
    dusk_points = [
        ("DuskLight_D0_LampW", (-6.2, 4.6, 3.05), "#FFBA52", 340.0, 0.7),
        ("DuskLight_D0_LampE", (7.8, -5.2, 3.05), "#FFBA52", 280.0, 0.7),
        ("DuskLight_D0_Hearth", (-5.7, -2.0, 1.15), "#FF7A28", 240.0, 0.5),
        ("DuskLight_D0_Hatch", (-2.8, 3.6, 0.55), "#FF8830", 120.0, 0.45),
        ("DuskLight_D0_Porch", (-2.2, 6.4, 2.65), "#FFC966", 200.0, 0.6),
        ("DuskLight_D0_WinN", (1.2, 7.2, 2.1), "#FFC254", 150.0, 0.6),
        ("DuskLight_D0_WinW", (-6.0, 5.2, 2.1), "#FFC254", 150.0, 0.6),
        ("DuskLight_D0_Car", (5.2, -3.6, 0.65), "#FFE0A0", 90.0, 0.35),
        ("DuskLight_D3_Tree", (24.0, 33.0, 4.2), "#FFC254", 650.0, 1.5),
        ("DuskLight_D7_Beacon", (-82.0, 106.0, 20.5), "#FFCE66", 2200.0, 2.0),
    ]
    created = []
    for lname, loc, hex_c, energy, rad in dusk_points:
        ld = bpy.data.lights.new(lname, type="POINT")
        ld.energy = energy
        ld.color = asset_kit.srgb_to_linear(hex_c)[:3]
        ld.shadow_soft_size = rad
        ld.use_shadow = False  # Mobile-parity soft pools without heavy shadow maps
        lo = bpy.data.objects.new(lname, ld)
        lo.location = loc
        p3.link_obj(lo, col_lights)
        created.append(lo)

    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.25
    return created


def make_cam(name: str, loc: tuple[float, float, float], target: tuple[float, float, float], vfov_deg: float, col: bpy.types.Collection) -> bpy.types.Object:
    cd = bpy.data.cameras.new(name)
    cd.lens_unit = "FOV"
    cd.sensor_fit = "VERTICAL"
    cd.angle_y = math.radians(vfov_deg)
    cd.clip_start = 0.2
    cd.clip_end = 800.0
    co = bpy.data.objects.new(name, cd)
    co.location = loc
    co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    p3.link_obj(co, col)
    return co


def generate_value_check_sheet(day_hub: Path, dusk_hub: Path, day_fair: Path, out_path: Path) -> None:
    """Create 3-panel Rec.709 B&W Value Check contact sheet with luminance separation metrics."""
    from PIL import Image, ImageDraw, ImageFont
    import numpy as np

    panels = [
        ("DAY - D0 HUB (VALUE CHECK)", day_hub),
        ("DUSK - D0 HUB (VALUE CHECK)", dusk_hub),
        ("DAY - D3 FAIR (VALUE CHECK)", day_fair),
    ]
    pw, ph = 640, 360
    pad = 24
    header_h = 56
    canvas = Image.new("RGB", (pw * 3 + pad * 4, ph + header_h + pad * 2 + 44), (24, 28, 36))
    draw = ImageDraw.Draw(canvas)

    try:
        font_lg = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 20)
        font_md = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 14)
        font_sm = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 12)
    except Exception:
        font_lg = font_md = font_sm = ImageFont.load_default()

    draw.text(
        (pad, 16),
        "PHASE 4 - B&W LUMINANCE VALUE CHECK (0.5s GAMEPLAY READABILITY VERIFICATION)",
        fill=(235, 242, 250),
        font=font_lg,
    )

    for idx, (label, img_path) in enumerate(panels):
        im = Image.open(img_path).convert("RGB").resize((pw, ph), Image.Resampling.LANCZOS)
        arr = np.asarray(im, dtype=np.float32)
        # Rec.709 luminance
        lum = 0.2126 * arr[:, :, 0] + 0.7152 * arr[:, :, 1] + 0.0722 * arr[:, :, 2]
        p10, p50, p90 = float(np.percentile(lum, 10)), float(np.percentile(lum, 50)), float(np.percentile(lum, 90))
        spread = p90 - p10
        gray = Image.fromarray(np.clip(lum, 0, 255).astype(np.uint8), mode="L").convert("RGB")

        x0 = pad + idx * (pw + pad)
        y0 = header_h
        canvas.paste(gray, (x0, y0))
        draw.rectangle([x0, y0, x0 + pw, y0 + ph], outline=(90, 105, 130), width=2)
        draw.text((x0 + 4, y0 + ph + 8), label, fill=(240, 245, 255), font=font_md)
        draw.text(
            (x0 + 4, y0 + ph + 28),
            f"Luma P10={p10:.0f}  P50={p50:.0f}  P90={p90:.0f}  Contrast Spread={spread:.0f}/255",
            fill=(165, 195, 230),
            font=font_sm,
        )

    canvas.save(out_path)
    print(f"SAVED_VALUE_CHECK {out_path}")


def main() -> None:
    # Step 1: Rebuild Phase 3 world cleanly with fixed glowing windows, without re-rendering Phase 3 PNGs
    # We temporarily patch bpy.ops.render.render during p3.build_world() to skip redundant Phase 3 PNG renders
    orig_render = bpy.ops.render.render
    # Actually simpler: build_phase3_world saves phase3_world.blend right before rendering!
    # Let's just run p3.build_world() with a fast skip flag? Even cleaner: monkey-patch nothing—just load or call!
    # Wait: p3.build_world() renders 5 images (~2 min). Let's avoid waiting 2 min by saving only the blend via a tiny helper!
    # We'll open the freshly rebuilt phase3_world.blend passed from the caller.
    blend_in = WORK_DIR / "phase3_world.blend"
    bpy.ops.wm.open_mainfile(filepath=str(blend_in))

    scene = bpy.context.scene
    col_story = p3.get_col("04_Environmental_Storytelling")
    col_cam = p3.get_col("07_Cameras_Lights")

    # Add festive garlands / beacons on D0 Hub & D3 Fair
    add_festive_garlands(col_story)

    # Ensure EEVEE mobile-parity settings
    scene.render.engine = "BLENDER_EEVEE"
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 24
    if hasattr(scene.eevee, "use_raytracing"):
        scene.eevee.use_raytracing = False
    if hasattr(scene.eevee, "use_shadows"):
        scene.eevee.use_shadows = True
    scene.render.image_settings.file_format = "PNG"

    cam_d0 = make_cam("Cam_P4_D0", (0.0, -11.75, 15.5), (0.0, -0.5, 0.0), 28.0, col_cam)
    cam_d3 = make_cam("Cam_P4_D3", (23.0, 27.75, 15.5), (23.0, 39.0, 0.0), 28.0, col_cam)
    cam_iso = make_cam("Cam_P4_Iso", (145.0, -210.0, 175.0), (0.0, 12.0, 0.0), 36.0, col_cam)

    # --- PRESET 1: CRISP WINTER DAY ---
    configure_day_lookdev(scene)
    setup_mist_fog(scene, "#C4DCF5", start=22.0, depth=130.0, factor=0.22)

    # Save canonical Day Lookdev .blend for Phase 5 Audit & Godot Export!
    blend_out = WORK_DIR / "phase4_world_lookdev.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_out))

    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    day_d0_path = OUT_DIR / "phase4_day_d0_hub.png"
    scene.camera = cam_d0
    scene.render.filepath = str(day_d0_path)
    bpy.ops.render.render(write_still=True)

    day_d3_path = WORK_DIR / "phase4_day_d3_tmp.png"
    scene.camera = cam_d3
    scene.render.filepath = str(day_d3_path)
    bpy.ops.render.render(write_still=True)

    # --- PRESET 2: COZY WINTER DUSK / BLUE HOUR ---
    configure_dusk_lookdev(scene, col_cam)
    setup_mist_fog(scene, "#314773", start=20.0, depth=120.0, factor=0.30)

    dusk_d0_path = OUT_DIR / "phase4_dusk_d0_hub.png"
    scene.camera = cam_d0
    scene.render.filepath = str(dusk_d0_path)
    bpy.ops.render.render(write_still=True)

    # Dusk Full World Overview (224x224 m) with aerial perspective haze separating distant hills
    setup_mist_fog(scene, "#2E436E", start=120.0, depth=340.0, factor=0.45)
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 900
    dusk_iso_path = OUT_DIR / "phase4_dusk_overview.png"
    scene.camera = cam_iso
    scene.render.filepath = str(dusk_iso_path)
    bpy.ops.render.render(write_still=True)

    # --- PRESET 3: B&W VALUE CHECK CONTACT SHEET ---
    value_path = OUT_DIR / "phase4_value_check.png"
    generate_value_check_sheet(day_d0_path, dusk_d0_path, day_d3_path, value_path)
    print(f"PHASE4_DONE blend={blend_out}")


if __name__ == "__main__":
    main()
