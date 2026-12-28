"""Schritt 2: baut aus Höhenmodell und OpenStreetMap-Ebenen die NRW-Karte des Spiels.

    <python mit rasterio, numpy, scipy, pillow> tools/map/2_build.py <Ordner mit *.geojsonl und dem/> <Zielordner data/nrw>

Koordinaten im Spiel: x = Osten, z = Süden (m), Mitte 51,43° N 7,665° O, transversale
Mercatorprojektion, Maßstab 1:1. Karte 256 x 256 km.
Daten: Copernicus DEM GLO-30 (c) DLR e.V. / Airbus, OpenStreetMap-Mitwirkende (ODbL).
"""
import glob
import gzip
import json
import math
import os
import re
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw
from rasterio.crs import CRS
from rasterio.enums import Resampling
from rasterio.features import rasterize
from rasterio.transform import from_origin
from rasterio.warp import reproject, transform
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
import rasterio

SRC, OUT = sys.argv[1], sys.argv[2]
LAT0, LON0 = 51.43, 7.665
GEO = CRS.from_epsg(4326)
PLANE = CRS.from_string(f"+proj=tmerc +lat_0={LAT0} +lon_0={LON0} +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m")
HALF = 128000.0
SIZE = 2 * HALF
CELL = 125.0
RES = int(SIZE / CELL)          # Höhen: 2049 x 2049 Gitterpunkte
COVER = 4096                    # Bodenbedeckung: 62,5 m je Bildpunkt
FINE = COVER * 4                # Rasterung mit 15,6 m, danach gemittelt
TILE = 8000.0

# Stützpunkte auf dem Kamm des Teutoburger Waldes, von Bevergern bis zum Velmerstot
KAMM = [(52.283, 7.575), (52.262, 7.655), (52.245, 7.725), (52.221, 7.805), (52.200, 7.880), (52.187, 7.960),
        (52.180, 8.045), (52.158, 8.105), (52.128, 8.180), (52.103, 8.262), (52.085, 8.320), (52.066, 8.385),
        (52.042, 8.440), (52.014, 8.500), (51.985, 8.590), (51.957, 8.665), (51.930, 8.755), (51.911, 8.838),
        (51.884, 8.890), (51.862, 8.925), (51.838, 8.947)]
KRAFTWERKE = [(50.9935, 6.6690, 5), (51.0375, 6.6130, 6), (50.8385, 6.3225, 4), (51.6725, 7.7215, 2), (51.6020, 7.4540, 2), (51.8400, 6.9900, 0)]
WAHRZEICHEN = [
    ("Kölner Dom", 50.94129, 6.95817, "dom"), ("Hermannsdenkmal", 51.91155, 8.83948, "hermann"),
    ("Rheinturm", 51.21796, 6.76169, "tower"), ("Florianturm", 51.49690, 7.47690, "tower"),
    ("Colonius", 50.94694, 6.93194, "tower"), ("Gasometer Oberhausen", 51.49389, 6.87056, "gasometer"),
    ("Zeche Zollverein", 51.48639, 7.04500, "zeche"), ("Tetraeder Bottrop", 51.52630, 6.95940, "tetra"),
    ("Veltins-Arena", 51.55455, 7.06762, "arena"), ("Westfalenstadion", 51.49257, 7.45184, "stadion"),
    ("Kaiser-Wilhelm-Denkmal", 52.23870, 8.90610, "kaiser"), ("Drachenfels", 50.66530, 7.21000, "ruine"),
    ("Post Tower Bonn", 50.71610, 7.12970, "hochhaus"), ("Aachener Dom", 50.77470, 6.08390, "kirche"),
    ("Schloss Nordkirchen", 51.73300, 7.53450, "schloss"), ("Müngstener Brücke", 51.16060, 7.13330, "bruecke"),
    ("Externsteine", 51.86920, 8.91750, "felsen"), ("St.-Lamberti Münster", 51.96280, 7.62820, "kirche"),
]
KAMM_MIN, KAMM_MAX = 1040.0, 1400.0   # Kammhöhe im Spiel (m über Meer)
FUSS_LUV, FUSS_LEE = 4200.0, 5400.0   # Breite der Flanken (m): Südwestseite steiler


def lonlat(xs, ys):
    """Länge/Breite -> Spielkoordinaten (x Osten, z Süden)."""
    x, y = transform(GEO, PLANE, xs, ys)
    return np.asarray(x), -np.asarray(y)


def features(name):
    with open(os.path.join(SRC, name + ".geojsonl"), encoding="utf-8") as f:
        for line in f:
            line = line.strip("\x1e\n ")
            if line:
                yield json.loads(line)


# ---------------------------------------------------------------- Flächen

def _project_polygons(geoms):
    flat = [ring for g in geoms for ring in g]
    if not flat:
        return []
    n = [len(r) for r in flat]
    a = np.concatenate([np.asarray(r, dtype=float)[:, :2] for r in flat])
    x, z = lonlat(a[:, 0], a[:, 1])
    pts = np.stack([x, -z], 1)
    parts = np.split(pts, np.cumsum(n)[:-1])
    out, k = [], 0
    for g in geoms:
        out.append({"type": "Polygon", "coordinates": [p.tolist() for p in parts[k:k + len(g)]]})
        k += len(g)
    return out


def polygons(name, keep=lambda p: True):
    geoms = []
    for f in features(name):
        if not keep(f["properties"]):
            continue
        g = f["geometry"]
        geoms += g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]
    return _project_polygons(geoms)


def coverage(job):
    """Anteil 0..255 je Bildpunkt (COVER x COVER)."""
    name, kind = job
    keep = (lambda p: p.get("landuse") == "quarry") if kind == "quarry" else \
        ((lambda p: p.get("landuse") != "quarry") if kind == "industry" else (lambda p: True))
    shapes = polygons(name, keep)
    px = SIZE / FINE
    acc = rasterize(shapes, out_shape=(FINE, FINE), transform=from_origin(-HALF, HALF, px, px), fill=0, default_value=1, dtype="uint8")
    a = acc.reshape(COVER, 4, COVER, 4).sum(axis=(1, 3), dtype="uint16") * 255 // 16
    return kind, a.astype("uint8"), len(shapes)


# ---------------------------------------------------------------- Höhen

def load_heights():
    dst = np.full((RES + 1, RES + 1), np.nan, dtype="float32")
    t = from_origin(-HALF - CELL / 2, HALF + CELL / 2, CELL, CELL)
    for path in sorted(glob.glob(os.path.join(SRC, "dem", "*.tif"))):
        with rasterio.open(path) as ds:
            part = np.full_like(dst, np.nan)
            reproject(rasterio.band(ds, 1), part, dst_transform=t, dst_crs=PLANE, dst_nodata=np.nan, resampling=Resampling.average)
        dst = np.where(np.isnan(dst), part, np.where(np.isnan(part), dst, (dst + part) / 2))
    miss = np.isnan(dst)
    print("Höhen: Lücken", int(miss.sum()), "min/max", np.nanmin(dst), np.nanmax(dst))
    if miss.any():
        idx = ndi.distance_transform_edt(miss, return_distances=False, return_indices=True)
        dst = dst[tuple(idx)]
    return dst


def sample(a, x, z):
    return ndi.map_coordinates(a, [(np.asarray(z) + HALF) / CELL, (np.asarray(x) + HALF) / CELL], order=1, mode="nearest")


def crest_line(h):
    """Echte Kammlinie: höchste Punkte quer zur Stützlinie, ohne Sprünge (kürzester Weg)."""
    x, z = lonlat([p[1] for p in KAMM], [p[0] for p in KAMM])
    pts = np.stack([x, z], 1)
    seg = np.hypot(*np.diff(pts, axis=0).T)
    s = np.concatenate([[0], np.cumsum(seg)])
    u = np.arange(0, s[-1], 500.0)
    line = np.stack([np.interp(u, s, pts[:, 0]), np.interp(u, s, pts[:, 1])], 1)
    line = ndi.gaussian_filter1d(line, 3, axis=0, mode="nearest")
    d = np.gradient(line, axis=0)
    d /= np.hypot(d[:, 0], d[:, 1])[:, None]
    nrm = np.stack([-d[:, 1], d[:, 0]], 1)
    off = np.arange(-1800, 1801, 150.0)
    hs = ndi.gaussian_filter(h, 1.6)
    grid = np.stack([sample(hs, line[:, 0] + nrm[:, 0] * o, line[:, 1] + nrm[:, 1] * o) for o in off], 1)
    cost = -grid + 0.004 * np.abs(off)[None, :]
    jump = 0.10 * np.abs(off[:, None] - off[None, :])
    best = cost[0].copy()
    back = np.zeros(cost.shape, dtype=int)
    for i in range(1, len(cost)):
        tot = best[None, :] + jump
        back[i] = tot.argmin(1)
        best = tot.min(1) + cost[i]
    k = int(best.argmin())
    pick = [k]
    for i in range(len(cost) - 1, 0, -1):
        k = back[i][k]
        pick.append(k)
    pick = off[np.array(pick[::-1])]
    c = line + nrm * pick[:, None]
    return ndi.gaussian_filter1d(c, 1.5, axis=0, mode="nearest")


def raise_ridge(h, crest):
    """Hebt den Kamm auf über 1000 m. Gipfel und Pässe bleiben als Form erhalten."""
    seg = np.hypot(*np.diff(crest, axis=0).T)
    s = np.concatenate([[0], np.cumsum(seg)])
    u = np.arange(0, s[-1], 100.0)
    fine = np.stack([np.interp(u, s, crest[:, 0]), np.interp(u, s, crest[:, 1])], 1)
    smooth = ndi.gaussian_filter(h, 9.0)
    real = ndi.gaussian_filter1d(sample(ndi.gaussian_filter(h, 1.2), fine[:, 0], fine[:, 1]), 10)
    # Der echte Kamm steigt nach Südosten an: Gefälle herausnehmen, damit Pässe und Gipfel
    # überall zählen, dazu ein leichter Anstieg zum Velmerstot
    trend = ndi.gaussian_filter1d(real, 90)
    form = np.clip((real - trend) / 90.0, -1.0, 1.0)
    rise = np.linspace(0.0, 1.0, len(real))
    want = 1180.0 + 90.0 * rise + 130.0 * form
    want = np.clip(want, KAMM_MIN, KAMM_MAX)
    g = -HALF + np.arange(RES + 1) * CELL
    gx, gz = np.meshgrid(g, g)
    lim = FUSS_LEE + 500.0
    box = (gx > fine[:, 0].min() - lim) & (gx < fine[:, 0].max() + lim) & (gz > fine[:, 1].min() - lim) & (gz < fine[:, 1].max() + lim)
    q = np.stack([gx[box], gz[box]], 1)
    dist, idx = cKDTree(fine).query(q, distance_upper_bound=lim)
    ok = np.isfinite(dist)
    d = np.gradient(fine, axis=0)
    d /= np.hypot(d[:, 0], d[:, 1])[:, None]
    i = idx[ok]
    v = q[ok] - fine[i]
    side = d[i][:, 0] * v[:, 1] - d[i][:, 1] * v[:, 0]       # > 0: rechts der Laufrichtung (Südwesten)
    width = np.where(side > 0, FUSS_LUV, FUSS_LEE)
    t = np.clip(1.0 - dist[ok] / width, 0.0, 1.0)
    prof = t ** 1.35 * (0.35 + 0.65 * np.minimum(t * 2.2, 1.0))     # steil am Kamm, weich auslaufend
    base = h[box][ok]
    # Luvseite (Südwest) ruhig halten, damit der Hangaufwind durchgeht; Leeseite zerklüfteter
    calm = np.where(side > 0, -0.75, 1.4) * np.minimum(prof * 1.6, 1.0) * np.clip(dist[ok] / 700.0, 0.0, 1.0)
    rough = (base - smooth[box][ok]) * calm
    out = h.copy()
    tmp = out[box]
    tmp[ok] = base + (want[i] - real[i]) * prof + rough
    out[box] = tmp
    top = sample(out, fine[:, 0], fine[:, 1])
    print(f"Teutoburger Wald: {s[-1] / 1000:.0f} km, Kamm {top.min():.0f} bis {top.max():.0f} m (echt {real.min():.0f} bis {real.max():.0f})")
    return out, fine[::5]


# ---------------------------------------------------------------- Linien

def simplify(p, tol):
    """Douglas-Peucker ohne Rekursion."""
    n = len(p)
    if n < 3:
        return p
    keep = np.zeros(n, bool)
    keep[0] = keep[-1] = True
    stack = [(0, n - 1)]
    while stack:
        a, b = stack.pop()
        if b <= a + 1:
            continue
        v = p[b] - p[a]
        w = p[a + 1:b] - p[a]
        l2 = float(v @ v)
        t = np.clip((w @ v) / l2, 0, 1) if l2 > 0 else np.zeros(len(w))
        e = w - t[:, None] * v
        dd = (e * e).sum(1)
        k = int(dd.argmax())
        if dd[k] > tol * tol:
            k += a + 1
            keep[k] = True
            stack += [(a, k), (k, b)]
    return p[keep]


def chain(lines):
    """Fügt Teilstücke mit gemeinsamen Enden zu langen Linien zusammen (Fahrtrichtung bleibt)."""
    key = lambda q: (round(q[0] * 1e6), round(q[1] * 1e6))
    start = {}
    for i, l in enumerate(lines):
        start.setdefault(key(l[0]), []).append(i)
    ends = {}
    for l in lines:
        ends[key(l[-1])] = ends.get(key(l[-1]), 0) + 1
    used = [False] * len(lines)
    out = []
    order = sorted(range(len(lines)), key=lambda i: ends.get(key(lines[i][0]), 0))
    for i in order:
        if used[i]:
            continue
        used[i] = True
        cur = list(lines[i])
        while True:
            nxt = [j for j in start.get(key(cur[-1]), []) if not used[j]]
            if not nxt:
                break
            j = max(nxt, key=lambda m: len(lines[m]))
            used[j] = True
            cur += lines[j][1:]
        out.append(cur)
    return out


def project_lines(lines, tol, min_len=0.0):
    if not lines:
        return []
    n = [len(l) for l in lines]
    a = np.concatenate([np.asarray(l, dtype=float)[:, :2] for l in lines])
    x, z = lonlat(a[:, 0], a[:, 1])
    out = []
    for p in np.split(np.stack([x, z], 1), np.cumsum(n)[:-1]):
        inside = (np.abs(p) < HALF - 50).all(1)
        # nur zusammenhängende Stücke innerhalb der Karte
        runs = np.split(np.arange(len(p)), np.where(np.diff(inside.astype(int)) != 0)[0] + 1)
        for r in runs:
            if len(r) > 1 and inside[r[0]]:
                q = simplify(p[r], tol)
                if np.hypot(*np.diff(q, axis=0).T).sum() >= min_len:
                    out.append(q)
    return out


CLS = {"motorway": 0, "trunk": 1, "primary": 2, "rail": 3, "river": 4, "canal": 5}


def load_lines():
    raw = {k: [] for k in CLS}
    for f in features("roads"):
        raw[f["properties"]["highway"]].append(f["geometry"]["coordinates"])
    for f in features("rails"):
        p = f["properties"]
        if "service" not in p and p.get("usage") in ("main", "branch") and p.get("tunnel") != "yes":
            raw["rail"].append(f["geometry"]["coordinates"])
    ships = {}
    for f in features("rivers"):
        p = f["properties"]
        if p.get("tunnel"):
            continue
        raw[p["waterway"]].append(f["geometry"]["coordinates"])
        nm = p.get("name", "")
        if re.match(r"^(Rhein|Weser|Mittellandkanal|Dortmund-Ems-Kanal|Rhein-Herne-Kanal|Wesel-Datteln-Kanal|Datteln-Hamm-Kanal|Nederrijn|Waal)$", nm):
            ships.setdefault(nm, []).append(f["geometry"]["coordinates"])
    tol = {"motorway": 8, "trunk": 14, "primary": 18, "rail": 10, "river": 15, "canal": 10}
    return ({k: project_lines(chain(v), tol[k], 150.0) for k, v in raw.items()},
            {k: project_lines(chain(v), 20, 3000.0) for k, v in ships.items()})


def write_tiles(lines, path):
    """Linien nach Kacheln (8 km) sortiert: Offsets, Klassen, Punkte."""
    nt = int(SIZE / TILE)
    per = [[] for _ in range(nt * nt)]
    for name, ls in lines.items():
        for p in ls:
            # lange Stücke unterteilen, damit jedes klar in einer Kachel liegt
            q = [p[0]]
            for a, b in zip(p[:-1], p[1:]):
                m = max(1, int(np.hypot(*(b - a)) // 1000))
                q += [a + (b - a) * k / m for k in range(1, m + 1)]
            q = np.array(q)
            mid = (q[:-1] + q[1:]) / 2
            t = np.clip(((mid + HALF) // TILE).astype(int), 0, nt - 1)
            ti = t[:, 1] * nt + t[:, 0]
            cut = np.where(np.diff(ti) != 0)[0] + 1
            for r in np.split(np.arange(len(ti)), cut):
                per[ti[r[0]]].append((CLS[name], q[r[0]:r[-1] + 2]))
    tile_off, start, cls, pts, n = [0], [], [], [], 0
    for items in per:
        for c, q in items:
            start.append(n)
            cls.append(c)
            pts.append(q)
            n += len(q)
        tile_off.append(len(start))
    start.append(n)
    blob(path, [np.array(tile_off, "<i4"), np.array(start, "<i4"), np.array(cls, "<i4"), np.concatenate(pts).astype("<f4")])
    print("Linien:", len(cls), "Stücke,", n, "Punkte")


def write_tracks(groups, path):
    """Durchgehende Bahnen für Autos, Züge und Schiffe. kind: 0 Autobahn, 1 Bahn, 2 Schiff."""
    start, kind, pts, n = [], [], [], 0
    for k, ls in groups:
        for q in ls:
            start.append(n)
            kind.append(k)
            pts.append(q)
            n += len(q)
    start.append(n)
    blob(path, [np.array(start, "<i4"), np.array(kind, "<i4"), np.concatenate(pts).astype("<f4")])
    print("Bahnen für Verkehr:", len(kind), "mit", n, "Punkten")


def blob(path, arrays):
    """Kleines Format: Anzahl, Längen in Bytes, dann die Felder; mit gzip gepackt."""
    head = np.array([len(arrays)] + [a.nbytes for a in arrays], "<i4").tobytes()
    raw = head + b"".join(a.tobytes() for a in arrays)
    with open(path, "wb") as f:
        f.write(np.array([len(raw)], "<i4").tobytes() + gzip.compress(raw, 9, mtime=0))
    print(f"  {os.path.basename(path)}: {os.path.getsize(path) / 1e6:.1f} MB")


# ---------------------------------------------------------------- Punkte

def center(g):
    c = g["coordinates"]
    while isinstance(c[0], list) and isinstance(c[0][0], list):
        c = c[0]
    if isinstance(c[0], list):
        a = np.asarray(c, float)[:, :2].mean(0)
        return float(a[0]), float(a[1])
    return float(c[0]), float(c[1])


def inside(x, z, m=2500.0):
    return abs(x) < HALF - m and abs(z) < HALF - m


def number(v, d=0.0):
    m = re.search(r"-?\d+(?:[.,]\d+)?", str(v or ""))
    return float(m.group().replace(",", ".")) if m else d


def load_airfields():
    runways, fields = [], []
    for f in features("aero"):
        p, g = f["properties"], f["geometry"]
        if p.get("aeroway") == "runway" and g["type"] == "LineString" and len(g["coordinates"]) > 1:
            a = np.asarray(g["coordinates"], float)
            x, z = lonlat(a[:, 0], a[:, 1])
            dx, dz = x[-1] - x[0], z[-1] - z[0]
            runways.append((math.hypot(dx, dz), (x[0] + x[-1]) / 2, (z[0] + z[-1]) / 2, math.degrees(math.atan2(dx, -dz)) % 180))
        elif p.get("aeroway") == "aerodrome" and p.get("name"):
            lo, la = center(g)
            x, z = lonlat([lo], [la])
            fields.append((p, float(x[0]), float(z[0])))
    out, seen = [], []
    # Plätze mit ICAO-Kennung und Verkehrsflughäfen zuerst, damit Doppelte den besseren Eintrag behalten
    fields.sort(key=lambda f: (not f[0].get("icao"), f[0]["name"]))
    for p, x, z in fields:
        nm = p["name"]
        if re.search(r"Modell|Hubschrauber|Heli|Krankenhaus|UL-?Gel|Ballon|ehem|Truppen|Schirm|Drachen|Hänge", nm, re.I) or p.get("disused") or p.get("abandoned"):
            continue
        rw = [r for r in runways if math.hypot(r[1] - x, r[2] - z) < 2500 and r[0] > 350]
        if not rw or not inside(x, z, 6000) or any(math.hypot(a - x, b - z) < 3000 for a, b in seen):
            continue
        r = max(rw)
        seen.append((x, z))
        short = re.sub(r"^(Segelfluggelände|Segelflugplatz|Verkehrslandeplatz|Sonderlandeplatz|Flugplatz|Flughafen|Segelflugelände|Landeplatz|Fliegerhorst|NATO-Flugplatz)\s+", "", nm).strip()
        short = re.sub(r"\s*\(.*\)$", "", short)
        out.append({"name": short, "icao": p.get("icao", ""), "x": round(r[1], 1), "z": round(r[2], 1), "heading": round(r[3], 1),
                    "runway": round(r[0]), "length": round(max(r[0], 1000.0)), "big": r[0] > 1900})
    home = next((a for a in out if a["icao"] == "EDLY"), None) or next(a for a in out if "Hoxfeld" in a["name"])
    out.remove(home)
    home["name"], home["icao"] = "Borken-Hoxfeld", "EDLY"
    return [home] + sorted(out, key=lambda a: a["name"])


def flatten(h, fields):
    """Pisten einebnen: innen flach, außen weich anschließen (Dammrampen gibt es nicht)."""
    for a in fields:
        r_in, r_out = 700.0 + 0.25 * max(a["length"] - 1000, 0), 1500.0 + 0.4 * max(a["length"] - 1000, 0)
        c, w = [(a["x"] + HALF) / CELL, (a["z"] + HALF) / CELL], int(r_out / CELL) + 2
        i0, j0 = int(c[0]) - w, int(c[1]) - w
        sl = (slice(max(j0, 0), j0 + 2 * w), slice(max(i0, 0), i0 + 2 * w))
        jj, ii = np.mgrid[sl]
        d = np.hypot(ii - c[0], jj - c[1]) * CELL
        lev = float(np.median(h[sl][d < 500.0]))
        t = np.clip((d - r_in) / (r_out - r_in), 0, 1)
        h[sl] = lev + (h[sl] - lev) * (t * t * (3 - 2 * t))
        a["y"] = round(lev, 1)


def load_points(h, crest):
    res = {}
    towns = []
    for f in features("places"):
        p = f["properties"]
        x, z = lonlat([f["geometry"]["coordinates"][0]], [f["geometry"]["coordinates"][1]])
        x, z = float(x[0]), float(z[0])
        pop = int(number(str(p.get("population", "")).replace(".", "").replace(" ", "")))
        if p.get("name") and inside(x, z) and (p["place"] != "village"):
            towns.append({"name": p["name"], "x": round(x), "z": round(z), "pop": pop or (100000 if p["place"] == "city" else 15000)})
    towns.sort(key=lambda t: -t["pop"])
    res["towns"] = towns
    peaks = []
    for f in features("peaks"):
        p = f["properties"]
        if not p.get("name"):
            continue
        x, z = lonlat([f["geometry"]["coordinates"][0]], [f["geometry"]["coordinates"][1]])
        x, z = float(x[0]), float(z[0])
        if inside(x, z):
            peaks.append((float(sample(h, [x], [z])[0]), p["name"], x, z))
    peaks.sort(reverse=True)
    kd = cKDTree(crest)
    chosen = []
    for lim, cnt, sel in [(6500, 14, lambda q: kd.query([q[2], q[3]])[0] < 900), (9000, 34, lambda q: kd.query([q[2], q[3]])[0] > 6500)]:
        n = 0
        for q in peaks:
            if n < cnt and sel(q) and all(math.hypot(q[2] - c[2], q[3] - c[3]) > lim for c in chosen):
                chosen.append(q)
                n += 1
    res["peaks"] = [{"name": q[1], "x": round(q[2]), "z": round(q[3])} for q in chosen]
    lakes = []
    for f in features("water"):
        p, g = f["properties"], f["geometry"]
        if not p.get("name") or p.get("water") in ("river", "canal") or p.get("waterway"):
            continue
        rings = g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]
        a = np.asarray(max((r[0] for r in rings), key=len), float)
        x, z = lonlat(a[:, 0], a[:, 1])
        area = abs(np.dot(x, np.roll(z, 1)) - np.dot(z, np.roll(x, 1))) / 2
        if area > 6e5 and inside(x.mean(), z.mean()):
            lakes.append((area, p["name"], float(x.mean()), float(z.mean())))
    lakes.sort(reverse=True)
    names = set()
    res["lakes"] = []
    for a, n, x, z in lakes:
        if n not in names and len(res["lakes"]) < 40:
            names.add(n)
            res["lakes"].append({"name": n, "x": round(x), "z": round(z), "km2": round(a / 1e6, 1)})
    wind = []
    for f in features("wind"):
        p = f["properties"]
        if p.get("generator:source") == "wind":
            wind.append(f["geometry"]["coordinates"][:2] + [min(max(number(p.get("height:hub"), 100.0), 60.0), 170.0)])
    w = np.asarray(wind, float)
    x, z = lonlat(w[:, 0], w[:, 1])
    ok = (np.abs(x) < HALF - 500) & (np.abs(z) < HALF - 500)
    res["wind"] = np.stack([x, z, w[:, 2]], 1)[ok]
    cool, chim = [], []
    for f in features("towers"):
        p = f["properties"]
        lo, la = center(f["geometry"])
        x, z = lonlat([lo], [la])
        x, z = float(x[0]), float(z[0])
        ht = number(p.get("height"))
        if not inside(x, z):
            continue
        if p.get("man_made") == "cooling_tower" and (ht >= 60 or (ht == 0 and f["geometry"]["type"] != "Point" and _extent(f["geometry"]) > 45)):
            cool.append([round(x), round(z), round(ht or 110), round(max(_extent(f["geometry"]), 60.0))])
        elif p.get("man_made") == "chimney" and ht >= 90:
            chim.append([round(x), round(z), round(ht)])
    for la, lo, n in KRAFTWERKE:
        x, z = lonlat([lo], [la])
        x, z = float(x[0]), float(z[0])
        if sum(math.hypot(c[0] - x, c[1] - z) < 1500 for c in cool) == 0:
            for k in range(n):
                cool.append([round(x + 150 * (k % 3)), round(z + 170 * (k // 3)), 125, 90])
    res["cooling"] = cool
    res["marks"] = []
    for name, la, lo, model in WAHRZEICHEN:
        x, z = lonlat([lo], [la])
        res["marks"].append({"name": name, "x": round(float(x[0])), "z": round(float(z[0])), "model": model})
    res["chimneys"] = chim
    return res


def _extent(g):
    c = g["coordinates"]
    while isinstance(c[0], list) and isinstance(c[0][0], list):
        c = c[0]
    if not isinstance(c[0], list):
        return 0.0
    a = np.asarray(c, float)
    return float((a[:, 1].max() - a[:, 1].min()) * 111200)


# ---------------------------------------------------------------- Kartenbild

def draw_map(h, cover, lines, border, path):
    n = 3072
    hs = np.asarray(Image.fromarray(h).resize((n, n), Image.BILINEAR))
    cv = np.stack([np.asarray(Image.fromarray(cover[..., k].copy()).resize((n, n), Image.BOX)) for k in range(4)], -1).astype(float) / 255
    stops = np.array([[-300, 150, 132, 112], [-20, 176, 196, 150], [40, 186, 208, 158], [150, 204, 214, 160], [350, 214, 200, 146], [600, 202, 178, 132], [850, 186, 160, 126], [1150, 170, 148, 128], [1400, 232, 230, 226]], float)
    rgb = np.stack([np.interp(hs, stops[:, 0], stops[:, k]) for k in (1, 2, 3)], -1)
    mix = lambda c, a: rgb * (1 - a[..., None]) + np.array(c, float) * a[..., None]
    rgb = mix([112, 152, 100], cv[..., 0] * 0.75)
    rgb = mix([196, 160, 150], cv[..., 1] * 0.8)
    rgb = mix([170, 160, 176], np.clip(cv[..., 3] * 2, 0, 1) * 0.6)
    gz, gx = np.gradient(ndi.gaussian_filter(hs, 0.7), SIZE / n)
    nrm = np.stack([-gx * 3.5, -gz * 3.5, np.ones_like(gx)], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    rgb *= np.clip(0.42 + 0.78 * (nrm @ (np.array([-0.55, -0.45, 0.7]) / 1.0)), 0.45, 1.25)[..., None]
    rgb = mix([92, 146, 200], np.clip(cv[..., 2] * 1.4, 0, 1))
    img = Image.fromarray(np.clip(rgb, 0, 255).astype("uint8"))
    dr = ImageDraw.Draw(img)
    to = lambda q: [tuple(v) for v in (np.asarray(q) + HALF) / SIZE * n]
    for k, col, w in [("river", (110, 156, 204), 1), ("canal", (92, 146, 200), 2), ("rail", (96, 88, 88), 1), ("trunk", (226, 184, 96), 1), ("motorway", (214, 116, 60), 2)]:
        for q in lines[k]:
            dr.line(to(q), fill=col, width=w)
    for q in border:
        dr.line(to(q), fill=(150, 40, 120), width=3)
    img.save(path, "WEBP", quality=86, method=6)
    print(f"  {os.path.basename(path)}: {os.path.getsize(path) / 1e6:.1f} MB")


def main():
    os.makedirs(OUT, exist_ok=True)
    with Pool(5) as pool:
        jobs = pool.imap_unordered(coverage, [("forest", "forest"), ("water", "water"), ("urban", "urban"), ("industry", "industry"), ("industry", "quarry")])
        h = load_heights()
        lines, ships = load_lines()
        cov = {}
        for kind, a, n in jobs:
            cov[kind] = a
            print("Fläche", kind, n, "Polygone,", f"{a.mean() / 2.55:.1f} % der Karte")
    crest = crest_line(h)
    h, crest = raise_ridge(h, crest)
    airfields = load_airfields()
    flatten(h, airfields)
    pts = load_points(h, crest)

    # Landesgrenze, und was außerhalb von NRW/Niedersachsen liegt (dort fehlen die Flächendaten)
    states, border = [], []
    for f in features("grenze"):
        nm = f["properties"].get("name", "")
        if nm in ("Nordrhein-Westfalen", "Niedersachsen"):
            g = f["geometry"]
            ps = g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]
            states += _project_polygons(ps)
            if nm == "Nordrhein-Westfalen":
                border += project_lines([r[0] for r in ps if len(r[0]) > 200], 120)
    px = SIZE / COVER
    known = rasterize(states, out_shape=(COVER, COVER), transform=from_origin(-HALF, HALF, px, px), fill=0, default_value=1, dtype="uint8")
    print("NRW und Niedersachsen decken", f"{known.mean() * 100:.0f} % der Karte ab")
    known = ndi.binary_dilation(known, iterations=6)
    rng = np.random.default_rng(4)
    noise = sum(ndi.zoom(rng.standard_normal((COVER // s + 2, COVER // s + 2)), s, order=1)[:COVER, :COVER] * w for s, w in [(64, 1.0), (32, 0.7), (16, 0.45)])
    hc = np.asarray(Image.fromarray(h).resize((COVER, COVER), Image.BILINEAR))
    wild = np.clip((noise + np.clip((hc - 180) / 250, -0.7, 1.0) - 0.55) * 3, 0, 1) * 255
    forest = np.where(known, cov["forest"], np.maximum(cov["forest"], wild)).astype("uint8")

    # Vorrang: Wasser vor Siedlung vor Wald
    water = cov["water"]
    left = 255 - water.astype(int)
    # Innenstädte haben in OSM oft Lücken (Plätze, Straßen, Kerngebiet): bis 500 m schließen
    closed = ndi.grey_closing(cov["urban"], size=(9, 9))
    closed = np.where((cov["forest"] < 60) & (cov["industry"] < 60), closed, cov["urban"])
    # Stadtkerne, die in OSM nicht als Bebauung ausgewiesen sind (etwa Dortmund): Kreis nach Einwohnern
    for c in pts["towns"]:
        rad = (150.0 + 0.9 * math.sqrt(c["pop"])) / px
        ci, cj, w = (c["x"] + HALF) / px, (c["z"] + HALF) / px, int(rad) + 2
        sl = (slice(max(int(cj) - w, 0), int(cj) + w), slice(max(int(ci) - w, 0), int(ci) + w))
        jj, ii = np.mgrid[sl]
        core = np.clip((rad - np.hypot(ii + 0.5 - ci, jj + 0.5 - cj)) * 90 + 128, 0, 255)
        free = (cov["forest"][sl] < 60) & (cov["industry"][sl] < 60)
        closed[sl] = np.where(free, np.maximum(closed[sl], core), closed[sl]).astype("uint8")
    town = np.minimum(closed, left)
    left -= town
    ind = np.minimum(cov["industry"], left)
    forest = np.minimum(forest, left - ind)
    extra = np.maximum((ind * 110) // 255, cov["quarry"])
    cover = np.stack([forest, town, water, extra], -1).astype("uint8")
    # Flugplätze frei von Wald und Häusern
    yy, xx = np.mgrid[0:COVER, 0:COVER]
    for a in airfields:
        cx, cz = (a["x"] + HALF) / px, (a["z"] + HALF) / px
        r = int((a["length"] / 2 + 350) / px) + 2
        sl = (slice(max(int(cz) - r, 0), int(cz) + r), slice(max(int(cx) - r, 0), int(cx) + r))
        ang = math.radians(a["heading"])
        dx, dz = (xx[sl] + 0.5 - cx) * px, (yy[sl] + 0.5 - cz) * px
        along, across = dx * math.sin(ang) - dz * math.cos(ang), dx * math.cos(ang) + dz * math.sin(ang)
        free = (np.abs(along) < a["length"] / 2 + 300) & (np.abs(across) < 260)
        cover[sl][free] = 0
    del yy, xx

    blob(os.path.join(OUT, "height.bin"), [(np.round(h * 8.0) / 8.0).astype("<f4")])
    blob(os.path.join(OUT, "cover.bin"), [cover])
    write_tiles(lines, os.path.join(OUT, "lines.bin"))
    long = lambda ls, m: [q for q in ls if np.hypot(*np.diff(q, axis=0).T).sum() > m]
    write_tracks([(0, long(lines["motorway"], 4000)), (1, long(lines["rail"], 6000)), (2, [q for v in ships.values() for q in v])], os.path.join(OUT, "tracks.bin"))
    wind = pts.pop("wind")
    blob(os.path.join(OUT, "wind.bin"), [wind.astype("<f4")])
    meta = {"lat0": LAT0, "lon0": LON0, "size": SIZE, "res": RES, "cover": COVER, "airfields": airfields, **pts,
            "ridge": [[round(float(a)), round(float(b))] for a, b in crest],
            "border": [[[round(float(a)), round(float(b))] for a, b in q] for q in border]}
    with open(os.path.join(OUT, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, separators=(",", ":"))
    draw_map(h, cover, lines, border, os.path.join(OUT, "map.bin"))
    print("Flugplätze", len(airfields), "Orte", len(pts["towns"]), "Gipfel", len(pts["peaks"]), "Seen", len(pts["lakes"]),
          "Windräder", len(wind), "Kühltürme", len(pts["cooling"]), "Schornsteine", len(pts["chimneys"]), "Wahrzeichen", len(pts["marks"]))
    print("Heimat:", airfields[0])


if __name__ == "__main__":
    main()
