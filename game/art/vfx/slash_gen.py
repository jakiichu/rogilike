"""Procedural 2D slash / hit-splash sprite sheet generator.

Run with:
    uv run --with pillow python C:/Users/deku0000/.t3/scratch/slash/gen.py

Outputs (in the same folder as this script):
    slash_f0.png .. slash_f5.png  - 256x256 RGBA frames, transparent background
    slash_sheet.png               - 1536x256 RGBA horizontal strip (6 frames)
    slash_preview.gif             - animated preview on dark background (#20242b), loops
"""

import math
import os

from PIL import Image

OUT_DIR = os.path.dirname(os.path.abspath(__file__))

FINAL = 256          # final frame size
SS = 3               # supersampling factor (render at FINAL*SS, then downscale)
N = FINAL * SS
CX = CY = N / 2.0

# --- geometry (in final-pixel units; multiplied by SS below) ----------------
R0 = 72.0            # base centreline radius at full size
W = 30.0             # max half-width at full size
TH0 = -142.0         # start angle of the arc (degrees, screen coords, y down)
SWEEP_FULL = 222.0   # total sweep of the full slash

# --- per-frame animation parameters -----------------------------------------
# scale: radius multiplier | width: thickness multiplier | alpha: overall opacity
# sweep: arc length in degrees | hot: how white-hot the core is | grain: dry-brush breakup
# glow: soft red halo strength
FRAMES = [
    dict(scale=0.70, width=0.55, alpha=0.55, sweep=150.0, hot=0.45, grain=0.35, glow=0.20),
    dict(scale=0.87, width=0.80, alpha=0.88, sweep=192.0, hot=0.72, grain=0.45, glow=0.28),
    dict(scale=1.00, width=1.00, alpha=1.00, sweep=222.0, hot=1.00, grain=0.50, glow=0.32),
    dict(scale=1.00, width=0.88, alpha=0.78, sweep=222.0, hot=0.85, grain=0.62, glow=0.22),
    dict(scale=1.04, width=0.64, alpha=0.50, sweep=222.0, hot=0.65, grain=0.80, glow=0.14),
    dict(scale=1.08, width=0.42, alpha=0.22, sweep=222.0, hot=0.45, grain=1.00, glow=0.07),
]

# --- palette -----------------------------------------------------------------
DEEP = (96, 6, 18)        # outer edge: deep crimson
MID = (180, 16, 26)        # body red
BRT = (238, 52, 40)        # bright red inner body
HOT = (255, 214, 190)      # white-hot pink
WHITE = (255, 252, 246)    # pure white core streak
GLOW_C = (150, 16, 24)


def clamp(x, a=0.0, b=1.0):
    return a if x < a else b if x > b else x


def lerp(a, b, t):
    return a + (b - a) * t


def lerp3(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def smoothstep(e0, e1, x):
    if e0 == e1:
        return 0.0 if x < e0 else 1.0
    t = clamp((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def shape(t):
    """Half-width profile along the arc: 0 at both tips, thick head, long taper."""
    t = clamp(t)
    return (t ** 0.62) * ((1.0 - t) ** 0.42)


# normalise the profile peak to 1
_SHAPE_PEAK = max(shape(i / 400.0) for i in range(401))


def shape_n(t):
    return shape(t) / _SHAPE_PEAK


def radius_at(t, scale):
    """Spiral centreline: radius grows along the arc so it reads as a swoosh, not a ring."""
    return R0 * SS * scale * (0.78 + 0.42 * (t ** 0.85))


def render_frame(fp):
    scale, width, alpha_f = fp["scale"], fp["width"], fp["alpha"]
    sweep, hot_amt, grain, glow_amt = fp["sweep"], fp["hot"], fp["grain"], fp["glow"]

    buf = bytearray(N * N * 4)   # premultiplied RGBA
    cache = {}

    r_min = 12.0 * SS
    r_max = 128.0 * SS

    sin = math.sin
    cos = math.cos
    exp = math.exp

    for y in range(N):
        dy = y + 0.5 - CY
        row = y * N * 4
        for x in range(N):
            dx = x + 0.5 - CX
            r = math.hypot(dx, dy)
            if r < r_min or r > r_max:
                continue
            deg = math.degrees(math.atan2(dy, dx))
            key = int(round(deg * 8.0))
            p = cache.get(key)
            if p is None:
                d = (deg - TH0) % 360.0
                t = d / sweep
                if t > 1.0 + 2.0 / sweep:
                    p = False
                else:
                    tc = clamp(t)
                    w = (sin(tc * 13.1 + 1.3) * 0.55 + sin(tc * 29.7 + 0.4) * 0.35
                         + sin(tc * 53.3 + 2.1) * 0.25 + sin(tc * 97.7 + 0.9) * 0.15)
                    edge = 1.0 + 0.30 * w
                    sh = shape_n(tc)
                    rc = radius_at(tc, scale)
                    hw = W * SS * width * sh + 0.45 * SS
                    ph1 = 2.2 * sin(tc * 9.0 + 0.6) + 1.0
                    ph2 = 3.0 * sin(tc * 17.0 + 1.7)
                    p = (rc, hw, edge, sh, ph1, ph2)
                cache[key] = p
            if p is False:
                continue
            rc, hw, edge, sh, ph1, ph2 = p
            if sh <= 0.001:
                continue

            u = (r - rc) / hw
            au = u if u >= 0.0 else -u
            e = edge if u < 0.0 else 1.0 + (edge - 1.0) * 0.7
            v = au / e

            # ---- body (premultiplied) --------------------------------------
            ab = 0.0
            col = MID
            if v < 1.0:
                core = 1.0 - smoothstep(0.40, 1.0, v)
                # dry-brush bristle streaks running along the arc
                streak = (0.5 + 0.30 * sin(u * 9.0 + ph1) + 0.22 * sin(u * 21.0 + ph2)
                          + 0.10 * sin(u * 37.0 + ph1 * 2.0))
                gk = clamp(grain * smoothstep(0.10, 0.62, v))
                gm = lerp(1.0, smoothstep(0.14, 0.62, streak), gk)
                ab = core * gm * alpha_f
                # colour: deep crimson outside -> bright red -> white-hot inside
                s_ = clamp(0.5 - 0.5 * u)
                c = lerp3(DEEP, MID, clamp(s_ * 1.7))
                c = lerp3(c, BRT, smoothstep(0.40, 1.0, s_) * 0.9)
                h = clamp((-u - 0.08) / 0.58) ** 1.3 * hot_amt
                hb = smoothstep(0.50, 0.95, streak) * smoothstep(0.0, 0.45, -u) * 0.75 * hot_amt
                hh = clamp(h + hb)
                c = lerp3(c, HOT, clamp(hh * 1.25))
                c = lerp3(c, WHITE, smoothstep(0.55, 1.0, hh) * 0.92)
                col = c

            # ---- soft halo behind the body (continuous across the edge) -----
            g = 0.0
            if glow_amt > 0.0:
                dout = max(au - e, 0.0) * hw
                sig = 1.7 * SS * (0.8 + 0.4 * width)
                g = glow_amt * exp(-(dout / sig) ** 2) * (1.0 - ab * 0.0)
                # fade halo out with the arc tips so no blobs at the points
                g *= smoothstep(0.0, 0.06, sh)

            a = ab + g * (1.0 - ab)
            if a <= 0.003:
                continue
            pr = col[0] * ab + GLOW_C[0] * g * (1.0 - ab)
            pg = col[1] * ab + GLOW_C[1] * g * (1.0 - ab)
            pb = col[2] * ab + GLOW_C[2] * g * (1.0 - ab)
            if a > alpha_f:
                k = alpha_f / a
                pr *= k
                pg *= k
                pb *= k
                a = alpha_f

            i = row + x * 4
            dth = ((x * 73856093 ^ y * 19349663) & 0xFFFF) / 65535.0 - 0.5
            buf[i] = int(clamp(pr + dth, 0, 255))
            buf[i + 1] = int(clamp(pg + dth, 0, 255))
            buf[i + 2] = int(clamp(pb + dth, 0, 255))
            buf[i + 3] = int(clamp(a * 255.0 + dth, 0, 255))

    img = Image.frombytes("RGBA", (N, N), bytes(buf))
    img = img.resize((FINAL, FINAL), Image.LANCZOS)

    # un-premultiply
    px = img.load()
    for y in range(FINAL):
        for x in range(FINAL):
            r, g, b, a = px[x, y]
            if a == 0:
                px[x, y] = (0, 0, 0, 0)
                continue
            af = a / 255.0
            px[x, y] = (
                int(clamp(r / af, 0, 255)),
                int(clamp(g / af, 0, 255)),
                int(clamp(b / af, 0, 255)),
                a,
            )
    return img


def main():
    frames = []
    for i, fp in enumerate(FRAMES):
        im = render_frame(fp)
        frames.append(im)
        im.save(os.path.join(OUT_DIR, f"slash_f{i}.png"))
        print("frame", i, "done")

    sheet = Image.new("RGBA", (FINAL * len(frames), FINAL), (0, 0, 0, 0))
    for i, im in enumerate(frames):
        sheet.paste(im, (i * FINAL, 0))
    sheet.save(os.path.join(OUT_DIR, "slash_sheet.png"))

    bg = (0x20, 0x24, 0x2B)
    gif_frames = []
    for im in frames:
        comp = Image.new("RGBA", (FINAL, FINAL), bg + (255,))
        comp.alpha_composite(im)
        gif_frames.append(comp.convert("RGB").convert("P", palette=Image.ADAPTIVE, colors=255))
    gif_frames[0].save(
        os.path.join(OUT_DIR, "slash_preview.gif"),
        save_all=True,
        append_images=gif_frames[1:],
        duration=55,
        loop=0,
        disposal=2,
        optimize=False,
    )
    print("done")


if __name__ == "__main__":
    main()
