"""Stair step of a shadow edge measured along the edge's own normal, for 4.11.

    xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
      --resolution 1280x720 --script res://scripts/dev/shadow_step.gd -- yaw0700 old 9.0 420 45
    python3 scripts/dev/measure_shadow_step.py /tmp/shadow_yaw0700.png

Measured on 9 December with the 4096 map over 120 m, a 9 m wall and the camera ten metres above the
edge: 06:30 no visible edge at all (the frame is flat to a level, so the shadow at 6.5 degrees is not
an edge on the pavement), 07:00 0.13 px, 08:00 0.33 px, 09:00 0.30 px with the wall yawed and 0.66 px
with it square to the sun. Every hour that has an edge is under one screen pixel.

The edge is straight, so the picture is fitted to a line first, then the luminance is sampled along
the normal at one-pixel spacing and the midpoint crossing gives the edge's sub-pixel position at
each station. A shadow map quantises that position to its texel grid, so the positions sit still and
then jump by one texel's worth of pixels; the jumps are the stair step.
"""
import sys
import numpy as np
from PIL import Image

def lum(path):
    a = np.asarray(Image.open(path).convert('RGB'), dtype=np.float32)
    return 0.2126*a[:,:,0] + 0.7152*a[:,:,1] + 0.0722*a[:,:,2]

def sample(L, y, x):
    h, w = L.shape
    x0, y0 = int(np.floor(x)), int(np.floor(y))
    if x0 < 0 or y0 < 0 or x0 >= w-1 or y0 >= h-1:
        return np.nan
    fx, fy = x - x0, y - y0
    return (L[y0, x0]*(1-fx)*(1-fy) + L[y0, x0+1]*fx*(1-fy)
            + L[y0+1, x0]*(1-fx)*fy + L[y0+1, x0+1]*fx*fy)

def fit_edge(L, window=None, rows=None):
    """Robust straight-line fit of the strongest vertical-ish edge, as x = a*y + b."""
    h, w = L.shape
    lo, hi = window if window else (2, w-3)
    rows = list(range(h)) if rows is None else list(rows)
    pts = []
    for y in rows:
        seg = L[y, lo:hi]
        g = np.abs(np.diff(seg))
        if g.size == 0 or g.max() < 1.0:
            continue
        pts.append((y, int(np.argmax(g)) + lo + 0.5, float(g.max())))
    if len(pts) < 40:
        return None
    pts = np.array(pts, dtype=np.float64)
    y, x = pts[:,0], pts[:,1]
    a, b = np.polyfit(y, x, 1)
    for _ in range(4):
        resid = np.abs(x - (a*y + b))
        keep = resid <= max(2.0, 3.0*np.median(resid))
        if keep.sum() < 20:
            return None
        a, b = np.polyfit(y[keep], x[keep], 1)
        y, x = y[keep], x[keep]
    return a, b, int(keep.sum())

def normal_profile_positions(L, a, b, span=8.0, step=1.0, stations=400):
    """Sub-pixel edge position along the normal, at one-pixel stations down the fitted line."""
    h, w = L.shape
    # direction along the edge and its normal, in pixels
    u = np.array([a, 1.0]); u /= np.linalg.norm(u)
    n = np.array([u[1], -u[0]])
    if n[0] < 0:
        n = -n
    # walk the line from top to bottom of the frame
    ts = np.linspace(0, h-1, stations)
    out = []
    for t in ts:
        y0 = t; x0 = a*t + b
        prof = np.array([sample(L, y0 + n[1]*s, x0 + n[0]*s) for s in np.arange(-span, span+0.25, 0.5)])
        if np.isnan(prof).any():
            continue
        lo, hi = np.percentile(prof, 5), np.percentile(prof, 95)
        if hi - lo < 3.0:
            continue
        mid = 0.5*(lo+hi)
        s = np.arange(-span, span+0.25, 0.5)
        cross = None
        for i in range(1, len(prof)):
            if (prof[i-1]-mid) * (prof[i]-mid) < 0:
                f = (prof[i-1]-mid)/(prof[i-1]-prof[i])
                cross = s[i-1] + f*0.5
                break
        if cross is not None:
            out.append(cross)
    return np.array(out)

def report(path, window=None):
    L = lum(path)
    fit = fit_edge(L, window)
    if fit is None:
        print(f"{path}: no straight edge found, lum {L.min():.0f}-{L.max():.0f}")
        return None
    a, b, inliers = fit
    pos = normal_profile_positions(L, a, b)
    if len(pos) < 50:
        print(f"{path}: fitted a={a:+.2f} on {inliers} rows but only {len(pos)} stations read")
        return None
    d = np.abs(np.diff(pos))
    t = np.arange(len(pos), dtype=np.float64)
    A = np.vstack([t, np.ones_like(t)]).T
    coef, *_ = np.linalg.lstsq(A, pos, rcond=None)
    resid = pos - A @ coef
    moves = d[d > 0.05]
    print(f"{path}: slope={a:+.2f} inliers={inliers} stations={len(pos)} still={100*np.sum(d<=0.05)/len(d):.0f}% "
          f"moves={len(moves)} median={np.median(moves) if len(moves) else 0:.2f} "
          f"p90={np.percentile(moves,90) if len(moves) else 0:.2f} max={d.max():.2f} "
          f"resid_pp={resid.max()-resid.min():.2f} rms={np.sqrt((resid**2).mean()):.2f}")
    return {"max_move": float(d.max()), "resid_pp": float(resid.max()-resid.min())}

if __name__ == "__main__":
    for p in sys.argv[1:]:
        report(p)
