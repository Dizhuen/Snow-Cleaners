#!/usr/bin/env python3
"""Stitch rendered EEVEE frames into labeled contact sheets (4x2 panorama + 5x2 all-10 districts)."""

import json
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont


def compose_grid(panels: list[list[str]], out_path: Path, title: str, cols: int, rows: int) -> None:
    pw, ph = 560, 315
    pad = 14
    header_h = 44
    label_h = 24
    w = cols * pw + (cols + 1) * pad
    h = header_h + rows * (ph + label_h + pad) + pad
    canvas = Image.new("RGB", (w, h), (22, 26, 34))
    draw = ImageDraw.Draw(canvas)
    try:
        font_title = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 20)
        font_lbl = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 13)
    except Exception:
        font_title = font_lbl = ImageFont.load_default()

    draw.text((pad, 11), title, fill=(238, 244, 252), font=font_title)
    for idx, (lbl, pth) in enumerate(panels):
        r = idx // cols
        c = idx % cols
        x0 = pad + c * (pw + pad)
        y0 = header_h + r * (ph + label_h + pad)
        im = Image.open(pth).convert("RGB").resize((pw, ph), Image.Resampling.LANCZOS)
        canvas.paste(im, (x0, y0))
        draw.rectangle([x0, y0, x0 + pw, y0 + ph], outline=(78, 92, 114), width=2)
        draw.text((x0 + 6, y0 + ph + 4), lbl, fill=(224, 234, 248), font=font_lbl)
    canvas.save(out_path)
    print(f"SAVED_SHEET {out_path}")


def main() -> None:
    out_dir = Path(sys.argv[1])
    manifest = json.loads((out_dir / "manifest.json").read_text())
    tag = manifest["tag"]
    compose_grid(manifest["pano"], out_dir / "sheet_8views_panorama.png", f"WINTER_WORLD 8-VIEW PANORAMA ({tag})", cols=4, rows=2)
    n_d = len(manifest["districts"])
    cols = 5 if n_d == 10 else 4
    compose_grid(manifest["districts"], out_dir / "sheet_districts_gamecam.png", f"WINTER_WORLD ALL {n_d} DISTRICTS 2.5D GAME-CAMERA (FOV 28 deg) - {tag}", cols=cols, rows=2)


if __name__ == "__main__":
    main()
