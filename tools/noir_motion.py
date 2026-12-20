#!/usr/bin/env python3
"""Turn a short video of a noir AFK painting into game textures for AFKNoir.lua (and the same for
the frontier paintings, AFKFrontier.lua: name them frontier_cabin_motion, frontier_campfire_motion).

The video (e.g. from Google Veo, image-to-video from the painting) is cut down to:

  * a backdrop: the still scene, the median of every frame so rain streaks, splashes and
    flickers drop out (the addon draws its own rain, fire and splashes on top);
  * flipbook frames of the area around her that moves, packed into atlases;
  * a soft-edged mask for that area, so it fades into the backdrop.

Textures are BLP2 with DXT1 compression and mipmaps (a 2048x2048 atlas is about 2.7 MB, a
4096x4096 one about 11 MB); the mask is a small TGA. The loop's end is blended into its start,
at the point where the two match best, so it plays round without a jump. Any 16:9 video works
(720p, 1080p, 4K): it's streamed a frame at a time, so a 4K clip fits in a couple of GB.

Usage (Python 3.10+, Pillow, numpy, ffmpeg on PATH):

  python tools/noir_motion.py VIDEO --name noir_office_motion --region 430,0,990,540 \
      --cell 512x512 --grid 4x4 --feather 0.07,0,0.07,0.07 --out StealthCombatUI/Textures

Region is in 1280x720 pixels whatever the video's size (so it carries over when a clip is
upscaled): left, top, right, bottom. For a 4K clip, try --cell 1365x1365 --grid 3x3
--atlas 4096 --base 4096x2048; a whole 4K frame fits one to a 4096x2048 atlas at
--cell 3641x2048 --grid 1x1 --atlas 4096x2048. Feather is the soft edge on each
side (left, top, right, bottom) as a share of the region; 0 where the region meets the
picture's own edge. It prints the part's Lua for Noir.SCENES[...].painted.motion.parts.

A scene can move in several places (her, the fire, the window): build the first part with the
backdrop, then each other part with --no-base and --loop S,E from the first, so they stay in
step. Where the whole picture moves (rain everywhere), the part is the whole frame:
--region 0,0,1280,720 --feather 0,0,0,0.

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

PAINT_W, PAINT_H = 1290, 720  # the painting (1376x768) at 720 tall
PAD = (PAINT_W - 1280) // 2


def probe(video):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                          "stream=width,height,r_frame_rate", "-of", "csv=p=0", video],
                         check=True, capture_output=True, text=True).stdout.strip().split(",")
    num, den = out[2].split("/")
    return int(out[0]), int(out[1]), float(num) / float(den)


def stream(video, size, gray=False):
    """The video's frames one at a time, as HxWx3 uint8 arrays (HxW if gray), scaled to size."""
    w, h = size
    args = ["ffmpeg", "-v", "error", "-i", video, "-vf", "scale=%d:%d:flags=area" % size,
            "-f", "rawvideo", "-pix_fmt", "gray" if gray else "rgb24", "-"]
    n = w * h * (1 if gray else 3)
    p = subprocess.Popen(args, stdout=subprocess.PIPE)
    try:
        while True:
            buf = p.stdout.read(n)
            if len(buf) < n:
                break
            a = np.frombuffer(buf, np.uint8)
            yield a.reshape(h, w) if gray else a.reshape(h, w, 3)
    finally:
        p.stdout.close()
        p.wait()


def to_canvas(a, pad):
    """A 16:9 video frame onto the painting's shape (pad columns copied out at each side)."""
    return np.concatenate([a[:, :1].repeat(pad, 1), a, a[:, -1:].repeat(pad, 1)], axis=1)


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


def best_loop(small, step, fade, box):
    """Pick start S and end E (frame indices) so the last `fade` output frames blend into the
    `fade` frames just before S with the least difference. small: gray frames, box on them."""
    x0, y0, x1, y1 = box
    small = [f[y0:y1, x0:x1].astype(np.float32) for f in small]
    n = len(small)
    best = None
    for s in range(fade * step, min(n // 3, fade * step + 40) + 1, step):
        for e in range(n - 40, n, step):  # (the loop keeps nearly the whole clip: her whole drag and exhale)
            d = np.mean([np.abs(small[e - step * (fade - 1 - k)] - small[s - step * (fade - k)]).mean()
                         for k in range(fade)])
            if best is None or d < best[0]:
                best = (d, s, e)
    return best


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("video")
    ap.add_argument("--name", required=True, help="texture name, e.g. noir_office_motion")
    ap.add_argument("--region", required=True, help="left,top,right,bottom in 1280x720 pixels")
    ap.add_argument("--cell", default="512x512", help="each frame's size in the atlas")
    ap.add_argument("--grid", default="4x4", help="frames across x down in each atlas")
    ap.add_argument("--atlas", default="2048", help="each atlas's size: 2048, 4096 or WxH (4096x2048)")
    ap.add_argument("--base", default="2048x1024", help="the backdrop's size")
    ap.add_argument("--no-base", action="store_true", help="skip the backdrop (another part of a scene)")
    ap.add_argument("--loop", help="S,E: use these loop frames (from the scene's first part) so parts stay in step")
    ap.add_argument("--step", type=int, default=2, help="keep every Nth video frame (24 fps / 2 = 12)")
    ap.add_argument("--fade", type=int, default=8, help="frames blended across the loop's seam")
    ap.add_argument("--feather", default="0.07,0.07,0.07,0.07")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    box = tuple(int(v) for v in a.region.split(","))
    cw, ch = (int(v) for v in a.cell.split("x"))
    cols, rows = (int(v) for v in a.grid.split("x"))
    aw, ah = (int(v) for v in (a.atlas.split("x") * 2)[:2])
    if cols * cw > aw or rows * ch > ah:
        sys.exit("cells don't fit in the atlas")
    feather = tuple(float(v) for v in a.feather.split(","))
    os.makedirs(a.out, exist_ok=True)

    vw, vh, fps = probe(a.video)
    if abs(vw / vh - 16 / 9) > 0.01:
        sys.exit("expected a 16:9 video, got %dx%d" % (vw, vh))
    k = vh / 720
    bw, bh = (int(v) for v in a.base.split("x"))
    x0, y0, x1, y1 = (round(v * k) for v in box)
    pad = round(PAD * k)

    # the loop, found on small gray frames
    small = list(stream(a.video, (640, 360), gray=True))
    if a.loop:
        s, e = (int(v) for v in a.loop.split(","))
        d = float("nan")
    else:
        d, s, e = best_loop(small, a.step, a.fade, tuple(v // 2 for v in box))
    idx = list(range(s, e + 1, a.step))
    need = set(range(s - a.step * a.fade, e + 1, a.step))
    print("%d frames of %dx%d at %g fps; loop: frames %d..%d (%d frames, seam difference %.2f)"
          % (len(small), vw, vh, fps, s, e, len(idx), d), file=sys.stderr)
    del small

    # one pass at full size: a frame in every 8 for the backdrop, her area of the loop's frames
    samples, cells = [], {}
    for i, f in enumerate(stream(a.video, (vw, vh))):
        if i % 8 == 0 and not a.no_base:
            samples.append(np.asarray(Image.fromarray(to_canvas(f, pad)).resize((bw, bh), Image.LANCZOS)))
        if i in need:
            cells[i] = np.asarray(Image.fromarray(f[y0:y1, x0:x1]).resize((cw, ch), Image.LANCZOS))

    # the backdrop: their median, worked out a band at a time
    if not a.no_base:
        stack = np.stack(samples)
        del samples
        still = np.empty(stack.shape[1:], np.uint8)
        for y in range(0, bh, 128):
            still[y:y + 128] = np.median(stack[:, y:y + 128], axis=0)
        del stack
        base = Image.fromarray(still)
        write_blp(base, os.path.join(a.out, a.name + "_base.blp"))
        err = check_blp(os.path.join(a.out, a.name + "_base.blp"), base)
        print("backdrop %dx%d: read back, mean error %.2f" % (bw, bh, err), file=sys.stderr)

    # the loop's frames, its last `fade` blending into the ones just before S
    out = []
    for j, i in enumerate(idx):
        f = cells.pop(i).astype(np.float32)  # (each used once: let it go)
        q = j - (len(idx) - a.fade)
        if q >= 0:
            w = (q + 1) / (a.fade + 1)
            f = f * (1 - w) + cells[s - a.step * (a.fade - q)].astype(np.float32) * w
        out.append(f.clip(0, 255).astype(np.uint8))
    del cells

    per = cols * rows
    count = (len(out) + per - 1) // per
    worst = 0.0
    for n in range(count):
        atlas = Image.new("RGB", (aw, ah))
        for c in range(per):
            i = n * per + c
            if i >= len(out):
                break
            atlas.paste(Image.fromarray(out[i]), ((c % cols) * cw, (c // cols) * ch))
        path = os.path.join(a.out, "%s_%d.blp" % (a.name, n + 1))
        write_blp(atlas, path)
        worst = max(worst, check_blp(path, atlas))
    print("%d atlases, worst mean error %.2f" % (count, worst), file=sys.stderr)

    write_mask(os.path.join(a.out, a.name + "_mask.tga"), feather)

    u = lambda x: (x + PAD) / PAINT_W
    v = lambda y: y / PAINT_H
    print("loop %d,%d: %d frames at %g fps" % (s, e, len(out), fps / a.step))
    print('{ file = "%s", count = %d, cols = %d, rows = %d, cw = %d, ch = %d, size = %d,%s'
          % (a.name, count, cols, rows, cw, ch, aw, (" sizeH = %d," % ah) if ah != aw else ""))
    print('  region = { %.4f, %.4f, %.4f, %.4f } },' % (u(box[0]), v(box[1]), u(box[2]), v(box[3])))


if __name__ == "__main__":
    main()
