#!/usr/bin/env python3
"""Processes AI-generated Forest diorama/frame AND sculpts 3D-clay Forest button &
Castle medieval fortress frame/button (distinct geometry, never recolored bricks!):
- assets/ui_gen/bg_forest.jpg (1920x1080)
- assets/ui_gen/forest_frame_large.png (768x439 RGBA), forest_frame_small.png (384x219 RGBA)
- assets/ui_gen/forest_button.png (640x229 RGBA)
- assets/ui_gen/castle_frame_large.png (768x439 RGBA), castle_frame_small.png (384x219 RGBA)
- assets/ui_gen/castle_button.png (640x229 RGBA)
"""

from collections import deque
import math
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BRAIN_DIR = r"C:\Users\inowa\.gemini\antigravity\brain\ea5b8f45-f92b-4df1-be22-d493154d6371"
RAW_BG = os.path.join(BRAIN_DIR, "bg_forest_fullbleed_1797166377032.jpg")
RAW_FRAME = os.path.join(BRAIN_DIR, "forest_frame_1797166353976.jpg")
OUT_DIR = os.path.join(ROOT, "assets", "ui_gen")


def clamp01(v: float) -> float:
	return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def smoothstep(e0: float, e1: float, x: float) -> float:
	t = clamp01((x - e0) / (e1 - e0))
	return t * t * (3.0 - 2.0 * t)


def sdf_round_rect(px: float, py: float, cx: float, cy: float, hx: float, hy: float, r: float) -> float:
	dx = max(abs(px - cx) - (hx - r), 0.0)
	dy = max(abs(py - cy) - (hy - r), 0.0)
	dx_in = min(max(abs(px - cx) - (hx - r), abs(py - cy) - (hy - r)), 0.0)
	return math.hypot(dx, dy) + dx_in - r


def clay_dome(dist: float, bevel: float, height: float) -> float:
	if dist >= 0.0:
		return 0.0
	u = clamp01(-dist / bevel)
	return height * math.sqrt(max(0.0, 1.0 - (1.0 - u) ** 2))


def render_heightfield_clay(w: int, h: int, eval_cell) -> Image.Image:
	"""Evaluates (alpha, height, r, g, b, metallic) on every pixel and applies smooth 3D clay lighting."""
	heights = [[0.0] * w for _ in range(h)]
	alphas = [[0.0] * w for _ in range(h)]
	colors = [[(0.0, 0.0, 0.0, 0.0)] * w for _ in range(h)]
	for y in range(h):
		for x in range(w):
			a, z, r, g, b, met = eval_cell(x, y)
			alphas[y][x] = a
			heights[y][x] = z
			colors[y][x] = (r, g, b, met)

	img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
	out_px = img.load()
	# Light from top-left-front (matching Blender clay look of button.png / frame_large.png)
	lx, ly, lz = -0.35, -0.58, 0.73
	hx_v, hy_v, hz_v = -0.18, -0.32, 0.93
	for y in range(h):
		ym = max(0, y - 1)
		yp = min(h - 1, y + 1)
		for x in range(w):
			a = alphas[y][x]
			if a <= 0.004:
				continue
			xm = max(0, x - 1)
			xp = min(w - 1, x + 1)
			dzdx = (heights[y][xp] - heights[y][xm]) * 0.5
			dzdy = (heights[yp][x] - heights[ym][x]) * 0.5
			nx, ny, nz = -dzdx, -dzdy, 1.0
			nlen = math.sqrt(nx * nx + ny * ny + nz * nz)
			nx /= nlen
			ny /= nlen
			nz /= nlen
			diff = max(0.0, nx * lx + ny * ly + nz * lz)
			spec = max(0.0, nx * hx_v + ny * hy_v + nz * hz_v)
			r, g, b, met = colors[y][x]
			shininess = 28.0 if met > 0.3 else 14.0
			spec_pow = (spec ** shininess) * (0.45 if met > 0.3 else 0.14)
			light = 0.56 + 0.58 * diff
			rr = clamp01(r * light + spec_pow * (0.9 + 0.2 * r))
			gg = clamp01(g * light + spec_pow * (0.85 + 0.2 * g))
			bb = clamp01(b * light + spec_pow * 0.7)
			out_px[x, y] = (int(rr * 255), int(gg * 255), int(bb * 255), int(clamp01(a) * 255))
	return img


def save_forest_bg() -> None:
	im = Image.open(RAW_BG).convert("RGB")
	w, h = im.size
	target_ratio = 16.0 / 9.0
	cur_ratio = w / h
	if cur_ratio > target_ratio:
		new_w = int(round(h * target_ratio))
		x0 = (w - new_w) // 2
		im = im.crop((x0, 0, x0 + new_w, h))
	elif cur_ratio < target_ratio:
		new_h = int(round(w / target_ratio))
		y0 = (h - new_h) // 2
		im = im.crop((0, y0, w, y0 + new_h))
	im = im.resize((1920, 1080), Image.Resampling.LANCZOS)
	out_path = os.path.join(OUT_DIR, "bg_forest.jpg")
	im.save(out_path, "JPEG", quality=92)
	print("Wrote", out_path, im.size)


def is_magenta_bg(r: int, g: int, b: int) -> bool:
	return min(r, b) - g > 38 and r > 120 and b > 120


def chroma_key_floodfill(src_path: str) -> Image.Image:
	im = Image.open(src_path).convert("RGBA")
	w, h = im.size
	px = im.load()
	visited = bytearray(w * h)
	q = deque()
	for x in range(w):
		for y in (0, h - 1):
			idx = y * w + x
			if not visited[idx] and is_magenta_bg(*px[x, y][:3]):
				visited[idx] = 1
				q.append((x, y))
	for y in range(h):
		for x in (0, w - 1):
			idx = y * w + x
			if not visited[idx] and is_magenta_bg(*px[x, y][:3]):
				visited[idx] = 1
				q.append((x, y))
	while q:
		cx, cy = q.popleft()
		px[cx, cy] = (0, 0, 0, 0)
		for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
			if 0 <= nx < w and 0 <= ny < h:
				idx = ny * w + nx
				if not visited[idx] and is_magenta_bg(*px[nx, ny][:3]):
					visited[idx] = 1
					q.append((nx, ny))
	alpha_copy = im.getchannel("A")
	apx = alpha_copy.load()
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			r, g, b, a = px[x, y]
			if a == 0:
				continue
			if apx[x - 1, y] == 0 or apx[x + 1, y] == 0 or apx[x, y - 1] == 0 or apx[x, y + 1] == 0:
				mag = max(0.0, (min(r, b) - g) / 255.0)
				if mag > 0.04:
					cap = int(min(max(g + 12, 0), 255))
					new_a = int(max(0, min(255, 255 * (1.0 - min(1.0, mag * 2.4)))))
					px[x, y] = (min(r, cap), g, min(b, cap), new_a)
	bbox = im.getbbox()
	return im.crop(bbox) if bbox else im


def build_forest_frames() -> Image.Image:
	keyed = chroma_key_floodfill(RAW_FRAME)
	large = keyed.resize((768, 439), Image.Resampling.LANCZOS)
	small = keyed.resize((384, 219), Image.Resampling.LANCZOS)
	large.save(os.path.join(OUT_DIR, "forest_frame_large.png"))
	small.save(os.path.join(OUT_DIR, "forest_frame_small.png"))
	print("Wrote forest_frame_large.png and forest_frame_small.png")
	return large


def build_forest_button(frame_large: Image.Image) -> None:
	w, h = 640, 229

	def eval_body(x: int, y: int):
		# Sculpted beveled moss-emerald timber slab centered between wooden end-caps
		d = sdf_round_rect(x, y, w * 0.5, h * 0.5, w * 0.5 - 32.0, h * 0.5 - 10.0, 20.0)
		alpha = smoothstep(0.8, -0.8, d)
		z = clay_dome(d, 26.0, 14.0)
		# Crisp subtle carved wood-grain lines (horizontal only, very gentle)
		grain = math.sin(y * 0.25 + math.sin(x * 0.015) * 1.2) * 0.015
		return (alpha, z, 0.24 + grain, 0.54 + grain, 0.34 + grain * 0.5, 0.05)

	img = render_heightfield_clay(w, h, eval_body)

	# Clean vertical rustic oak post with brass-studded leather strap from forest_frame right post
	# Sample interior log segment (x=706..748, y=135..305) — completely free of stray side branches!
	raw_cap = frame_large.crop((706, 135, 748, 305)).resize((46, h - 6), Image.Resampling.LANCZOS)
	cw, ch = raw_cap.size
	cpx = raw_cap.load()
	for y in range(ch):
		for x in range(cw):
			d = sdf_round_rect(x, y, cw * 0.5, ch * 0.5, cw * 0.5 - 1.0, ch * 0.5 - 1.0, 16.0)
			r, g, b, a = cpx[x, y]
			aa = smoothstep(0.8, -0.8, d)
			nx = (x / max(1, cw - 1)) * 2.0 - 1.0
			hl = 1.05 - 0.14 * (nx * nx)
			cpx[x, y] = (
				int(clamp01(r / 255.0 * hl) * 255),
				int(clamp01(g / 255.0 * hl) * 255),
				int(clamp01(b / 255.0 * hl) * 255),
				int(min(a, aa * 255)),
			)
	img.paste(raw_cap, (4, 3), raw_cap)
	cap_r = raw_cap.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
	img.paste(cap_r, (w - 4 - cw, 3), cap_r)
	img.save(os.path.join(OUT_DIR, "forest_button.png"))
	print("Wrote forest_button.png (640x229)")


def build_castle_frame(w: int, h: int, out_name: str) -> None:
	sx = w / 768.0
	sy = h / 439.0
	border = 42.0 * sx
	r_outer = 24.0 * sx
	r_inner = 14.0 * sx
	half_w, half_h = w * 0.5, h * 0.5

	def eval_castle_frame(x: int, y: int):
		d_out = sdf_round_rect(x, y, half_w, half_h, half_w - 4.0 * sx, half_h - 4.0 * sy, r_outer)
		alpha = smoothstep(0.8, -0.8, d_out)
		if alpha <= 0.004:
			return (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)

		d_in = sdf_round_rect(x, y, half_w, half_h, half_w - border, half_h - border, r_inner)
		if d_in < 0.0:
			# Deep dark obsidian-plum matte panel with inner AO drop shadow beneath forged rim
			ao = clamp01(-d_in / (26.0 * sx))
			shadow = 0.62 + 0.38 * ao
			z = 2.0 * ao
			return (1.0, z, 0.125 * shadow, 0.075 * shadow, 0.155 * shadow, 0.0)

		# Gothic iron-slate beveled frame molding (smooth rounded rim, stepped inner crimson trim)
		z_rail = clay_dome(d_out, 16.0 * sx, 16.0 * sx)
		# Inner carved crimson border groove near inner edge
		crimson_w = smoothstep(16.0 * sx, 12.0 * sx, d_in) * smoothstep(2.0 * sx, 5.5 * sx, d_in)
		r = 0.25 * (1.0 - crimson_w) + 0.50 * crimson_w
		g = 0.18 * (1.0 - crimson_w) + 0.15 * crimson_w
		b = 0.31 * (1.0 - crimson_w) + 0.24 * crimson_w
		met = 0.22 * (1.0 - crimson_w) + 0.08 * crimson_w
		z = z_rail - 2.0 * crimson_w * sx

		# Crenelated gothic gold studs / battlements along top & bottom horizontal rail centers
		if (y < border * 0.95 or y > h - border * 0.95) and x > border * 1.4 and x < w - border * 1.4:
			# Repeating gilded fortress rivets
			step_x = 128.0 * sx
			local_x = ((x - half_w) % step_x) - step_x * 0.5
			local_y = (y - border * 0.45) if y < half_h else (y - (h - border * 0.45))
			rd = math.hypot(local_x, local_y) - 6.5 * sx
			stud = smoothstep(1.2 * sx, -0.8 * sx, rd)
			if stud > 0.01:
				z += clay_dome(rd, 6.5 * sx, 6.5 * sx) * stud
				r = r * (1.0 - stud) + 0.90 * stud
				g = g * (1.0 - stud) + 0.68 * stud
				b = b * (1.0 - stud) + 0.24 * stud
				met = met * (1.0 - stud) + 0.60 * stud

		# Ornate sculpted golden corner heraldic shield brackets at all 4 corners
		cx = border * 0.72 if x < half_w else w - border * 0.72
		cy = border * 0.72 if y < half_h else h - border * 0.72
		d_shield = sdf_round_rect(x, y, cx, cy, 32.0 * sx, 32.0 * sx, 12.0 * sx)
		shield = smoothstep(1.0 * sx, -1.0 * sx, d_shield)
		if shield > 0.01:
			z_sh = z_rail + clay_dome(d_shield, 14.0 * sx, 12.0 * sx)
			z = z * (1.0 - shield) + z_sh * shield
			# Diamond crimson jewel inlay inside corner gold bracket
			d_gem = (abs(x - cx) + abs(y - cy)) / 1.414 - 13.0 * sx
			gem = smoothstep(1.0 * sx, -1.0 * sx, d_gem)
			sr = 0.90 * (1.0 - gem) + 0.56 * gem
			sg = 0.67 * (1.0 - gem) + 0.14 * gem
			sb = 0.23 * (1.0 - gem) + 0.25 * gem
			sm = 0.58 * (1.0 - gem) + 0.15 * gem
			z = z + clay_dome(d_gem, 8.0 * sx, 5.0 * sx) * gem
			r = r * (1.0 - shield) + sr * shield
			g = g * (1.0 - shield) + sg * shield
			b = b * (1.0 - shield) + sb * shield
			met = met * (1.0 - shield) + sm * shield

		return (alpha, z, r, g, b, met)

	img = render_heightfield_clay(w, h, eval_castle_frame)
	img.save(os.path.join(OUT_DIR, out_name))
	print(f"Wrote {out_name} ({w}x{h})")


def build_castle_button() -> None:
	w, h = 640, 229

	def eval_castle_btn(x: int, y: int):
		# Rounded sculpted crimson royal steel body with thin burnished-gold border trim + sculpted gold clasps
		d_body = sdf_round_rect(x, y, w * 0.5, h * 0.5, w * 0.5 - 30.0, h * 0.5 - 10.0, 20.0)
		alpha = smoothstep(0.8, -0.8, d_body)
		z = clay_dome(d_body, 28.0, 15.0)
		# Subtle dark iron outer bevel rim turning crimson inside
		gold_trim = smoothstep(14.0, 10.0, -d_body) * smoothstep(3.0, 7.0, -d_body)
		r = 0.44 * (1.0 - gold_trim) + 0.88 * gold_trim
		g = 0.14 * (1.0 - gold_trim) + 0.66 * gold_trim
		b = 0.23 * (1.0 - gold_trim) + 0.22 * gold_trim
		met = 0.12 * (1.0 - gold_trim) + 0.55 * gold_trim
		z += 2.0 * gold_trim

		# Ornate burnished gold end-caps on left & right (width ~46, height ~223)
		for cx in (26.0, w - 26.0):
			d_cap = sdf_round_rect(x, y, cx, h * 0.5, 23.0, h * 0.5 - 3.0, 16.0)
			cap = smoothstep(0.8, -0.8, d_cap)
			if cap > 0.01:
				alpha = max(alpha, cap)
				z_cap = clay_dome(d_cap, 18.0, 22.0)
				# Crimson heraldic inset bar down middle of gold clasp + 3 gold sphere rivets
				d_in = sdf_round_rect(x, y, cx, h * 0.5, 11.0, h * 0.5 - 24.0, 6.0)
				inset = smoothstep(0.8, -0.8, d_in)
				cr = 0.90 * (1.0 - inset) + 0.40 * inset
				cg = 0.67 * (1.0 - inset) + 0.12 * inset
				cb = 0.23 * (1.0 - inset) + 0.21 * inset
				cm = 0.60 * (1.0 - inset) + 0.15 * inset
				zc = z_cap - 2.5 * inset
				for ry in (46.0, h * 0.5, h - 46.0):
					dr = math.hypot(x - cx, y - ry) - 7.0
					rv = smoothstep(0.8, -0.8, dr)
					if rv > 0.01:
						zc = zc * (1.0 - rv) + (z_cap + clay_dome(dr, 7.0, 7.5)) * rv
						cr = cr * (1.0 - rv) + 0.95 * rv
						cg = cg * (1.0 - rv) + 0.74 * rv
						cb = cb * (1.0 - rv) + 0.28 * rv
						cm = 0.68
				r = r * (1.0 - cap) + cr * cap
				g = g * (1.0 - cap) + cg * cap
				b = b * (1.0 - cap) + cb * cap
				met = met * (1.0 - cap) + cm * cap
				z = z * (1.0 - cap) + zc * cap

		return (alpha, z, r, g, b, met)

	img = render_heightfield_clay(w, h, eval_castle_btn)
	img.save(os.path.join(OUT_DIR, "castle_button.png"))
	print("Wrote castle_button.png (640x229)")


def main() -> None:
	save_forest_bg()
	large = build_forest_frames()
	build_forest_button(large)
	build_castle_frame(768, 439, "castle_frame_large.png")
	build_castle_frame(384, 219, "castle_frame_small.png")
	build_castle_button()


if __name__ == "__main__":
	main()
