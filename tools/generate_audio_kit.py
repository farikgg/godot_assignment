#!/usr/bin/env python3
"""Procedural audio generator for Dungeon Delver (44.1 kHz, 16-bit mono WAV).
Generates 5 seamless looping music tracks (Menu, Dungeon, Forest, Castle, Boss)
and all cohesive SFX + 3-variant randomizer sets. Standard library only; 100% own work.
"""

import math
import os
import random
import struct
import wave

SR = 44100
TAU = 2.0 * math.pi


def write_wav(path: str, samples: list[float], target_peak: float = 0.85) -> None:
	os.makedirs(os.path.dirname(path), exist_ok=True)
	peak = max((abs(s) for s in samples), default=0.0)
	scale = (target_peak / peak) if peak > 1e-6 else 1.0
	scale = min(scale, target_peak / max(peak, 1e-6))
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
		# Exponential release tailored to timbre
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
			# Warm brass stack with soft fifth harmonic roll-off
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
	# 120 BPM, 8 bars = 16.0 s seamless loop in D Dorian
	rng = random.Random(101)
	dur = 16.0
	buf = [0.0] * int(SR * dur)
	chords = [
		(50, 57, 60, 64),  # Dm9
		(48, 55, 60, 64),  # Cmaj
		(46, 53, 57, 60),  # Bbmaj7 / G7sus
		(45, 52, 57, 60),  # Am7
	]
	for bar in range(8):
		c = chords[bar % len(chords)]
		t0 = bar * 2.0
		# Warm pad
		for note in c[:3]:
			add_note(buf, t0, 2.05, midi_to_hz(note), 0.14, "pad", attack=0.18)
		# Gentle harp arpeggio (8 eighths per bar)
		arp_idx = [0, 1, 2, 3, 2, 1, 3, 2]
		for step in range(8):
			n_midi = c[arp_idx[step]] + (12 if step % 4 == 3 else 0)
			add_note(buf, t0 + step * 0.25, 0.85, midi_to_hz(n_midi), 0.16, "harp", attack=0.006)
		# Soft chime motif on bars 1, 3, 5, 7
		if bar % 2 == 1:
			add_note(buf, t0 + 0.5, 1.1, midi_to_hz(c[3] + 12), 0.10, "bell", attack=0.004)
			add_note(buf, t0 + 1.25, 0.9, midi_to_hz(c[2] + 12), 0.08, "bell", attack=0.004)
		add_drum(buf, t0, "kick", 0.14, rng)
		add_drum(buf, t0 + 1.0, "kick", 0.10, rng)
	write_wav(os.path.join(out_dir, "menu_music.wav"), buf, 0.65)


def make_dungeon_music(out_dir: str) -> None:
	# 120 BPM, 8 bars = 16.0 s seamless loop in D minor (dark moody cavern pulse)
	rng = random.Random(202)
	dur = 16.0
	buf = [0.0] * int(SR * dur)
	roots = [38, 38, 41, 40, 38, 38, 36, 40]  # D2 -> F2 -> E2 -> C2 -> E2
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
		# Dark cavern lead
		add_note(buf, t0 + 0.25, 0.7, midi_to_hz(melody[bar]), 0.15, "lute", 0.01)
		add_note(buf, t0 + 1.25, 0.65, midi_to_hz(melody[(bar + 2) % 8] - 5), 0.12, "bell", 0.008)
	write_wav(os.path.join(out_dir, "levels_music.wav"), buf, 0.68)


def make_forest_music(out_dir: str) -> None:
	# 120 BPM, 8 bars = 16.0 s seamless loop in G major / E Dorian (woodland flute & harp)
	rng = random.Random(303)
	dur = 16.0
	buf = [0.0] * int(SR * dur)
	prog = [
		(52, 55, 59, 64),  # Em
		(48, 55, 60, 64),  # C
		(55, 59, 62, 67),  # G
		(50, 57, 62, 66),  # D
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
	# 120 BPM, 8 bars = 16.0 s seamless loop in C minor (regal dusk horn & marching strings)
	rng = random.Random(404)
	dur = 16.0
	buf = [0.0] * int(SR * dur)
	prog = [
		(48, 55, 60, 63),  # Cm
		(44, 51, 56, 60),  # Ab
		(46, 53, 58, 62),  # Bb
		(43, 50, 55, 59),  # G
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
		# Regal low brass chord
		add_note(buf, t0, 1.95, midi_to_hz(c[0] - 12), 0.20, "brass", attack=0.05)
		add_note(buf, t0, 1.95, midi_to_hz(c[1] - 12), 0.14, "brass", attack=0.06)
		# Marching string/lute ostinato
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
	# 150 BPM, 8 bars = 12.8 s high-energy boss loop in D minor
	rng = random.Random(505)
	bar_dur = 1.6
	dur = bar_dur * 8.0
	buf = [0.0] * int(SR * dur)
	bass_roots = [38, 38, 41, 43, 38, 38, 46, 45]  # D2 F2 G2 / Bb2 A2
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
		# Brass stabs
		add_note(buf, t0, 0.75, midi_to_hz(r + 24), 0.22, "brass", 0.015)
		add_note(buf, t0 + 0.8, 0.70, midi_to_hz(lead_notes[bar]), 0.22, "brass", 0.015)
		add_note(buf, t0 + 1.2, 0.35, midi_to_hz(lead_notes[(bar + 1) % 8] + 12), 0.16, "lute", 0.005)
	write_wav(os.path.join(out_dir, "final_round_music.wav"), buf, 0.74)


def gen_hurt(path: str, pitch_mul: float, seed: int) -> None:
	rng = random.Random(seed)
	dur = 0.22
	samples = []
	for i in range(int(SR * dur)):
		t = i / SR
		f_thud = (175.0 * pitch_mul) * math.exp(-26.0 * t) + 58.0
		thud = math.sin(TAU * f_thud * t) * math.exp(-16.0 * t)
		armor = (rng.random() * 2.0 - 1.0) * math.exp(-32.0 * t)
		snap = math.sin(TAU * 420.0 * pitch_mul * math.exp(-35.0 * t) * t) * math.exp(-28.0 * t)
		samples.append(0.55 * thud + 0.25 * armor + 0.25 * snap)
	write_wav(path, samples, 0.85)


def gen_jump(path: str, base_hz: float, seed: int) -> None:
	rng = random.Random(seed)
	dur = 0.18
	samples = []
	for i in range(int(SR * dur)):
		t = i / SR
		f = base_hz + 380.0 * (1.0 - math.exp(-14.0 * t))
		env = min(1.0, t / 0.012) * math.exp(-15.0 * t)
		cloth = (rng.random() * 2.0 - 1.0) * math.exp(-38.0 * t) * 0.22
		tone = math.sin(TAU * f * t) + 0.25 * math.sin(2.0 * TAU * f * t)
		samples.append((tone * 0.65 + cloth) * env)
	write_wav(path, samples, 0.78)


def gen_death(path: str) -> None:
	rng = random.Random(777)
	dur = 0.65
	samples = []
	for i in range(int(SR * dur)):
		t = i / SR
		env = min(1.0, t / 0.015) * math.exp(-4.2 * t)
		f1 = 220.0 * math.exp(-1.9 * t) + 55.0
		f2 = 165.0 * math.exp(-1.6 * t) + 42.0
		sub = math.sin(TAU * f1 * t) * 0.5 + math.sin(TAU * f2 * t) * 0.4
		grit = (rng.random() * 2.0 - 1.0) * math.exp(-18.0 * t) * 0.25
		samples.append((sub + grit) * env)
	write_wav(path, samples, 0.85)


def gen_coin(path: str, f1: float, f2: float) -> None:
	dur = 0.34
	samples = []
	for i in range(int(SR * dur)):
		t = i / SR
		s = 0.0
		if t < 0.08:
			s += (math.sin(TAU * f1 * t) + 0.3 * math.sin(2.0 * TAU * f1 * t)) * math.exp(-16.0 * t)
		if t >= 0.055:
			t2 = t - 0.055
			s += (math.sin(TAU * f2 * t2) + 0.25 * math.sin(2.0 * TAU * f2 * t2)) * math.exp(-11.0 * t2)
		samples.append(s * min(1.0, t / 0.003))
	write_wav(path, samples, 0.82)


def gen_sword_swing(path: str, center_hz: float, seed: int) -> None:
	rng = random.Random(seed)
	dur = 0.20
	samples = []
	lp = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		env = math.sin(math.pi * min(1.0, t / dur)) ** 1.3
		w = rng.random() * 2.0 - 1.0
		lp = lp * 0.65 + w * 0.35
		whoosh_tone = math.sin(TAU * (center_hz * (1.4 - 0.7 * (t / dur))) * t) * 0.25
		samples.append((lp * 0.85 + whoosh_tone) * env)
	write_wav(path, samples, 0.80)


def gen_sword_hit(path: str, pitch_mul: float, seed: int) -> None:
	rng = random.Random(seed)
	dur = 0.19
	samples = []
	for i in range(int(SR * dur)):
		t = i / SR
		punch = math.sin(TAU * (240.0 * pitch_mul * math.exp(-24.0 * t) + 75.0) * t) * math.exp(-18.0 * t)
		clang = (math.sin(TAU * 1350.0 * pitch_mul * t) + 0.6 * math.sin(TAU * 2120.0 * pitch_mul * t)) * math.exp(-26.0 * t)
		noise = (rng.random() * 2.0 - 1.0) * math.exp(-34.0 * t)
		samples.append(0.45 * punch + 0.30 * clang + 0.35 * noise)
	write_wav(path, samples, 0.88)


def gen_roar(path: str, base_hz: float, dur: float, seed: int, angry: bool = False) -> None:
	rng = random.Random(seed)
	samples = []
	for i in range(int(SR * dur)):
		t = i / SR
		u = t / dur
		env = math.sin(math.pi * min(1.0, u / 0.18)) if u < 0.18 else math.exp(-2.8 * (u - 0.18))
		growl_mod = 1.0 + (0.18 if angry else 0.12) * math.sin(TAU * 28.0 * t)
		f = base_hz * (1.12 - 0.35 * u) * growl_mod
		core = math.sin(TAU * f * t) + 0.55 * math.sin(2.0 * TAU * f * t) + 0.35 * math.sin(3.0 * TAU * f * t)
		grit = (rng.random() * 2.0 - 1.0) * 0.28 * (1.0 + 0.5 * math.sin(TAU * 19.0 * t))
		samples.append((core * 0.55 + grit) * env)
	write_wav(path, samples, 0.86)


def gen_enemy_windup(path: str, start_hz: float) -> None:
	dur = 0.24
	samples = []
	for i in range(int(SR * dur)):
		t = i / SR
		u = t / dur
		env = (u ** 0.7) * math.exp(-6.5 * max(0.0, u - 0.55))
		f = start_hz + 650.0 * u
		s = math.sin(TAU * f * t) + 0.45 * math.sin(2.0 * TAU * f * t)
		samples.append(s * env)
	write_wav(path, samples, 0.78)


def gen_enemy_death(path: str, seed: int) -> None:
	rng = random.Random(seed)
	dur = 0.32
	samples = []
	for i in range(int(SR * dur)):
		t = i / SR
		env = math.exp(-9.5 * t)
		drop = math.sin(TAU * (310.0 * math.exp(-9.0 * t) + 60.0) * t) * 0.5
		crackle = (rng.random() * 2.0 - 1.0) * (0.45 + 0.45 * math.sin(TAU * 42.0 * t)) * math.exp(-12.0 * t)
		samples.append(drop * env + crackle * 0.45)
	write_wav(path, samples, 0.82)


def gen_heal(path: str) -> None:
	dur = 0.50
	buf = [0.0] * int(SR * dur)
	for idx, m in enumerate((67, 71, 74, 79)):
		add_note(buf, idx * 0.075, 0.28, midi_to_hz(m), 0.30, "bell", 0.005)
	write_wav(path, buf, 0.80)


def gen_gate_open(path: str) -> None:
	rng = random.Random(888)
	dur = 0.65
	samples = []
	lp = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		env = min(1.0, t / 0.04) * math.exp(-2.8 * t)
		grind = math.sin(TAU * 68.0 * t) * 0.45 + math.sin(TAU * 102.0 * t) * 0.25
		w = rng.random() * 2.0 - 1.0
		lp = lp * 0.7 + w * 0.3
		rattle = lp * (0.5 + 0.5 * math.sin(TAU * 22.0 * t))
		clank = math.sin(TAU * 480.0 * t) * math.exp(-32.0 * max(0.0, t - 0.42)) if t > 0.42 else 0.0
		samples.append((grind + rattle * 0.55) * env + clank * 0.4)
	write_wav(path, samples, 0.84)


def gen_explosion(path: str) -> None:
	rng = random.Random(999)
	dur = 0.55
	samples = []
	lp = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		boom = math.sin(TAU * (120.0 * math.exp(-14.0 * t) + 34.0) * t) * math.exp(-6.5 * t)
		w = rng.random() * 2.0 - 1.0
		lp = lp * 0.72 + w * 0.28
		blast = lp * math.exp(-7.5 * t)
		samples.append(0.55 * boom + 0.55 * blast)
	write_wav(path, samples, 0.88)


def gen_ui_click(path: str) -> None:
	dur = 0.045
	samples = []
	for i in range(int(SR * dur)):
		t = i / SR
		env = math.exp(-85.0 * t)
		s = math.sin(TAU * 760.0 * t) + 0.4 * math.sin(TAU * 1240.0 * t)
		samples.append(s * env)
	write_wav(path, samples, 0.72)


def gen_win(path: str) -> None:
	dur = 0.85
	buf = [0.0] * int(SR * dur)
	for off, m, d in [(0.0, 62, 0.18), (0.12, 66, 0.18), (0.24, 69, 0.20), (0.36, 74, 0.45)]:
		add_note(buf, off, d, midi_to_hz(m), 0.35, "brass", 0.01)
		add_note(buf, off, d, midi_to_hz(m + 12), 0.16, "bell", 0.005)
	write_wav(path, buf, 0.84)


def gen_lose(path: str) -> None:
	dur = 0.75
	buf = [0.0] * int(SR * dur)
	for off, m, d in [(0.0, 62, 0.24), (0.20, 60, 0.24), (0.40, 57, 0.32)]:
		add_note(buf, off, d, midi_to_hz(m), 0.32, "brass", 0.015)
	write_wav(path, buf, 0.82)


def gen_footstep(path: str, pitch_mul: float, seed: int) -> None:
	rng = random.Random(seed)
	dur = 0.08
	samples = []
	lp = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		env = math.exp(-42.0 * t)
		thud = math.sin(TAU * (140.0 * pitch_mul * math.exp(-30.0 * t) + 50.0) * t) * 0.45
		w = rng.random() * 2.0 - 1.0
		lp = lp * 0.6 + w * 0.4
		samples.append((thud + lp * 0.45) * env)
	write_wav(path, samples, 0.70)


def gen_land(path: str) -> None:
	rng = random.Random(616)
	dur = 0.14
	samples = []
	lp = 0.0
	for i in range(int(SR * dur)):
		t = i / SR
		env = math.exp(-22.0 * t)
		thud = math.sin(TAU * (110.0 * math.exp(-18.0 * t) + 42.0) * t) * 0.65
		w = rng.random() * 2.0 - 1.0
		lp = lp * 0.68 + w * 0.32
		samples.append((thud + lp * 0.35) * env)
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

	print("Generating cohesive SFX & 3-variant sets...")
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
