#!/usr/bin/env python3
"""Generates Chapter 2 (Forest) and Chapter 3 (Castle) 3D-sculpted UI textures
from the base Dungeon textures in assets/ui_gen/ (button.png, frame_small.png,
frame_large.png), keeping exact pixel sizes, alpha channels, bevels and 9-slice margins.
"""

import colorsys
import os
from PIL import Image


def smoothstep(edge0: float, edge1: float, x: float) -> float:
	t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
	return t * t * (3.0 - 2.0 * t)


def remap_pixel(r: int, g: int, b: int, a: int, chapter: str, is_frame: bool) -> tuple[int, int, int, int]:
	if a == 0:
		return (r, g, b, a)
	h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
	deg = h * 360.0

	# Weight for terracotta/brown trim (warm hue 0..65 or 320..360)
	is_warm = 0.0
	if s > 0.18:
		if deg < 65.0:
			is_warm = smoothstep(65.0, 40.0, deg)
		elif deg > 320.0:
			is_warm = smoothstep(320.0, 345.0, deg)

	# Weight for dark interior fill inside frames (low value slate)
	is_interior = smoothstep(0.36, 0.24, v) if is_frame else 0.0
	is_interior *= (1.0 - is_warm)

	# Remaining weight goes to the stone border / button body
	is_stone = max(0.0, 1.0 - is_warm - is_interior)
	w_sum = is_warm + is_interior + is_stone
	if w_sum > 1e-5:
		is_warm /= w_sum
		is_interior /= w_sum
		is_stone /= w_sum

	if chapter == "forest":
		# Lush emerald-moss stone, warm carved oak/gold trim, deep pine interior
		stone_rgb = colorsys.hsv_to_rgb(138.0 / 360.0, min(1.0, s * 1.05 + 0.06), min(1.0, v * 0.96))
		trim_rgb = colorsys.hsv_to_rgb(33.0 / 360.0, min(1.0, s * 1.10), min(1.0, v * 0.92))
		int_rgb = colorsys.hsv_to_rgb(142.0 / 360.0, min(1.0, s * 0.90 + 0.12), min(1.0, v * 0.88))
	else:
		# Castle: deep royal burgundy-crimson stone, burnished gold trim, dark imperial interior
		stone_rgb = colorsys.hsv_to_rgb(346.0 / 360.0, min(1.0, s * 1.12 + 0.12), min(1.0, v * 0.76))
		trim_rgb = colorsys.hsv_to_rgb(40.0 / 360.0, min(1.0, s * 1.16 + 0.08), min(1.0, v * 1.06))
		int_rgb = colorsys.hsv_to_rgb(285.0 / 360.0, min(1.0, s * 0.85 + 0.08), min(1.0, v * 0.80))

	rr = stone_rgb[0] * is_stone + trim_rgb[0] * is_warm + int_rgb[0] * is_interior
	gg = stone_rgb[1] * is_stone + trim_rgb[1] * is_warm + int_rgb[1] * is_interior
	bb = stone_rgb[2] * is_stone + trim_rgb[2] * is_warm + int_rgb[2] * is_interior
	return (
		max(0, min(255, int(round(rr * 255.0)))),
		max(0, min(255, int(round(gg * 255.0)))),
		max(0, min(255, int(round(bb * 255.0)))),
		a,
	)


def convert_image(src_path: str, dst_path: str, chapter: str, is_frame: bool) -> None:
	im = Image.open(src_path).convert("RGBA")
	px = im.load()
	w, h = im.size
	for y in range(h):
		for x in range(w):
			r, g, b, a = px[x, y]
			px[x, y] = remap_pixel(r, g, b, a, chapter, is_frame)
	im.save(dst_path)
	print(f"Wrote {os.path.basename(dst_path)} ({w}x{h})")


def main() -> None:
	root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
	ui_dir = os.path.join(root, "assets", "ui_gen")
	for chapter in ("forest", "castle"):
		for base_name, is_frame in (("button.png", False), ("frame_small.png", True), ("frame_large.png", True)):
			src = os.path.join(ui_dir, base_name)
			dst = os.path.join(ui_dir, f"{chapter}_{base_name}")
			convert_image(src, dst, chapter, is_frame)


if __name__ == "__main__":
	main()
