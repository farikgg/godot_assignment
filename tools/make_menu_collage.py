"""Generate the MainMenu 3-biome triptych collage background (Dungeon | Forest | Castle).

Blends bg_menu.jpg (left), bg_forest.jpg (center), and bg_castle.jpg (right) across
two sleek ~10-degree diagonal feathered transitions so the main menu previews all three
chapters in one cohesive 1920x1080 diorama frame.
"""
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageEnhance

ROOT = Path(__file__).resolve().parent.parent
UI_GEN = ROOT / "assets" / "ui_gen"

W, H = 1920, 1080


def load_fit(name: str) -> np.ndarray:
    img = Image.open(UI_GEN / name).convert("RGB")
    if img.size != (W, H):
        img = img.resize((W, H), Image.Resampling.LANCZOS)
    return np.asarray(img, dtype=np.float32)


def main() -> None:
    dungeon = load_fit("bg_menu.jpg")
    forest = load_fit("bg_forest.jpg")
    castle = load_fit("bg_castle.jpg")

    # Frame each third so its richest landmarks sit cleanly in view:
    # - Left third: Dungeon stone arch, barrel & treasure chests (left of bg_menu.jpg)
    # - Center third: Shift bg_forest.jpg right (+520 px) so the pine grove, camp tent,
    #   archery target & mossy boulders occupy the center band (x = 0.32..0.68).
    # - Right third: Castle battlements, royal banner, tower & ballista (right of bg_castle.jpg)
    forest = np.roll(forest, 520, axis=1)

    y = np.linspace(-0.5, 0.5, H, dtype=np.float32)[:, None]
    x = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]

    # Two sleek parallel diagonal seams leaning ~10 degrees (slope dx/dy = -0.14 across full height)
    slope = -0.14
    seam1 = 0.345 + slope * y
    seam2 = 0.655 + slope * y
    feather = 0.032  # smooth feathered transition width (~61 px)

    def smoothstep(edge0: np.ndarray, edge1: np.ndarray, val: np.ndarray) -> np.ndarray:
        t = np.clip((val - edge0) / (edge1 - edge0), 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)

    w_forest_in = smoothstep(seam1 - feather, seam1 + feather, x)
    w_castle_in = smoothstep(seam2 - feather, seam2 + feather, x)

    w_dungeon = 1.0 - w_forest_in
    w_forest = w_forest_in * (1.0 - w_castle_in)
    w_castle = w_castle_in

    blended = (
        dungeon * w_dungeon[:, :, None]
        + forest * w_forest[:, :, None]
        + castle * w_castle[:, :, None]
    )

    # Subtle dark atmospheric shadow along the two seam lines + gentle bottom-center UI readability shade
    d1 = np.abs(x - seam1)
    d2 = np.abs(x - seam2)
    seam_shade = 1.0 - 0.14 * np.exp(-((d1 / 0.022) ** 2)) - 0.14 * np.exp(-((d2 / 0.022) ** 2))

    # Subtle center-bottom vignette so the NameField & 4 buttons pop cleanly over the forest floor
    ui_dx = (x - 0.5) / 0.34
    ui_dy = (y - 0.24) / 0.32
    ui_shade = 1.0 - 0.22 * np.exp(-(ui_dx * ui_dx + ui_dy * ui_dy))

    # Gentle outer framing vignette
    edge_r = np.sqrt(((x - 0.5) * 1.65) ** 2 + (y * 1.75) ** 2)
    vignette = 1.0 - 0.20 * np.clip((edge_r - 0.65) / 0.65, 0.0, 1.0) ** 2

    out = blended * (seam_shade * ui_shade * vignette)[:, :, None]
    out_img = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), mode="RGB")
    out_img = ImageEnhance.Contrast(out_img).enhance(1.04)
    out_img = ImageEnhance.Color(out_img).enhance(1.05)

    out_path = UI_GEN / "bg_main_triptych.jpg"
    out_img.save(out_path, "JPEG", quality=92, optimize=True)
    print(f"Wrote {out_path} ({out_path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
