#!/usr/bin/env python3
"""Touch Boxing Hybrid - illustrated-art pipeline (reusable for other Mundy Morning Studios games).

Turns the approved concept sheets into clean runtime parts plus a machine-readable rig manifest:

  * part extraction   : crop -> soft alpha (smoothstep on the sheet alpha) -> keep the main connected
                        component -> colour DEFRINGE (edge pixels take the colour of the nearest solid pixel,
                        removing the coloured haze the sheets were painted on) -> trim -> optional resample
  * measured pivots   : every pivot is measured from the part's own mask (top-centre neck, bottom-centre
                        waist, band/glove centroids, ...), never typed in by hand
  * skinned arm strips: the arm's medial axis (shoulder -> elbow -> wrist) is traced on the mask skeleton and
                        resampled into a centre line with left/right half-widths. At runtime the strip is
                        re-laid along the live shoulder/elbow/wrist chain (mesh deformation, no seams)
  * arena layers      : full painted backdrop + a ring overlay (ropes/posts/canvas) cut out geometrically so
                        the crowd can be animated BEHIND the ropes, plus a crowd-motion weight mask
  * multiply overlays : bruise / scrape art painted on paper is converted to multiply textures (pixel / paper)

Output: assets/hybrid/** (PNG) and src/hybrid/hybrid_manifest.gd (a const Dictionary, always exported).

usage: python3 tools/art/build_hybrid_assets.py <asset_pack_dir> [--debug <dir>]
needs: numpy, scipy, scikit-image, pillow
"""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi
from skimage.morphology import skeletonize
from skimage.graph import route_through_array

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "hybrid")
MANIFEST_GD = os.path.join(ROOT, "src", "hybrid", "hybrid_manifest.gd")

PACK = sys.argv[1] if len(sys.argv) > 1 else None
DEBUG = sys.argv[sys.argv.index("--debug") + 1] if "--debug" in sys.argv else None

manifest = {"version": 1, "parts": {}, "strips": {}, "heads": {}, "fx": {}, "arena": {}, "portraits": {}, "ui": {}}


# ---------------------------------------------------------------------------------------------- helpers

def load(rel):
    return np.array(Image.open(os.path.join(PACK, rel)).convert("RGBA")).astype(np.float32) / 255.0


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def clean(rgba, lo=0.18, hi=0.75, keep="largest", min_area=200, erase=None, defringe=True):
    """rgba float HxWx4 crop -> cleaned rgba (soft alpha, defringed colour)."""
    a = smoothstep(lo, hi, rgba[..., 3])
    solid = a > 0.5
    lab, n = ndi.label(solid)
    if n:
        sizes = ndi.sum(solid, lab, range(1, n + 1))
        if keep == "largest":
            keepm = lab == (1 + int(np.argmax(sizes)))
        else:  # keep all components bigger than min_area
            keepm = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s >= min_area])
        region = ndi.binary_dilation(keepm, iterations=3)
        a = a * region
    if erase is not None:
        a = a * (1.0 - erase)
    out = rgba.copy()
    if defringe:
        core = a > 0.92
        if core.any():
            _, (iy, ix) = ndi.distance_transform_edt(~core, return_indices=True)
            edge = a < 0.92
            out[..., :3][edge] = rgba[..., :3][iy[edge], ix[edge]]
    out[..., 3] = a
    return out


def trim(rgba, pad=4):
    ys, xs = np.where(rgba[..., 3] > 0.02)
    y0, y1, x0, x1 = max(ys.min() - pad, 0), min(ys.max() + pad + 1, rgba.shape[0]), max(xs.min() - pad, 0), min(xs.max() + pad + 1, rgba.shape[1])
    return rgba[y0:y1, x0:x1], (x0, y0)


def resample(rgba, s):
    if abs(s - 1.0) < 1e-3:
        return rgba
    im = Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), "RGBA")
    # premultiply to avoid dark halos when filtering, then un-premultiply
    arr = np.array(im).astype(np.float32) / 255.0
    arr[..., :3] *= arr[..., 3:4]
    pm = Image.fromarray((arr * 255).astype(np.uint8), "RGBA")
    w, h = max(1, int(round(im.width * s))), max(1, int(round(im.height * s)))
    pm = pm.resize((w, h), Image.LANCZOS)
    if s > 1.0:
        pm = pm.filter(ImageFilter.UnsharpMask(radius=1.2, percent=60, threshold=2))
    arr = np.array(pm).astype(np.float32) / 255.0
    al = np.clip(arr[..., 3:4], 1e-4, 1)
    arr[..., :3] = np.clip(arr[..., :3] / al, 0, 1)
    return arr


def save(rgba, rel):
    p = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(p, optimize=True)
    return "res://assets/hybrid/" + rel


def part(sheet, box, rel, scale=1.0, flip=False, **kw):
    """Extract one part. Returns (rgba_out, offset_in_sheet, scale) and records texture path."""
    x0, y0, x1, y1 = box
    pad = 6
    crop = sheet[max(y0 - pad, 0):y1 + pad, max(x0 - pad, 0):x1 + pad]
    c = clean(crop, **kw)
    c, (tx, ty) = trim(c)
    off = (max(x0 - pad, 0) + tx, max(y0 - pad, 0) + ty)
    if flip:
        c = c[:, ::-1]
    c = resample(c, scale)
    return c, off, scale


def mask_of(rgba, t=0.5):
    return rgba[..., 3] > t


def top_center(m, frac=0.04):
    ys = np.where(m.any(1))[0]
    y0 = ys.min()
    band = m[y0:y0 + max(2, int((ys.max() - y0) * frac))]
    xs = np.where(band.any(0))[0]
    return float((xs.min() + xs.max()) / 2), float(y0)


def bottom_center(m, frac=0.04):
    ys = np.where(m.any(1))[0]
    y1 = ys.max()
    band = m[y1 - max(2, int((y1 - ys.min()) * frac)):y1 + 1]
    xs = np.where(band.any(0))[0]
    return float((xs.min() + xs.max()) / 2), float(y1)


def row_extent(m, y):
    xs = np.where(m[int(y)])[0]
    return (float(xs.min()), float(xs.max())) if len(xs) else (0.0, 0.0)


def colour_centroid(rgba, pred):
    m = pred(rgba) & mask_of(rgba)
    lab, n = ndi.label(m)
    if n == 0:
        return None
    sizes = ndi.sum(m, lab, range(1, n + 1))
    big = lab == (1 + int(np.argmax(sizes)))
    ys, xs = np.where(big)
    return float(xs.mean()), float(ys.mean()), big


# ---------------------------------------------------------------------------------------------- arm strips

def arm_strip(rgba, shoulder, wrist, n=48):
    """Trace the medial axis of an arm mask from `shoulder` to `wrist` (pixel coords), return
    [[x, y, wl, wr], ...] (centre line + half widths to each side of the travel direction) and elbow index."""
    m = mask_of(rgba, 0.5)
    m = ndi.binary_closing(m, iterations=2)
    m = ndi.binary_fill_holes(m)
    sk = skeletonize(m)
    dt = ndi.distance_transform_edt(m)
    ys, xs = np.where(sk)
    pts = np.stack([xs, ys], 1).astype(float)

    def nearest(p):
        d = np.hypot(pts[:, 0] - p[0], pts[:, 1] - p[1])
        return pts[int(np.argmin(d))]
    a, b = nearest(shoulder), nearest(wrist)
    cost = np.where(sk, 1.0, 1e4)
    path, _ = route_through_array(cost, (int(a[1]), int(a[0])), (int(b[1]), int(b[0])), fully_connected=True, geometric=True)
    path = np.array([[p[1], p[0]] for p in path], float)
    # extend to the actual endpoints, smooth, resample by arc length
    path = np.vstack([[shoulder], path, [wrist]])
    for _ in range(6):
        path[1:-1] = (path[:-2] + 2 * path[1:-1] + path[2:]) / 4.0
    seg = np.hypot(*np.diff(path, axis=0).T)
    s = np.concatenate([[0], np.cumsum(seg)])
    ts = np.linspace(0, s[-1], n)
    cx = np.interp(ts, s, path[:, 0])
    cy = np.interp(ts, s, path[:, 1])
    c = np.stack([cx, cy], 1)
    tang = np.gradient(c, axis=0)
    tang /= np.linalg.norm(tang, axis=1, keepdims=True) + 1e-6
    nrm = np.stack([-tang[:, 1], tang[:, 0]], 1)        # +90 deg (screen coords)
    out = []
    H, W = m.shape
    for i in range(n):
        ws = []
        for sgn in (-1, 1):
            r = 0.0
            while r < 400:
                x, y = c[i] + nrm[i] * sgn * (r + 1)
                if not (0 <= int(x) < W and 0 <= int(y) < H) or not m[int(y), int(x)]:
                    break
                r += 1
            ws.append(r + 2.0)
        out.append([float(c[i, 0]), float(c[i, 1]), ws[0], ws[1]])
    # cap width spikes (band edges / glove remnants measured along the cut) at the forearm's typical width
    wn = np.array([o[2] for o in out]); wp = np.array([o[3] for o in out])
    lo_i, hi_i = int(n * 0.45), int(n * 0.85)
    capn, capp = np.median(wn[lo_i:hi_i]) * 1.2, np.median(wp[lo_i:hi_i]) * 1.2
    for i in range(int(n * 0.45), n):
        out[i][2] = float(min(out[i][2], capn))
        out[i][3] = float(min(out[i][3], capp))
    # wrist end: symmetric, tapering slightly (it disappears under the glove; asymmetric ends poke out)
    for i in range(int(n * 0.7), n):
        k = (i - n * 0.7) / max(n * 0.3, 1)
        avg = (out[i][2] + out[i][3]) * 0.5
        out[i][2] = float(out[i][2] * (1 - k) + avg * k * 0.9)
        out[i][3] = float(out[i][3] * (1 - k) + avg * k * 0.9)
    # elbow = the sample furthest from the straight shoulder-wrist chord
    chord = np.array(wrist) - np.array(shoulder)
    cn = np.array([-chord[1], chord[0]]) / (np.linalg.norm(chord) + 1e-6)
    dev = np.abs((c - np.array(shoulder)) @ cn)
    elbow = int(np.clip(np.argmax(dev[3:-3]) + 3, n * 0.3, n * 0.7))
    if dev.max() < 6.0:
        elbow = n // 2
    return out, elbow


def debug_strip(rgba, strip, elbow, path):
    if not DEBUG:
        return
    im = Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), "RGBA")
    bg = Image.new("RGBA", im.size, (40, 150, 40, 255))
    bg.alpha_composite(im)
    d = ImageDraw.Draw(bg)
    c = [(p[0], p[1]) for p in strip]
    d.line(c, fill=(255, 0, 255, 255), width=2)
    for i, p in enumerate(strip):
        if i + 1 < len(strip):
            t = np.array(strip[i + 1][:2]) - np.array(p[:2])
        t = t / (np.linalg.norm(t) + 1e-6)
        nx, ny = -t[1], t[0]
        d.line([(p[0] - nx * p[2], p[1] - ny * p[2]), (p[0] + nx * p[3], p[1] + ny * p[3])], fill=(255, 255, 0, 160), width=1)
    e = strip[elbow]
    d.ellipse([e[0] - 5, e[1] - 5, e[0] + 5, e[1] + 5], outline=(255, 0, 0, 255), width=2)
    os.makedirs(DEBUG, exist_ok=True)
    bg.save(os.path.join(DEBUG, path.replace("/", "_")))


def record_part(name, tex, size, pivots, scale_src):
    manifest["parts"][name] = {"tex": tex, "size": [int(size[1]), int(size[0])], "src_scale": scale_src,
                               "pivots": {k: [round(v[0], 1), round(v[1], 1)] for k, v in pivots.items()}}


# ---------------------------------------------------------------------------------------------- characters

def is_yellow(rgba):
    r, g, b = rgba[..., 0], rgba[..., 1], rgba[..., 2]
    return (r > 0.6) & (g > 0.72 * r) & (b < 0.45) & (r - b > 0.35)


def is_white(rgba):
    r, g, b = rgba[..., 0], rgba[..., 1], rgba[..., 2]
    return (r > 0.72) & (g > 0.70) & (b > 0.62) & ((np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)) < 0.22)


def is_glove_purple(rgba):
    r, g, b = rgba[..., 0], rgba[..., 1], rgba[..., 2]
    return (b > g + 0.04) & (r > g + 0.02) & (r < 0.75)


def is_glove_red(rgba):
    r, g, b = rgba[..., 0], rgba[..., 1], rgba[..., 2]
    return (r > 0.55) & (r > g * 1.7) & (r > b * 1.7)


def build_arm(sheet, box, name, band_pred, glove_pred, scale=1.0, flip=False, elbow_frac=None, end_at_band_start=False):
    c, off, s = part(sheet, box, f"{name}.png", scale=scale, flip=flip)
    m = mask_of(c)
    ys = np.where(m.any(1))[0]
    # shoulder: centre of the top 14% of the arm
    top = m[ys.min():ys.min() + int((ys.max() - ys.min()) * 0.14)]
    yy, xx = np.where(top)
    joint = (float(xx.mean()), float(yy.mean() + ys.min()))
    # the strip starts at the very top of the shoulder dome so the cap keeps its round silhouette;
    # `cap` (texture px) is how far above the joint that is
    row = np.where(m[ys.min() + 2])[0]
    shoulder = (float((row.min() + row.max()) / 2.0) if len(row) else joint[0], float(ys.min() + 1))
    cap = math.hypot(joint[0] - shoulder[0], joint[1] - shoulder[1])
    band = colour_centroid(c, band_pred)
    bx, by, bmask = band
    # arm axis: shoulder -> band. Everything beyond the far edge of the band is glove (drawn as its own sprite).
    d = np.array([bx - shoulder[0], by - shoulder[1]]); d /= np.linalg.norm(d) + 1e-6
    H, W = m.shape
    yy, xx = np.mgrid[0:H, 0:W]
    proj = (xx - shoulder[0]) * d[0] + (yy - shoulder[1]) * d[1]
    bproj = proj[bmask]
    b_far = float(np.percentile(bproj, 97))
    b_near = float(np.percentile(bproj, 3))
    # wrist sits just inside the far edge of the band (or its near edge when the glove sprite has its own cuff)
    if end_at_band_start:
        b_far = b_near + (b_far - b_near) * 0.12
    t_w = b_far - 4.0
    sel = bmask & (np.abs(proj - t_w) < 6)
    ys_, xs_ = np.where(sel) if sel.any() else np.where(bmask)
    wrist = (float(xs_.mean()), float(ys_.mean()))
    tex = c.copy()
    tex[..., 3] *= smoothstep(b_far + 3.0, b_far - 3.0, proj)
    gm = glove_pred(c) & m & (proj > b_near)
    gm = ndi.binary_dilation(gm, iterations=5)
    tex[..., 3] *= ~gm
    manifest.setdefault("band", {})[name] = [round(b_near, 1), round(b_far, 1)]
    # drop stray specks left by the cut
    lab, n = ndi.label(tex[..., 3] > 0.3)
    if n > 1:
        sizes = ndi.sum(tex[..., 3] > 0.3, lab, range(1, n + 1))
        keep = ndi.binary_dilation(lab == 1 + int(np.argmax(sizes)), iterations=2)
        tex[..., 3] *= keep
    strip, elbow = arm_strip(tex, shoulder, wrist)
    if elbow_frac is not None:
        elbow = int(round(elbow_frac * (len(strip) - 1)))
    path = save(tex, f"{name}.png")
    manifest["strips"][name] = {"tex": path, "size": [tex.shape[1], tex.shape[0]], "src_scale": s, "cap": round(cap, 1),
                                "pts": [[round(v, 1) for v in p] for p in strip], "elbow": elbow}
    debug_strip(tex, strip, elbow, f"strip_{name}.png")
    return strip


def build_glove(sheet, box, name, cuff_pred, scale=1.0, flip=False):
    c, off, s = part(sheet, box, f"{name}.png", scale=scale, flip=flip)
    m = mask_of(c)
    ys, xs = np.where(m)
    centre = (float(xs.mean()), float(ys.mean()))
    cuff = colour_centroid(c, cuff_pred)
    cuff_pt = (cuff[0], cuff[1]) if cuff is not None else (centre[0], float(ys.min()))
    path = save(c, f"{name}.png")
    record_part(name, path, c.shape, {"center": centre, "cuff": cuff_pt}, s)


def build_bruno(P):
    B = load("approved/bruno/bruno_animation_components.png")
    # --- torso (front). Erase the biceps stubs below the deltoids so the skinned arms own that space.
    x0, y0, x1, y1 = 226, 7, 521, 254
    crop_h, crop_w = y1 - y0 + 12, x1 - x0 + 12
    er = np.zeros((crop_h, crop_w), np.float32)
    yy, xx = np.mgrid[0:crop_h, 0:crop_w]
    sx, sy = xx + x0 - 6, yy + y0 - 6
    for cx, sgn in ((284.0, -1), (470.0, 1)):
        side = (sx - cx) * sgn
        er = np.maximum(er, smoothstep(-3, 4, side) * smoothstep(128, 146, sy))
    c = clean(B[y0 - 6:y1 + 6, x0 - 6:x1 + 6], erase=er)
    c, (tx, ty) = trim(c)
    m = mask_of(c)
    neck_x, neck_top = top_center(m)
    waist = bottom_center(m)
    h = waist[1] - neck_top
    # neck base: where the neck widens into the traps
    neck_base_y = neck_top
    for y in range(int(neck_top), int(neck_top + h * 0.4)):
        l, r = row_extent(m, y)
        if r - l > 0.55 * m.shape[1]:
            neck_base_y = y
            break
    sh_y = neck_base_y + h * 0.13
    l, r = row_extent(m, sh_y + h * 0.10)
    path = save(c, "bruno/torso.png")
    record_part("bruno_torso", path, c.shape, {"neck": (neck_x, neck_base_y), "waist": waist,
                "shoulder_l": (l + (r - l) * 0.15, sh_y), "shoulder_r": (r - (r - l) * 0.15, sh_y), "neck_top": (neck_x, neck_top)}, 1.0)
    # --- shorts + legs
    for name, box in (("bruno/shorts", (217, 576, 458, 739)),):
        c, off, s = part(B, box, name + ".png")
        m = mask_of(c)
        record_part("bruno_shorts", save(c, name + ".png"), c.shape, {"waist": top_center(m)}, s)
    for name, box in (("bruno/leg_l", (361, 751, 490, 1017)), ("bruno/leg_r", (502, 750, 616, 1020))):
        c, off, s = part(B, box, name + ".png")
        m = mask_of(c)
        record_part(name.replace("/", "_"), save(c, name + ".png"), c.shape, {"hip": top_center(m), "foot": bottom_center(m)}, s)
    # --- arms (skinned strips) + gloves
    build_arm(B, (232, 262, 401, 566), "bruno/arm_l", is_yellow, is_glove_purple, elbow_frac=0.52, end_at_band_start=True)
    build_arm(B, (909, 254, 1053, 567), "bruno/arm_r", is_yellow, is_glove_purple, elbow_frac=0.52, end_at_band_start=True)
    build_glove(B, (562, 377, 674, 489), "bruno/glove_l", is_yellow)
    build_glove(B, (677, 377, 784, 490), "bruno/glove_r", is_yellow)
    # --- expression heads from the high-res strip (neck fades out into the torso's neck)
    S = load("approved/bruno/bruno_expression_strip.png")
    build_heads(S, "bruno", ["confident", "focused", "angry", "hurt", "stunned"], head_scale=0.5)


def column_cells(sheet, n):
    a = sheet[..., 3] > 0.5
    col = a.sum(0).astype(float)
    W = sheet.shape[1]
    cuts = [0]
    for k in range(1, n):
        guess = int(W * k / n)
        lo, hi = guess - int(W / n * 0.25), guess + int(W / n * 0.25)
        cuts.append(lo + int(np.argmin(col[lo:hi])))
    cuts.append(W)
    return [(cuts[i], cuts[i + 1]) for i in range(n)]


def build_heads(S, who, names, head_scale):
    cells = column_cells(S, len(names))
    for (cx0, cx1), nm in zip(cells, names):
        crop = S[:, cx0:cx1]
        c = clean(crop, keep="largest")
        c, (tx, ty) = trim(c, pad=2)
        m = mask_of(c)
        H = m.shape[0]
        ys = np.where(m.any(1))[0]
        # neck: narrowest row in the 55..85% band (below the jaw, above the traps)
        best, best_y = 1e9, int(H * 0.75)
        widths = []
        for y in range(int(H * 0.55), int(H * 0.86)):
            l, r = row_extent(m, y)
            widths.append((r - l, y))
        if widths:
            best, best_y = min(widths)
        # fade the neck out below the narrowest point (it blends into the torso's own neck)
        yy = np.arange(H)[:, None]
        fade = 1.0 - smoothstep(best_y - 4, best_y + 46, yy)
        c[..., 3] *= fade[:, :]
        c, (tx2, ty2) = trim(c, pad=2)
        l, r = row_extent(mask_of(c, 0.3), min(best_y - ty2, c.shape[0] - 1))
        neck = ((l + r) / 2.0, float(best_y - ty2 + 20))
        c = resample(c, head_scale)
        neck = (neck[0] * head_scale, neck[1] * head_scale)
        m2 = mask_of(c)
        ys, xs = np.where(m2)
        path = save(c, f"{who}/head_{nm}.png")
        manifest["heads"].setdefault(who, {})[nm] = {"tex": path, "size": [c.shape[1], c.shape[0]], "neck": [round(neck[0], 1), round(neck[1], 1)],
                                                     "top": float(ys.min()), "src_scale": head_scale, "width": float(xs.max() - xs.min())}


def build_kid(P):
    K = load("approved/kid/kid_animation_components.png")
    up = 1.5           # the Kid's sheet parts are small: resample up (Lanczos + light unsharp)
    # torso (back)
    c, off, s = part(K, (815, 227, 990, 388), "kid/torso_back.png", scale=up)
    m = mask_of(c)
    neck_x, neck_top = top_center(m)
    waist = bottom_center(m)
    h = waist[1] - neck_top
    neck_base_y = neck_top
    for y in range(int(neck_top), int(neck_top + h * 0.4)):
        l, r = row_extent(m, y)
        if r - l > 0.5 * m.shape[1]:
            neck_base_y = y
            break
    sh_y = neck_base_y + h * 0.22
    l, r = row_extent(m, sh_y)
    record_part("kid_torso", save(c, "kid/torso_back.png"), c.shape, {"neck": (neck_x, neck_base_y), "waist": waist,
                "shoulder_l": (l + (r - l) * 0.12, sh_y), "shoulder_r": (r - (r - l) * 0.12, sh_y), "neck_top": (neck_x, neck_top)}, s)
    # shorts (back)
    c, off, s = part(K, (780, 404, 885, 526), "kid/shorts_back.png", scale=up)
    record_part("kid_shorts", save(c, "kid/shorts_back.png"), c.shape, {"waist": top_center(mask_of(c))}, s)
    # head from behind: curly hair ball + headband band + knot/tails composed in the runtime rig
    c, off, s = part(K, (1379, 225, 1525, 361), "kid/hair_back.png", scale=up)
    m = mask_of(c)
    ys, xs = np.where(m)
    record_part("kid_hair_back", save(c, "kid/hair_back.png"), c.shape, {"center": (float(xs.mean()), float(ys.mean())), "bottom": bottom_center(m)}, s)
    c, off, s = part(K, (1245, 291, 1372, 341), "kid/band.png", scale=up)
    m = mask_of(c)
    ys, xs = np.where(m)
    record_part("kid_band", save(c, "kid/band.png"), c.shape, {"center": (float(xs.mean()), float(ys.mean()))}, s)
    # the knot + tails: left end of the long headband piece
    c, off, s = part(K, (1170, 227, 1240, 336), "kid/knot.png", scale=up)
    m = mask_of(c)
    ys, xs = np.where(m)
    record_part("kid_knot", save(c, "kid/knot.png"), c.shape, {"knot": top_center(m), "center": (float(xs.mean()), float(ys.mean()))}, s)
    # arms (the same straight-ish guard arm, mirrored for the right side) + gloves
    build_arm(K, (994, 227, 1133, 451), "kid/arm_l", is_white, is_glove_red, scale=up)
    build_arm(K, (994, 227, 1133, 451), "kid/arm_r", is_white, is_glove_red, scale=up, flip=True)
    build_glove(K, (1013, 453, 1090, 525), "kid/glove_l", is_white, scale=up)
    build_glove(K, (1096, 455, 1174, 525), "kid/glove_r", is_white, scale=up)


def build_portraits(P):
    for who, names in (("bruno", ["confident", "focused", "angry", "hurt", "stunned"]), ("kid", ["confident", "focused", "surprised", "injured", "exhausted"])):
        S = load(f"approved/{who}/{who}_expression_strip.png")
        cells = column_cells(S, 5)
        for (cx0, cx1), nm in zip(cells, names):
            c = clean(S[:, cx0:cx1], keep="largest")
            c, _ = trim(c, pad=2)
            # square portrait: head + top of the neck
            w = c.shape[1]
            side = min(w, c.shape[0])
            c = c[:side, :]
            target = 192
            c = resample(c, target / side)
            p = save(c, f"portraits/{who}_{nm}.png")
            manifest["portraits"].setdefault(who, {})[nm] = p


# ---------------------------------------------------------------------------------------------- effects

FX = {
    "impact_yellow": (28, 56, 186, 193), "impact_orange": (215, 56, 373, 194), "impact_red": (393, 27, 557, 196),
    "impact_dust": (563, 33, 754, 196), "spark_blue": (566, 880, 692, 994), "spark_orange": (719, 879, 836, 995),
    "spark_red": (862, 878, 984, 995), "dizzy_0": (34, 491, 188, 574), "dizzy_1": (205, 482, 374, 571),
    "dizzy_2": (396, 470, 568, 583), "dizzy_3": (586, 459, 777, 591), "blood_0": (799, 272, 946, 391),
    "blood_1": (948, 294, 1044, 398), "sweat_splash": (1252, 306, 1371, 393), "dust_cloud": (1373, 248, 1532, 398),
    "ground_burst": (838, 485, 1079, 577), "dust_low": (1094, 492, 1279, 582), "dust_swirl": (1301, 452, 1517, 584),
    "txt_counter": (18, 659, 229, 779), "txt_combo": (238, 646, 439, 776), "txt_ko": (448, 631, 667, 784),
    "txt_round": (717, 661, 970, 771), "txt_fight": (987, 625, 1236, 786), "txt_knockout": (1227, 615, 1529, 789),
    "trail_white": (27, 270, 279, 410), "trail_blue": (267, 261, 522, 410), "trail_red": (511, 251, 755, 400),
    "bar_green": (24, 872, 495, 911), "bar_yellow": (24, 922, 491, 960), "bar_red": (24, 971, 496, 1010),
    "drops": (1172, 268, 1242, 392), "stars": (1371, 48, 1526, 176), "excl": (1195, 67, 1251, 177),
}
FX_SCALE = {"txt_round": 0.8, "txt_fight": 0.8, "txt_knockout": 0.8, "txt_ko": 0.8, "txt_counter": 0.7, "txt_combo": 0.7,
            "bar_green": 1.0, "bar_yellow": 1.0, "bar_red": 1.0}


def build_fx(P):
    E = load("approved/effects/boxing_combat_effects.png")
    for name, box in FX.items():
        keep = "all" if name.startswith(("dizzy", "blood", "drops", "stars", "trail", "txt", "sweat")) else "largest"
        lo, hi = (0.25, 0.8) if not name.startswith(("impact", "spark")) else (0.12, 0.7)
        c, off, s = part(E, box, f"fx/{name}.png", scale=FX_SCALE.get(name, 0.75), keep=keep, lo=lo, hi=hi, min_area=60)
        p = save(c, f"fx/{name}.png")
        manifest["fx"][name] = {"tex": p, "size": [c.shape[1], c.shape[0]]}


def build_overlays(P):
    """Damage-sheet 'common overlays' painted on paper -> multiply textures (pixel / local paper colour)."""
    D = load("approved/damage/fighter_damage_overlays.png")
    boxes = {"bruise_purple": (1282, 640, 1410, 800), "bruise_red": (1415, 640, 1530, 800), "scratch": (1158, 640, 1280, 800),
             "blood_drip": (1012, 640, 1150, 810), "scrape": (1110, 815, 1215, 990), "cut": (1012, 815, 1105, 990)}
    for name, (x0, y0, x1, y1) in boxes.items():
        crop = D[y0:y1, x0:x1, :3]
        # paper estimate: bright percentile of the crop border
        border = np.concatenate([crop[:6].reshape(-1, 3), crop[-6:].reshape(-1, 3), crop[:, :6].reshape(-1, 3), crop[:, -6:].reshape(-1, 3)])
        paper = np.percentile(border, 70, axis=0)
        mul = np.clip(crop / (paper + 1e-4), 0, 1)
        # vignette so cell borders never print
        H, W = mul.shape[:2]
        yy, xx = np.mgrid[0:H, 0:W]
        r = np.hypot((xx - W / 2) / (W / 2), (yy - H / 2) / (H / 2))
        k = 1.0 - smoothstep(0.65, 0.98, r)
        mul = 1.0 - (1.0 - mul) * k[..., None]
        rgba = np.dstack([mul, np.ones((H, W))])
        rgba = resample(rgba, 0.6)
        p = save(rgba, f"overlays/{name}.png")
        manifest["fx"]["ov_" + name] = {"tex": p, "size": [rgba.shape[1], rgba.shape[0]]}


# ---------------------------------------------------------------------------------------------- arena

# Ring geometry measured on approved/arena/arena_ring_background.png (1672x941), centre line + thickness.
ROPES = [  # (points, half_thickness)
    ([(357, 392), (1322, 391)], 9), ([(357, 451), (1322, 451)], 9), ([(357, 511), (1322, 511)], 9), ([(357, 569), (1322, 569)], 9),
    ([(0, 368), (280, 388)], 12), ([(0, 456), (280, 451)], 13), ([(0, 553), (280, 512)], 17), ([(0, 652), (280, 572)], 18),
    ([(1400, 390), (1672, 362)], 15), ([(1400, 450), (1672, 465)], 15), ([(1400, 512), (1672, 560)], 18), ([(1400, 572), (1672, 650)], 19),
]
POSTS = [(203, 336, 282, 690), (263, 330, 360, 616), (1316, 330, 1421, 616), (1412, 336, 1478, 690)]
CANVAS = [(0, 805), (278, 645), (360, 612), (1316, 612), (1420, 640), (1672, 772), (1672, 941), (0, 941)]


def build_arena(P):
    src = Image.open(os.path.join(PACK, "approved/arena/arena_ring_background.png")).convert("RGB")
    W, H = src.size
    ring = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(ring)
    for pts, ht in ROPES:
        d.line(pts, fill=255, width=int(ht * 2 + 6))
    for (x0, y0, x1, y1) in POSTS:
        d.rounded_rectangle((x0, y0, x1, y1), radius=18, fill=255)
    d.polygon(CANVAS, fill=255)
    ring = ring.filter(ImageFilter.GaussianBlur(1.6))
    # crowd motion weight: 0 in the rafters/lamps/flags, ramps in over the stands, 0 on the ring
    yy = np.arange(H)[:, None].repeat(W, 1).astype(float)
    xx = np.arange(W)[None, :].repeat(H, 0).astype(float)
    crowd = smoothstep(205, 300, yy) * (1 - smoothstep(600, 640, yy))
    crowd *= 1 - (np.array(ring).astype(float) / 255.0)
    out_w = 1600
    s = out_w / W
    # depth of field: soften the crowd a touch (the ring overlay layer stays sharp) so fighters pop
    soft = src.filter(ImageFilter.GaussianBlur(1.3))
    cmask = Image.fromarray((np.clip(crowd * 1.4, 0, 1) * 255).astype(np.uint8))
    src_bg = Image.composite(soft, src, cmask)
    bg = src_bg.resize((out_w, int(round(H * s))), Image.LANCZOS)
    os.makedirs(os.path.join(OUT, "arena"), exist_ok=True)
    bg.save(os.path.join(OUT, "arena/arena_bg.jpg"), quality=88, optimize=True)
    rgba = src.convert("RGBA")
    rgba.putalpha(ring)
    rgba = rgba.resize(bg.size, Image.LANCZOS)
    rgba.save(os.path.join(OUT, "arena/arena_ring.png"), optimize=True)
    cm = Image.fromarray((np.clip(crowd, 0, 1) * 255).astype(np.uint8)).resize((out_w // 4, bg.size[1] // 4), Image.BILINEAR)
    cm.save(os.path.join(OUT, "arena/crowd_mask.png"), optimize=True)
    manifest["arena"] = {"bg": "res://assets/hybrid/arena/arena_bg.jpg", "ring": "res://assets/hybrid/arena/arena_ring.png",
                         "crowd_mask": "res://assets/hybrid/arena/crowd_mask.png", "size": [bg.size[0], bg.size[1]],
                         "lamps": [[round(x * s, 1), round(y * s, 1)] for x, y in ((836, 40), (608, 74), (1052, 74), (465, 196), (1197, 196))],
                         "canvas_y": round(612 * s, 1), "src_scale": s}
    if DEBUG:
        dbg = src.convert("RGBA")
        ov = Image.new("RGBA", src.size, (255, 0, 255, 0))
        ov.putalpha(ring.point(lambda v: v // 2))
        dbg.alpha_composite(ov)
        dbg.save(os.path.join(DEBUG, "arena_ring_mask.png"))


# ---------------------------------------------------------------------------------------------- emit

def emit():
    os.makedirs(os.path.dirname(MANIFEST_GD), exist_ok=True)
    body = json.dumps(manifest, indent=1)
    with open(MANIFEST_GD, "w") as f:
        f.write("# GENERATED by tools/art/build_hybrid_assets.py - do not edit by hand.\n")
        f.write("# Measured pivots / skinned-strip centre lines for the illustrated rig (pixel coords of each texture).\n")
        f.write("class_name HybridManifest\nextends RefCounted\n\nconst DATA := " + body.replace("true", "true").replace("null", "null") + "\n")


if __name__ == "__main__":
    if not PACK:
        sys.exit(__doc__)
    build_arena(PACK)
    build_bruno(PACK)
    build_kid(PACK)
    build_portraits(PACK)
    build_fx(PACK)
    build_overlays(PACK)
    emit()
    total = 0
    for dp, _, fs in os.walk(OUT):
        for f in fs:
            total += os.path.getsize(os.path.join(dp, f))
    print(f"assets written: {total / 1024:.0f} KiB -> {OUT}")
