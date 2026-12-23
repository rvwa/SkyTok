#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# SkyTok: the round «Ангельское свечение» picture (src/Features/Avatar/CLDAngelArt.h). python3 tools/angel-glow.py out.png
# the reference's angel glow (circle), same recipe and seeds, saved at 448 px
import numpy as np, sys
from PIL import Image
SIZE = 1024
yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def blur(a, r):
    fy = np.fft.fftfreq(a.shape[0])[:, None]; fx = np.fft.rfftfreq(a.shape[1])[None, :]
    k = np.exp(-2 * (np.pi * r) ** 2 * (fx * fx + fy * fy))
    return np.fft.irfft2(np.fft.rfft2(a) * k, s=a.shape).astype(np.float32)
def angel(scale=1.55):
    c = SIZE / 2; x, y = xx - c, yy - c; radius = SIZE / scale / 2
    d = np.sqrt(x * x + y * y) - radius
    theta = np.arctan2(y, x); room = c - radius
    rays = np.zeros_like(d); rng = np.random.default_rng(7)
    for count, width, reach, strength, turn in ((16, 0.050, 0.98, 1.0, 0.0), (16, 0.030, 0.62, 0.75, np.pi / 16), (32, 0.012, 0.42, 0.45, np.pi / 32)):
        for i in range(count):
            angle = turn + i * 2 * np.pi / count + rng.uniform(-0.03, 0.03)
            gap = np.angle(np.exp(1j * (theta - angle)))
            long_ = reach * rng.uniform(0.82, 1.0) * room
            w = width * (1.0 - 0.45 * np.clip(d / long_, 0, 1))
            beam = np.exp(-(gap / w) ** 2) * strength
            fade = smooth(0, 0.08 * room, d) * (1 - smooth(0.25 * long_, long_, d))
            rays = np.maximum(rays, beam * fade)
    rays = blur(rays, 1.6)
    halo = np.exp(-np.maximum(d, 0) / (0.16 * room)) * smooth(-6, 4, d)
    rim = np.exp(-(d / 7.0) ** 2) * 0.9
    sparkle = np.zeros_like(d)
    for _ in range(26):
        a = rng.uniform(0, 2 * np.pi); dist = radius + rng.uniform(0.15, 0.8) * room
        sx, sy = c + np.cos(a) * dist, c + np.sin(a) * dist; size = rng.uniform(2.5, 5.5)
        sparkle = np.maximum(sparkle, np.exp(-((xx - sx) ** 2 + (yy - sy) ** 2) / (2 * size * size)) * rng.uniform(0.5, 1.0))
    light_ = np.clip(halo * 1.05 + rays * 0.8 + rim + sparkle, 0, None)
    alpha = np.clip(1 - np.exp(-light_ * 1.6), 0, 1)
    alpha *= smooth(-3, 1.5, d)
    alpha *= 1 - smooth(0.92 * c, c, np.sqrt(x * x + y * y))
    t = np.clip(light_ / 1.4, 0, 1)
    gold = np.array([250, 178, 54], dtype=np.float32); white = np.array([255, 251, 236], dtype=np.float32)
    colour = gold[None, None, :] * (1 - t[..., None]) + white[None, None, :] * t[..., None]
    return np.dstack([np.clip(colour, 0, 255), np.clip(alpha, 0, 1) * 255]).astype(np.uint8)
img = Image.fromarray(angel(), "RGBA").resize((448, 448), Image.LANCZOS)
img.save(sys.argv[1], optimize=True)
