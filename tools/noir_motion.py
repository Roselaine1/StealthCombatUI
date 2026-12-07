#!/usr/bin/env python3
"""Turn a short video of a noir AFK painting into game textures for AFKNoir.lua.

The video (e.g. from Google Veo, image-to-video from the painting) is cut down to:

  * a backdrop: the still scene, the median of every frame so rain streaks, splashes and
    flickers drop out (the addon draws its own rain, fire and splashes on top);
  * flipbook frames of the area around her that moves, packed into atlases;
  * a soft-edged mask for that area, so it fades into the backdrop.

Textures are BLP2 with DXT1 compression and mipmaps (a 2048x2048 atlas is about 2.7 MB);
the mask is a small TGA. The loop's end is blended into its start, at the point where the
two match best, so it plays round without a jump.

Usage (Python 3.10+, Pillow, numpy, ffmpeg on PATH):

  python tools/noir_motion.py VIDEO --name noir_office_motion --region 430,0,990,540 \
      --cell 512x512 --grid 4x4 --feather 0.07,0,0.07,0.07 --out StealthCombatUI/Textures

Region is in the video's pixels: left, top, right, bottom. Feather is the soft edge on each
side (left, top, right, bottom) as a share of the region; 0 where the region meets the
picture's own edge. It prints the Lua to paste into Noir.SCENES[...].painted.motion.

Veo fills its 16:9 frame from a painting of 1376x768 by scaling it to 720 tall and trimming
5 pixels off each side, so the backdrop puts those 5 pixels back (copied from the edge) and
is measured from 0 to 1 exactly like the painting.
"""
import argparse
import io
import os
import struct
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image

PAINT_W, PAINT_H = 1290, 720  # the painting (1376x768) at the video's height
PAD = (PAINT_W - 1280) // 2


def read_frames(video):
    """Every frame as an HxWx3 uint8 array (the clips are short)."""
    probe = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                            "stream=width,height,r_frame_rate", "-of", "csv=p=0", video],
                           check=True, capture_output=True, text=True).stdout.strip().split(",")
    w, h = int(probe[0]), int(probe[1])
    num, den = probe[2].split("/")
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", video, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                         check=True, capture_output=True).stdout
    frames = np.frombuffer(raw, np.uint8).reshape(-1, h, w, 3)
    return frames, float(num) / float(den)


def to_canvas(img):
    """A 1280x720 video frame onto the painting's shape (1290x720), edges copied out."""
    a = np.asarray(img)
    return np.concatenate([a[:, :1].repeat(PAD, 1), a, a[:, -1:].repeat(PAD, 1)], axis=1)


def dxt1(img):
    """DXT1 blocks for one image, via Pillow's DDS writer."""
    w, h = img.size
    if w < 4 or h < 4:
        img = img.resize((max(4, w), max(4, h)), Image.NEAREST)
    buf = io.BytesIO()
    img.convert("RGB").save(buf, "DDS", pixel_format="DXT1")
    data = buf.getvalue()
    if data[:4] != b"DDS " or data[84:88] != b"DXT1":
        raise RuntimeError("unexpected DDS output from Pillow")
    blocks = data[128:]
    need = max(1, (img.size[0] + 3) // 4) * max(1, (img.size[1] + 3) // 4) * 8
    if len(blocks) != need:
        raise RuntimeError("DXT1 size %d, expected %d" % (len(blocks), need))
    return blocks


def write_blp(img, path):
    """BLP2, DXT1 (no alpha), with every mip level down to 1x1."""
    img = img.convert("RGB")
    w, h = img.size
    levels, lw, lh = [], w, h
    while True:
        level = img if (lw, lh) == (w, h) else img.resize((lw, lh), Image.LANCZOS)
        levels.append(dxt1(level))
        if lw == 1 and lh == 1:
            break
        lw, lh = max(1, lw // 2), max(1, lh // 2)
    if len(levels) > 16:
        raise RuntimeError("too many mip levels")
    header = struct.pack("<4sIBBBBII", b"BLP2", 1, 2, 0, 0, 1, w, h)
    offsets, sizes, at = [], [], len(header) + 16 * 4 * 2 + 256 * 4
    for data in levels:
        offsets.append(at)
        sizes.append(len(data))
        at += len(data)
    offsets += [0] * (16 - len(levels))
    sizes += [0] * (16 - len(levels))
    with open(path, "wb") as f:
        f.write(header)
        f.write(struct.pack("<16I", *offsets))
        f.write(struct.pack("<16I", *sizes))
        f.write(b"\0" * 1024)  # palette, unused by DXT
        for data in levels:
            f.write(data)


def check_blp(path, img):
    """Read it back with Pillow's own BLP reader; return the mean difference (0-255)."""
    back = np.asarray(Image.open(path).convert("RGB"), np.float32)
    return float(np.abs(back - np.asarray(img.convert("RGB"), np.float32)).mean())


def write_mask(path, feather, size=128):
    """White where her area shows, fading to nothing at the soft edges (RGB and alpha alike)."""
    def ramp(n, a, b):
        t = (np.arange(n) + 0.5) / n
        r = np.ones(n)
        if a > 0:
            r = np.minimum(r, np.clip(t / a, 0, 1))
        if b > 0:
            r = np.minimum(r, np.clip((1 - t) / b, 0, 1))
        return r * r * (3 - 2 * r)  # smoothstep
    left, top, right, bottom = feather
    m = np.outer(ramp(size, top, bottom), ramp(size, left, right))
    v = (m * 255 + 0.5).astype(np.uint8)
    Image.fromarray(np.dstack([v, v, v, v]), "RGBA").save(path)


def best_loop(frames, step, fade, box):
    """Pick start S and end E (source frame indices) so the last `fade` output frames blend
    into the `fade` frames just before S with the least difference."""
    x0, y0, x1, y1 = box
    small = [np.asarray(Image.fromarray(f[y0:y1, x0:x1]).convert("L").reduce(2), np.float32) for f in frames]
    n = len(frames)
    best = None
    for s in range(fade * step, min(n // 3, fade * step + 40) + 1, step):
        for e in range(max(s + step * 40, n - 80), n, step):
            d = np.mean([np.abs(small[e - step * (fade - 1 - k)] - small[s - step * (fade - k)]).mean()
                         for k in range(fade)])
            if best is None or d < best[0]:
                best = (d, s, e)
    return best


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("video")
    ap.add_argument("--name", required=True, help="texture name, e.g. noir_office_motion")
    ap.add_argument("--region", required=True, help="left,top,right,bottom in video pixels")
    ap.add_argument("--cell", default="512x512", help="each frame's size in the atlas")
    ap.add_argument("--grid", default="4x4", help="frames across x down in each atlas")
    ap.add_argument("--atlas", type=int, default=2048)
    ap.add_argument("--step", type=int, default=2, help="keep every Nth video frame (24 fps / 2 = 12)")
    ap.add_argument("--fade", type=int, default=8, help="frames blended across the loop's seam")
    ap.add_argument("--feather", default="0.07,0.07,0.07,0.07")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    box = tuple(int(v) for v in a.region.split(","))
    cw, ch = (int(v) for v in a.cell.split("x"))
    cols, rows = (int(v) for v in a.grid.split("x"))
    if cols * cw > a.atlas or rows * ch > a.atlas:
        sys.exit("cells don't fit in the atlas")
    feather = tuple(float(v) for v in a.feather.split(","))
    os.makedirs(a.out, exist_ok=True)

    frames, fps = read_frames(a.video)
    if frames.shape[1:3] != (720, 1280):
        sys.exit("expected a 1280x720 video, got %dx%d" % (frames.shape[2], frames.shape[1]))
    print("%d frames at %g fps" % (len(frames), fps), file=sys.stderr)

    # the backdrop: the median of every other frame, on the painting's shape, at 2048x1024
    still = np.median(frames[::2], axis=0).astype(np.uint8)
    base = Image.fromarray(to_canvas(still)).resize((2048, 1024), Image.LANCZOS)
    write_blp(base, os.path.join(a.out, a.name + "_base.blp"))
    err = check_blp(os.path.join(a.out, a.name + "_base.blp"), base)
    print("backdrop: read back, mean error %.2f" % err, file=sys.stderr)

    # the loop: from S to E, its last `fade` frames blending into the ones just before S
    d, s, e = best_loop(frames, a.step, a.fade, box)
    idx = list(range(s, e + 1, a.step))
    out = []
    for j, i in enumerate(idx):
        f = frames[i].astype(np.float32)
        k = j - (len(idx) - a.fade)
        if k >= 0:
            w = (k + 1) / (a.fade + 1)
            f = f * (1 - w) + frames[s - a.step * (a.fade - k)].astype(np.float32) * w
        out.append(f.clip(0, 255).astype(np.uint8))
    print("loop: video frames %d..%d (%d frames, seam difference %.2f)" % (s, e, len(out), d), file=sys.stderr)

    x0, y0, x1, y1 = box
    per = cols * rows
    count = (len(out) + per - 1) // per
    worst = 0.0
    for n in range(count):
        atlas = Image.new("RGB", (a.atlas, a.atlas))
        for c in range(per):
            i = n * per + c
            if i >= len(out):
                break
            cell = Image.fromarray(out[i][y0:y1, x0:x1]).resize((cw, ch), Image.LANCZOS)
            atlas.paste(cell, ((c % cols) * cw, (c // cols) * ch))
        path = os.path.join(a.out, "%s_%d.blp" % (a.name, n + 1))
        write_blp(atlas, path)
        worst = max(worst, check_blp(path, atlas))
    print("%d atlases, worst mean error %.2f" % (count, worst), file=sys.stderr)

    write_mask(os.path.join(a.out, a.name + "_mask.tga"), feather)

    u = lambda x: (x + PAD) / PAINT_W
    v = lambda y: y / PAINT_H
    print('motion = { name = "%s", frames = %d, fps = %g, count = %d,' % (a.name, len(out), fps / a.step, count))
    print('          cols = %d, rows = %d, cw = %d, ch = %d, size = %d,' % (cols, rows, cw, ch, a.atlas))
    print('          region = { %.4f, %.4f, %.4f, %.4f } },' % (u(x0), v(y0), u(x1), v(y1)))


if __name__ == "__main__":
    main()
