#!/usr/bin/env python3
"""Procedural audio generator for Dungeon Delver (44.1 kHz, 16-bit mono WAV).
Generates 5 seamless looping music tracks (Menu, Dungeon, Forest, Castle, Boss)
and multi-layered filtered/formant/modal SFX & 3-variant randomizer sets.
Standard library only; 100% own work.
"""

import math
import os
import random
import struct
import wave

SR = 44100
TAU = 2.0 * math.pi


class Biquad:
	"""2nd-order RBJ biquad filter (lp, hp, bp) with per-sample coefficient updates."""

	def __init__(self, mode: str = "lp", freq: float = 1000.0, q: float = 0.707) -> None:
		self.z1 = 0.0
		self.z2 = 0.0
		self.b0 = 1.0
		self.b1 = 0.0
		self.b2 = 0.0
		self.a1 = 0.0
		self.a2 = 0.0
		self.set_params(mode, freq, q)

	def set_params(self, mode: str, freq: float, q: float = 0.707) -> None:
		f = max(20.0, min(SR * 0.45, freq))
		qv = max(0.25, q)
		w0 = TAU * f / SR
		cos_w0 = math.cos(w0)
		alpha = math.sin(w0) / (2.0 * qv)
		a0 = 1.0 + alpha
		if mode == "lp":
			b0 = (1.0 - cos_w0) * 0.5
			b1 = 1.0 - cos_w0
			b2 = b0
		elif mode == "hp":
			b0 = (1.0 + cos_w0) * 0.5
			b1 = -(1.0 + cos_w0)
			b2 = b0
		else:  # "bp" (constant skirt/0 dB peak gain)
			b0 = alpha
			b1 = 0.0
			b2 = -alpha
		self.b0 = b0 / a0
		self.b1 = b1 / a0
		self.b2 = b2 / a0
		self.a1 = (-2.0 * cos_w0) / a0
		self.a2 = (1.0 - alpha) / a0

	def process(self, x: float) -> float:
		y = self.b0 * x + self.z1
		self.z1 = self.b1 * x - self.a1 * y + self.z2
		self.z2 = self.b2 * x - self.a2 * y
		return y


def soft_clip(x: float, drive: float = 1.8) -> float:
	if drive <= 0.01:
		return max(-1.0, min(1.0, x))
	return math.tanh(x * drive) / math.tanh(drive)


def add_room_tail(samples: list[float], wet: float = 0.14) -> list[float]:
	"""Adds subtle damped early reflections so SFX sit naturally in 3D space."""
	if wet <= 0.0 or not samples:
		return samples
	taps = [
		(int(0.017 * SR), 0.55),
		(int(0.031 * SR), 0.38),
		(int(0.049 * SR), 0.24),
	]
	out = list(samples)
	lp = 0.0
	for i in range(len(samples)):
		acc = 0.0
		for d, g in taps:
			if i >= d:
				acc += samples[i - d] * g
		lp = lp * 0.55 + acc * 0.45
		out[i] += lp * wet
	return out


def modal_strike(t: float, base_hz: float, partials: list[tuple[float, float]], decay_base: float) -> float:
	acc = 0.0
	for idx, (ratio, amp) in enumerate(partials):
		d = decay_base * (1.0 + 0.65 * idx)
		acc += amp * math.sin(TAU * (base_hz * ratio) * t) * math.exp(-d * t)
	return acc


def write_wav(path: str, samples: list[float], target_peak: float = 0.85) -> None:
	os.makedirs(os.path.dirname(path), exist_ok=True)
	peak = max((abs(s) for s in samples), default=0.0)
	scale = (target_peak / peak) if peak > 1e-6 else 1.0
	pcm = bytearray()
	for s in samples:
		val = max(-1.0, min(1.0, s * scale))
		pcm.extend(struct.pack("<h", int(val * 32767.0)))
	with wave.open(path, "wb") as wf:
		wf.setnchannels(1)
		wf.setsampwidth(2)
		wf.setframerate(SR)
		wf.writeframes(bytes(pcm))


def midi_to_hz(midi: float) -> float:
	return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def add_note(buf: list[float], start_sec: float, dur_sec: float, freq: float,
			 amp: float, timbre: str = "harp", attack: float = 0.008) -> None:
	n = len(buf)
	i0 = int(start_sec * SR)
	total = int(dur_sec * SR)
	if total <= 0:
		return
	for j in range(total):
		t = j / SR
		env = min(1.0, t / max(attack, 1e-4))
		decay = 5.5 if timbre in ("harp", "lute", "bell") else (2.2 if timbre == "pad" else 3.8)
		env *= math.exp(-decay * (t / max(dur_sec, 0.05)))
		if t > dur_sec - 0.015:
			env *= max(0.0, (dur_sec - t) / 0.015)
		ph = TAU * freq * t
		if timbre == "harp":
			s = 0.72 * math.sin(ph) + 0.22 * math.sin(2.0 * ph) * math.exp(-4.0 * t) + 0.08 * math.sin(3.0 * ph)
		elif timbre == "lute":
			s = 0.58 * math.sin(ph) + 0.28 * math.sin(2.0 * ph) + 0.14 * math.sin(3.0 * ph) * math.exp(-6.0 * t)
		elif timbre == "flute":
			vib = 1.0 + 0.004 * math.sin(TAU * 5.2 * t)
			phv = TAU * freq * vib * t
			s = 0.85 * math.sin(phv) + 0.12 * math.sin(2.0 * phv) + 0.04 * math.sin(3.0 * phv)
		elif timbre == "brass":
			bright = math.exp(-2.5 * t)
			s = 0.52 * math.sin(ph) + 0.28 * math.sin(2.0 * ph) + 0.14 * math.sin(3.0 * ph) * bright + 0.08 * math.sin(4.0 * ph) * bright
		elif timbre == "pad":
			s = 0.65 * math.sin(ph) + 0.25 * math.sin(ph * 1.003) + 0.15 * math.sin(2.0 * ph)
		elif timbre == "bell":
			s = 0.65 * math.sin(ph) + 0.25 * math.sin(2.41 * ph) * math.exp(-5.0 * t) + 0.12 * math.sin(3.85 * ph) * math.exp(-8.0 * t)
		else:
			s = math.sin(ph)
		idx = (i0 + j) % n
		buf[idx] += s * env * amp


def add_drum(buf: list[float], start_sec: float, kind: str, amp: float, rng: random.Random) -> None:
	n = len(buf)
	i0 = int(start_sec * SR)
	if kind == "kick":
		dur = 0.22
		for j in range(int(dur * SR)):
			t = j / SR
			f = 115.0 * math.exp(-22.0 * t) + 46.0
			env = math.exp(-12.0 * t)
			buf[(i0 + j) % n] += math.sin(TAU * f * t) * env * amp
	elif kind == "timpani":
		dur = 0.35
		for j in range(int(dur * SR)):
			t = j / SR
			f = 95.0 * math.exp(-10.0 * t) + 62.0
			env = math.exp(-7.5 * t)
			buf[(i0 + j) % n] += (math.sin(TAU * f * t) + 0.25 * math.sin(TAU * f * 1.5 * t)) * env * amp
	elif kind == "snare":
		dur = 0.14
		for j in range(int(dur * SR)):
			t = j / SR
			tone = math.sin(TAU * 185.0 * math.exp(-15.0 * t) * t) * math.exp(-18.0 * t)
			noise = (rng.random() * 2.0 - 1.0) * math.exp(-24.0 * t)
			buf[(i0 + j) % n] += (0.45 * tone + 0.55 * noise) * amp
	elif kind == "hat":
		dur = 0.055
		prev = 0.0
		for j in range(int(dur * SR)):
			t = j / SR
			w = rng.random() * 2.0 - 1.0
			hp = w - prev * 0.85
			prev = w
			buf[(i0 + j) % n] += hp * math.exp(-55.0 * t) * amp


def make_menu_music(out_dir: str) -> None:
	rng = random.Random(101)
	dur = 16.0
	buf = [0.0] * int(SR * dur)
	chords = [
		(50, 57, 60, 64),
		(48, 55, 60, 64),
		(46, 53, 57, 60),
		(45, 52, 57, 60),
	]
	for bar in range(8):
		c = chords[bar % len(chords)]
		t0 = bar * 2.0
		for note in c[:3]:
			add_note(buf, t0, 2.05, midi_to_hz(note), 0.14, "pad", attack=0.18)
		arp_idx = [0, 1, 2, 3, 2, 1, 3, 2]
		for step in range(8):
			n_midi = c[arp_idx[step]] + (12 if step % 4 == 3 else 0)
			add_note(buf, t0 + step * 0.25, 0.85, midi_to_hz(n_midi), 0.16, "harp", attack=0.006)
		if bar % 2 == 1:
			add_note(buf, t0 + 0.5, 1.1, midi_to_hz(c[3] + 12), 0.10, "bell", attack=0.004)
			add_note(buf, t0 + 1.25, 0.9, midi_to_hz(c[2] + 12), 0.08, "bell", attack=0.004)
		add_drum(buf, t0, "kick", 0.14, rng)
		add_drum(buf, t0 + 1.0, "kick", 0.10, rng)
	write_wav(os.path.join(out_dir, "menu_music.wav"), buf, 0.65)


def make_dungeon_music(out_dir: str) -> None:
	rng = random.Random(202)
	dur = 16.0
	buf = [0.0] * int(SR * dur)
	roots = [38, 38, 41, 40, 38, 38, 36, 40]
	melody = [62, 65, 64, 60, 62, 69, 67, 64]
	for bar in range(8):
		t0 = bar * 2.0
		r = roots[bar]
		add_note(buf, t0, 1.9, midi_to_hz(r), 0.22, "pad", attack=0.08)
		for step in range(8):
			accent = r + (12 if step in (2, 5) else (7 if step == 6 else 0))
			add_note(buf, t0 + step * 0.25, 0.35, midi_to_hz(accent), 0.16 if step % 2 == 0 else 0.11, "lute", 0.005)
			if step % 2 == 1:
				add_drum(buf, t0 + step * 0.25, "hat", 0.06, rng)
		add_drum(buf, t0, "kick", 0.24, rng)
		add_drum(buf, t0 + 0.75, "kick", 0.16, rng)
		add_drum(buf, t0 + 1.0, "snare", 0.12, rng)
		add_note(buf, t0 + 0.25, 0.7, midi_to_hz(melody[bar]), 0.15, "lute", 0.01)
		add_note(buf, t0 + 1.25, 0.65, midi_to_hz(melody[(bar + 2) % 8] - 5), 0.12, "bell", 0.008)
	write_wav(os.path.join(out_dir, "levels_music.wav"), buf, 0.68)


def make_forest_music(out_dir: str) -> None:
	rng = random.Random(303)
	dur = 16.0
	buf = [0.0] * int(SR * dur)
	prog = [
		(52, 55, 59, 64),
		(48, 55, 60, 64),
		(55, 59, 62, 67),
		(50, 57, 62, 66),
	]
	flute_phrases = [
		[(0.0, 67, 0.75), (0.75, 71, 0.45), (1.25, 69, 0.7)],
		[(0.0, 72, 0.75), (0.75, 71, 0.45), (1.25, 67, 0.7)],
		[(0.0, 74, 0.9), (1.0, 71, 0.45), (1.5, 69, 0.45)],
		[(0.0, 69, 0.75), (0.75, 66, 0.45), (1.25, 67, 0.7)],
	]
	for bar in range(8):
		t0 = bar * 2.0
		c = prog[bar % 4]
		add_note(buf, t0, 2.0, midi_to_hz(c[0] - 12), 0.16, "pad", attack=0.12)
		for step in range(8):
			n = c[step % 4]
			add_note(buf, t0 + step * 0.25, 0.65, midi_to_hz(n), 0.15, "harp", attack=0.006)
		for off, m, d in flute_phrases[bar % 4]:
			add_note(buf, t0 + off, d, midi_to_hz(m + (12 if bar >= 4 else 0)), 0.20, "flute", attack=0.04)
		add_drum(buf, t0, "timpani", 0.16, rng)
		add_drum(buf, t0 + 0.75, "hat", 0.06, rng)
		add_drum(buf, t0 + 1.25, "timpani", 0.11, rng)
		add_drum(buf, t0 + 1.5, "hat", 0.06, rng)
	write_wav(os.path.join(out_dir, "forest_music.wav"), buf, 0.68)


def make_castle_music(out_dir: str) -> None:
	rng = random.Random(404)
	dur = 16.0
	buf = [0.0] * int(SR * dur)
	prog = [
		(48, 55, 60, 63),
		(44, 51, 56, 60),
		(46, 53, 58, 62),
		(43, 50, 55, 59),
	]
	horn_lines = [
		[(0.0, 60, 0.9), (1.0, 63, 0.45), (1.5, 67, 0.45)],
		[(0.0, 68, 0.9), (1.0, 67, 0.45), (1.5, 63, 0.45)],
		[(0.0, 65, 0.9), (1.0, 62, 0.45), (1.5, 65, 0.45)],
		[(0.0, 67, 1.1), (1.25, 62, 0.65)],
	]
	for bar in range(8):
		t0 = bar * 2.0
		c = prog[bar % 4]
		add_note(buf, t0, 1.95, midi_to_hz(c[0] - 12), 0.20, "brass", attack=0.05)
		add_note(buf, t0, 1.95, midi_to_hz(c[1] - 12), 0.14, "brass", attack=0.06)
		for step in range(8):
			note = c[step % 3 + 1]
			add_note(buf, t0 + step * 0.25, 0.28, midi_to_hz(note), 0.14, "lute", attack=0.004)
		for off, m, d in horn_lines[bar % 4]:
			add_note(buf, t0 + off, d, midi_to_hz(m), 0.22, "brass", attack=0.04)
		add_drum(buf, t0, "timpani", 0.26, rng)
		add_drum(buf, t0 + 0.5, "snare", 0.12, rng)
		add_drum(buf, t0 + 1.0, "timpani", 0.22, rng)
		add_drum(buf, t0 + 1.5, "snare", 0.14, rng)
		add_drum(buf, t0 + 1.75, "snare", 0.08, rng)
	write_wav(os.path.join(out_dir, "castle_music.wav"), buf, 0.70)


def make_boss_music(out_dir: str) -> None:
	rng = random.Random(505)
	bar_dur = 1.6
	dur = bar_dur * 8.0
	buf = [0.0] * int(SR * dur)
	bass_roots = [38, 38, 41, 43, 38, 38, 46, 45]
	lead_notes = [62, 65, 69, 67, 65, 64, 62, 69]
	for bar in range(8):
		t0 = bar * bar_dur
		r = bass_roots[bar]
		for s in range(8):
			step_t = t0 + s * (bar_dur / 8.0)
			add_note(buf, step_t, 0.20, midi_to_hz(r + (12 if s % 2 == 1 else 0)), 0.20, "lute", 0.003)
			add_drum(buf, step_t, "hat", 0.09, rng)
			if s in (0, 3, 6):
				add_drum(buf, step_t, "kick", 0.28, rng)
			if s in (2, 4):
				add_drum(buf, step_t, "snare", 0.20, rng)
		add_note(buf, t0, 0.75, midi_to_hz(r + 24), 0.22, "brass", 0.015)
		add_note(buf, t0 + 0.8, 0.70, midi_to_hz(lead_notes[bar]), 0.22, "brass", 0.015)
		add_note(buf, t0 + 1.2, 0.35, midi_to_hz(lead_notes[(bar + 1) % 8] + 12), 0.16, "lute", 0.005)
	write_wav(os.path.join(out_dir, "final_round_music.wav"), buf, 0.74)


# --- Upgraded multi-layered SFX (Stage 4) -----------------------------------------------------


def gen_hurt(path: str, pitch_mul: float, seed: int) -> None:
	"""Weighty RPG damage impact: chest formant grunt + leather/armor thud + crisp transient."""
	rng = random.Random(seed)
	dur = 0.25
	bp_f1 = Biquad("bp", 380.0 * pitch_mul, 3.2)
	bp_f2 = Biquad("bp", 960.0 * pitch_mul, 3.8)
	bp_scrape = Biquad("bp", 1800.0 * pitch_mul, 1.8)
	samples: list[float] = []
	phase = 0.0
	punch_phase = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		if i % 32 == 0:
			u = min(1.0, t / dur)
			bp_f1.set_params("bp", (380.0 - 120.0 * u) * pitch_mul, 3.2)
			bp_f2.set_params("bp", (960.0 - 250.0 * u) * pitch_mul, 3.8)
		# Blunt armor/body thud
		f_thud = (165.0 * pitch_mul) * math.exp(-26.0 * t) + 52.0
		punch_phase += TAU * f_thud / SR
		thud = soft_clip((math.sin(punch_phase) + 0.35 * math.sin(2.0 * punch_phase)) * math.exp(-21.0 * t), 2.1)
		# Vocalized chest grunt through dual formant filters
		f0 = (138.0 * pitch_mul) * math.exp(-3.5 * t) + 76.0 * pitch_mul
		phase = (phase + f0 / SR) % 1.0
		glottal = (2.0 * phase - 1.0) * 0.55 + math.sin(TAU * phase) * 0.45
		grunt_raw = bp_f1.process(glottal) * 1.9 + bp_f2.process(glottal) * 0.85
		grunt = soft_clip(grunt_raw, 1.5) * min(1.0, t / 0.014) * math.exp(-12.5 * t)
		# Crisp leather/armor impact transient
		w = rng.random() * 2.0 - 1.0
		scrape = bp_scrape.process(w) * math.exp(-44.0 * t)
		samples.append(0.50 * thud + 0.42 * grunt + 0.30 * scrape)
	samples = add_room_tail(samples, 0.12)
	write_wav(path, samples, 0.86)


def gen_jump(path: str, base_hz: float, seed: int) -> None:
	"""Crisp boot push-off tap + rising airy cloth whoosh."""
	rng = random.Random(seed)
	dur = 0.18
	bp_air = Biquad("bp", 420.0, 1.4)
	bp_tap = Biquad("bp", 920.0, 1.6)
	samples: list[float] = []
	ph = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		u = min(1.0, t / dur)
		if i % 32 == 0:
			bp_air.set_params("bp", 420.0 + 1150.0 * (u ** 0.8), 1.4)
		# Boot push-off scuff (first 35 ms)
		f_tap = 140.0 * math.exp(-38.0 * t) + 54.0
		ph += TAU * f_tap / SR
		boot = math.sin(ph) * math.exp(-48.0 * t)
		w = rng.random() * 2.0 - 1.0
		grit = bp_tap.process(w) * math.exp(-52.0 * t)
		# Airy upward cloth whoosh + soft pitch lift
		cloth = bp_air.process(w) * (math.sin(math.pi * u) ** 1.1)
		lift = math.sin(TAU * (base_hz + 190.0 * u) * t) * min(1.0, t / 0.01) * math.exp(-22.0 * t) * 0.25
		samples.append(0.45 * boot + 0.35 * grit + 0.55 * cloth + lift)
	samples = add_room_tail(samples, 0.06)
	write_wav(path, samples, 0.78)


def gen_death(path: str) -> None:
	"""Dramatic collapse: heavy dark groan + body/armor fall impact at 0.20 s."""
	rng = random.Random(777)
	dur = 0.72
	bp_f1 = Biquad("bp", 280.0, 3.0)
	bp_f2 = Biquad("bp", 720.0, 3.5)
	bp_fall = Biquad("bp", 1250.0, 1.7)
	samples: list[float] = []
	phase = 0.0
	sub_phase = 0.0
	fall_phase = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		u = min(1.0, t / dur)
		if i % 32 == 0:
			bp_f1.set_params("bp", 280.0 - 135.0 * u, 3.0)
			bp_f2.set_params("bp", 720.0 - 320.0 * u, 3.5)
		f0 = 128.0 * math.exp(-1.8 * t) + 46.0
		phase = (phase + f0 / SR) % 1.0
		glottal = 2.0 * phase - 1.0
		groan = (bp_f1.process(glottal) * 1.6 + bp_f2.process(glottal) * 0.7) * min(1.0, t / 0.02) * math.exp(-4.0 * t)
		f_sub = 190.0 * math.exp(-2.4 * t) + 42.0
		sub_phase += TAU * f_sub / SR
		sub = soft_clip(math.sin(sub_phase) * math.exp(-4.5 * t), 1.8)
		# Armor/stone fall impact at 0.20 s
		fall = 0.0
		if t >= 0.20:
			tf = t - 0.20
			fall_phase += TAU * (95.0 * math.exp(-20.0 * tf) + 36.0) / SR
			w = rng.random() * 2.0 - 1.0
			clatter = bp_fall.process(w) * math.exp(-32.0 * tf)
			fall = (math.sin(fall_phase) * math.exp(-14.0 * tf)) * 0.55 + clatter * 0.35
		samples.append(0.45 * groan + 0.42 * sub + fall)
	samples = add_room_tail(samples, 0.18)
	write_wav(path, samples, 0.86)


def gen_coin(path: str, f1: float, f2: float) -> None:
	"""Crisp metallic gold clink + shimmering modal bell chime."""
	dur = 0.36
	partials = [(1.0, 0.70), (2.0, 0.25), (2.98, 0.14), (4.12, 0.07)]
	samples: list[float] = []
	for i in range(int(SR * dur)):
		t = i / SR
		s = 0.0
		if t < 0.12:
			s += modal_strike(t, f1, partials, 18.0) * min(1.0, t / 0.002)
		if t >= 0.055:
			t2 = t - 0.055
			s += modal_strike(t2, f2, partials, 11.5) * min(1.0, t2 / 0.002) * 1.1
		samples.append(s)
	samples = add_room_tail(samples, 0.10)
	write_wav(path, samples, 0.82)


def gen_sword_swing(path: str, center_hz: float, seed: int) -> None:
	"""Dynamic air-cutting blade whoosh via resonant swept bandpass noise + subtle steel sheen."""
	rng = random.Random(seed)
	dur = 0.20
	bp_main = Biquad("bp", 420.0, 1.4)
	bp_air = Biquad("bp", 1400.0, 1.0)
	samples: list[float] = []
	pink_state = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		u = min(1.0, t / dur)
		sweep_arc = math.sin(math.pi * u) ** 1.2
		if i % 16 == 0:
			pitch_k = center_hz / 320.0
			bp_main.set_params("bp", (360.0 + 1120.0 * sweep_arc) * pitch_k, 1.45)
			bp_air.set_params("bp", (1100.0 + 1850.0 * sweep_arc) * pitch_k, 1.1)
		w = rng.random() * 2.0 - 1.0
		pink_state = pink_state * 0.55 + w * 0.45
		whoosh = bp_main.process(pink_state) * 1.8 + bp_air.process(w) * 0.9
		sheen = modal_strike(t, 2450.0 * (center_hz / 320.0), [(1.0, 0.16), (1.74, 0.08)], 20.0)
		s = (whoosh + sheen) * sweep_arc
		samples.append(soft_clip(s, 1.4))
	samples = add_room_tail(samples, 0.08)
	write_wav(path, samples, 0.82)


def gen_sword_hit(path: str, pitch_mul: float, seed: int) -> None:
	"""Visceral 3-layer sword hit: crisp transient crack + heavy body punch + tempered blade ring."""
	rng = random.Random(seed)
	dur = 0.24
	bp_crack = Biquad("bp", 2550.0 * pitch_mul, 1.6)
	bp_scrape = Biquad("bp", 1720.0 * pitch_mul, 2.4)
	samples: list[float] = []
	punch_phase = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		w = rng.random() * 2.0 - 1.0
		# Layer 1: sharp initial impact crack (0..12 ms)
		crack = bp_crack.process(w) * math.exp(-90.0 * t)
		# Layer 2: heavy meat/shield punch
		f_punch = (192.0 * pitch_mul) * math.exp(-28.0 * t) + 46.0
		punch_phase += TAU * f_punch / SR
		punch = soft_clip((math.sin(punch_phase) + 0.3 * math.sin(2.0 * punch_phase)) * math.exp(-19.0 * t), 2.2)
		# Layer 3: inharmonic steel ring + crisp slash scrape
		blade = modal_strike(t, 1180.0 * pitch_mul, [(1.0, 0.52), (2.32, 0.34), (3.74, 0.20), (5.18, 0.10)], 22.0)
		scrape = bp_scrape.process(w) * math.exp(-36.0 * t)
		samples.append(0.45 * crack + 0.55 * punch + 0.38 * blade + 0.32 * scrape)
	samples = add_room_tail(samples, 0.14)
	write_wav(path, samples, 0.90)


def gen_roar(path: str, base_hz: float, dur: float, seed: int, angry: bool = False) -> None:
	"""Monstrous dual-formant throat growl with vocal-fold grit & cavern tail."""
	rng = random.Random(seed)
	bp_f1 = Biquad("bp", 320.0, 2.8)
	bp_f2 = Biquad("bp", 840.0, 3.2)
	bp_rasp = Biquad("bp", 1450.0, 1.5)
	samples: list[float] = []
	phase = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		u = min(1.0, t / dur)
		env = math.sin(math.pi * min(1.0, u / 0.16)) if u < 0.16 else math.exp(-2.6 * (u - 0.16))
		if i % 32 == 0:
			f1_hz = (360.0 if angry else 310.0) - 105.0 * u
			f2_hz = (940.0 if angry else 820.0) - 270.0 * u
			bp_f1.set_params("bp", f1_hz, 2.8)
			bp_f2.set_params("bp", f2_hz, 3.2)
		flutter = 1.0 + (0.20 if angry else 0.13) * math.sin(TAU * (31.0 if angry else 25.0) * t)
		f0 = base_hz * (1.15 - 0.34 * u) * flutter
		phase = (phase + f0 / SR) % 1.0
		glottal = (2.0 * phase - 1.0) + 0.35 * math.sin(TAU * 0.5 * phase)
		formants = bp_f1.process(glottal) * 1.5 + bp_f2.process(glottal) * 0.9
		w = rng.random() * 2.0 - 1.0
		rasp = bp_rasp.process(w) * (0.45 + 0.5 * math.sin(TAU * 21.0 * t))
		samples.append(soft_clip((formants * 0.72 + rasp * 0.32) * env, 1.8 if angry else 1.5))
	samples = add_room_tail(samples, 0.18)
	write_wav(path, samples, 0.88)


def gen_enemy_windup(path: str, start_hz: float) -> None:
	"""Urgent metallic blade-draw / tension telegraph that cuts through the mix."""
	rng = random.Random(int(start_hz))
	dur = 0.25
	bp_draw = Biquad("bp", 750.0, 3.4)
	samples: list[float] = []
	ph = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		u = min(1.0, t / dur)
		env = (u ** 0.65) * math.exp(-6.2 * max(0.0, u - 0.58))
		if i % 16 == 0:
			bp_draw.set_params("bp", 750.0 + 2100.0 * u, 3.4)
		f = start_hz * (1.0 + 0.95 * u)
		ph += TAU * f / SR
		tone = math.sin(ph) * 0.55 + math.sin(2.01 * ph) * 0.30
		w = rng.random() * 2.0 - 1.0
		draw = bp_draw.process(w) * 1.6
		samples.append((tone + draw) * env)
	samples = add_room_tail(samples, 0.10)
	write_wav(path, samples, 0.80)


def gen_enemy_death(path: str, seed: int) -> None:
	"""Crunchy bone/smoke scatter + descending impact pop."""
	rng = random.Random(seed)
	dur = 0.34
	lp_puff = Biquad("lp", 1400.0, 0.9)
	bp_clatter = Biquad("bp", 1250.0, 2.2)
	samples: list[float] = []
	pop_phase = 0.0
	clatter_times = [0.02, 0.065, 0.115, 0.17]
	clatter_freqs = [740.0 + seed * 3.0, 1120.0, 890.0, 1360.0]
	for i in range(int(SR * dur)):
		t = i / SR
		if i % 32 == 0:
			lp_puff.set_params("lp", 1400.0 * math.exp(-4.5 * t) + 360.0, 0.9)
		pop_phase += TAU * (260.0 * math.exp(-14.0 * t) + 56.0) / SR
		pop = math.sin(pop_phase) * math.exp(-13.0 * t)
		w = rng.random() * 2.0 - 1.0
		puff = lp_puff.process(w) * math.exp(-10.0 * t)
		clatter = 0.0
		for ct, cf in zip(clatter_times, clatter_freqs):
			if t >= ct:
				dt = t - ct
				clatter += modal_strike(dt, cf, [(1.0, 0.45), (1.82, 0.25)], 36.0) * 0.55
		clatter += bp_clatter.process(w) * math.exp(-18.0 * t) * 0.35
		samples.append(0.45 * pop + 0.42 * puff + 0.38 * clatter)
	samples = add_room_tail(samples, 0.14)
	write_wav(path, samples, 0.84)


def gen_heal(path: str) -> None:
	dur = 0.52
	buf = [0.0] * int(SR * dur)
	for idx, m in enumerate((67, 71, 74, 79)):
		add_note(buf, idx * 0.075, 0.30, midi_to_hz(m), 0.28, "bell", 0.005)
		add_note(buf, idx * 0.075, 0.32, midi_to_hz(m - 12), 0.14, "harp", 0.01)
	buf = add_room_tail(buf, 0.16)
	write_wav(path, buf, 0.80)


def gen_gate_open(path: str) -> None:
	"""Heavy stone/iron portcullis grind + latch clang."""
	rng = random.Random(888)
	dur = 0.68
	lp_grind = Biquad("lp", 480.0, 1.2)
	bp_chain = Biquad("bp", 1950.0, 2.2)
	samples: list[float] = []
	for i in range(int(SR * dur)):
		t = i / SR
		env = min(1.0, t / 0.04) * math.exp(-2.8 * t)
		w = rng.random() * 2.0 - 1.0
		grind = soft_clip(lp_grind.process(math.sin(TAU * 68.0 * t) * 0.5 + w * 0.6), 1.6)
		rattle = bp_chain.process(w) * (0.4 + 0.6 * max(0.0, math.sin(TAU * 18.0 * t))) * 0.65
		clang = modal_strike(t - 0.44, 460.0, [(1.0, 0.6), (2.15, 0.35), (3.4, 0.18)], 18.0) if t >= 0.44 else 0.0
		samples.append((grind * 0.65 + rattle * 0.45) * env + clang * 0.5)
	samples = add_room_tail(samples, 0.20)
	write_wav(path, samples, 0.85)


def gen_explosion(path: str) -> None:
	"""Multi-stage explosion: crisp shockwave crack + deep sub-bass punch + LP roar + rubble."""
	rng = random.Random(999)
	dur = 0.65
	bp_crack = Biquad("bp", 2200.0, 1.2)
	lp_roar = Biquad("lp", 2600.0, 1.3)
	bp_debris = Biquad("bp", 1350.0, 2.0)
	samples: list[float] = []
	sub_phase = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		if i % 32 == 0:
			lp_roar.set_params("lp", 2600.0 * math.exp(-7.5 * t) + 120.0, 1.3)
		w = rng.random() * 2.0 - 1.0
		crack = bp_crack.process(w) * math.exp(-62.0 * t)
		sub_phase += TAU * (115.0 * math.exp(-11.0 * t) + 24.0) / SR
		sub = soft_clip(math.sin(sub_phase) * math.exp(-5.8 * t), 2.4)
		roar = soft_clip(lp_roar.process(w) * math.exp(-6.2 * t), 1.6)
		debris = 0.0
		if 0.10 < t < 0.50:
			pulse = max(0.0, math.sin(TAU * 23.0 * t)) ** 6
			debris = bp_debris.process(w) * pulse * math.exp(-5.0 * (t - 0.10)) * 0.35
		samples.append(0.45 * crack + 0.58 * sub + 0.55 * roar + debris)
	samples = add_room_tail(samples, 0.22)
	write_wav(path, samples, 0.90)


def gen_ui_click(path: str) -> None:
	rng = random.Random(33)
	dur = 0.045
	bp = Biquad("bp", 1500.0, 2.2)
	samples: list[float] = []
	for i in range(int(SR * dur)):
		t = i / SR
		w = rng.random() * 2.0 - 1.0
		tick = modal_strike(t, 780.0, [(1.0, 0.65), (1.92, 0.30)], 75.0)
		tap = bp.process(w) * math.exp(-110.0 * t)
		samples.append(0.70 * tick + 0.35 * tap)
	write_wav(path, samples, 0.72)


def gen_win(path: str) -> None:
	dur = 0.88
	buf = [0.0] * int(SR * dur)
	for off, m, d in [(0.0, 62, 0.18), (0.12, 66, 0.18), (0.24, 69, 0.20), (0.36, 74, 0.45)]:
		add_note(buf, off, d, midi_to_hz(m), 0.35, "brass", 0.01)
		add_note(buf, off, d, midi_to_hz(m + 12), 0.16, "bell", 0.005)
	buf = add_room_tail(buf, 0.16)
	write_wav(path, buf, 0.84)


def gen_lose(path: str) -> None:
	dur = 0.78
	buf = [0.0] * int(SR * dur)
	for off, m, d in [(0.0, 62, 0.24), (0.20, 60, 0.24), (0.40, 57, 0.32)]:
		add_note(buf, off, d, midi_to_hz(m), 0.32, "brass", 0.015)
	buf = add_room_tail(buf, 0.16)
	write_wav(path, buf, 0.82)


def gen_footstep(path: str, pitch_mul: float, seed: int) -> None:
	rng = random.Random(seed)
	dur = 0.085
	lp = Biquad("lp", 520.0 * pitch_mul, 1.0)
	bp_grit = Biquad("bp", 1600.0 * pitch_mul, 1.8)
	samples: list[float] = []
	ph = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		env = math.exp(-44.0 * t)
		ph += TAU * (135.0 * pitch_mul * math.exp(-32.0 * t) + 48.0) / SR
		thud = math.sin(ph) * 0.5
		w = rng.random() * 2.0 - 1.0
		step_n = lp.process(w) * 0.45 + bp_grit.process(w) * math.exp(-60.0 * t) * 0.25
		samples.append(thud * env + step_n * env)
	samples = add_room_tail(samples, 0.06)
	write_wav(path, samples, 0.68)


def gen_land(path: str) -> None:
	rng = random.Random(616)
	dur = 0.15
	lp = Biquad("lp", 640.0, 1.0)
	bp_grit = Biquad("bp", 1450.0, 1.5)
	samples: list[float] = []
	ph = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		env = math.exp(-24.0 * t)
		ph += TAU * (115.0 * math.exp(-20.0 * t) + 40.0) / SR
		thud = soft_clip(math.sin(ph) * 0.68, 1.6)
		w = rng.random() * 2.0 - 1.0
		dust = lp.process(w) * 0.35 + bp_grit.process(w) * math.exp(-35.0 * t) * 0.25
		samples.append((thud + dust) * env)
	samples = add_room_tail(samples, 0.09)
	write_wav(path, samples, 0.78)


def main() -> None:
	root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
	audio = os.path.join(root, "assets", "Audio")
	gen = os.path.join(audio, "generated")
	hits = os.path.join(audio, "sword_hits")
	boss = os.path.join(audio, "boss_sound")

	print("Generating 5 looping music tracks...")
	make_menu_music(audio)
	make_dungeon_music(audio)
	make_forest_music(audio)
	make_castle_music(audio)
	make_boss_music(audio)

	print("Generating cohesive DSP SFX & 3-variant sets...")
	gen_hurt(os.path.join(audio, "hurt.wav"), 1.0, 11)
	gen_hurt(os.path.join(gen, "hurt_2.wav"), 0.93, 12)
	gen_hurt(os.path.join(gen, "hurt_3.wav"), 1.07, 13)

	gen_jump(os.path.join(audio, "jump.wav"), 240.0, 21)
	gen_jump(os.path.join(gen, "jump_2.wav"), 265.0, 22)
	gen_jump(os.path.join(gen, "jump_3.wav"), 225.0, 23)

	gen_death(os.path.join(audio, "death.wav"))

	gen_coin(os.path.join(audio, "coin.wav"), 987.77, 1318.51)
	gen_coin(os.path.join(gen, "coin_2.wav"), 1046.50, 1396.91)
	gen_coin(os.path.join(gen, "coin_3.wav"), 932.33, 1244.51)

	gen_sword_swing(os.path.join(audio, "sword_swing.wav"), 320.0, 31)
	gen_sword_swing(os.path.join(gen, "sword_swing_2.wav"), 360.0, 32)
	gen_sword_swing(os.path.join(gen, "sword_swing_3.wav"), 290.0, 33)

	gen_sword_hit(os.path.join(hits, "sword_hit_1.wav"), 1.0, 41)
	gen_sword_hit(os.path.join(hits, "sword_hit_2.wav"), 1.08, 42)
	gen_sword_hit(os.path.join(hits, "sword_hit_3.wav"), 0.92, 43)

	gen_roar(os.path.join(boss, "boss_roar.wav"), 82.0, 0.72, 51, False)
	gen_roar(os.path.join(boss, "roar_2.wav"), 76.0, 0.76, 52, False)
	gen_roar(os.path.join(boss, "roar_3.wav"), 88.0, 0.68, 53, False)
	gen_roar(os.path.join(boss, "angry.wav"), 96.0, 0.85, 54, True)

	gen_enemy_windup(os.path.join(audio, "enemy_windup.wav"), 440.0)
	gen_enemy_windup(os.path.join(gen, "enemy_windup_2.wav"), 490.0)
	gen_enemy_windup(os.path.join(gen, "enemy_windup_3.wav"), 405.0)

	gen_enemy_death(os.path.join(gen, "enemy_death.wav"), 61)
	gen_enemy_death(os.path.join(gen, "enemy_death_2.wav"), 62)
	gen_enemy_death(os.path.join(gen, "enemy_death_3.wav"), 63)

	gen_heal(os.path.join(audio, "heal.wav"))
	gen_gate_open(os.path.join(audio, "gate_open.wav"))
	gen_explosion(os.path.join(audio, "explosion.wav"))
	gen_ui_click(os.path.join(gen, "ui_click.wav"))
	gen_win(os.path.join(gen, "win.wav"))
	gen_lose(os.path.join(gen, "lose.wav"))

	gen_footstep(os.path.join(gen, "footstep_1.wav"), 1.0, 71)
	gen_footstep(os.path.join(gen, "footstep_2.wav"), 1.08, 72)
	gen_footstep(os.path.join(gen, "footstep_3.wav"), 0.94, 73)
	gen_land(os.path.join(gen, "land.wav"))
	print("Done: generated all 35 WAV files.")


if __name__ == "__main__":
	main()
