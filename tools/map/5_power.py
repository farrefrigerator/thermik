"""Schritt 5: Freileitungen (power.bin) aus OpenStreetMap. Unabhängig von den anderen Schritten,
liest nur data/nrw/meta.json (Flugplätze, um sie frei zu halten).

    <python mit rasterio, numpy> tools/map/5_power.py <Ordner mit power.geojsonl> data/nrw

Jeder Punkt einer Leitung ist in OSM ein Mast. Format wie lines.bin: je 8-km-Kachel eine Liste
von Leitungsstücken, dazu die Klasse (0 = bis 110 kV, 1 = 220 kV, 2 = 380 kV) und die Punkte.
Daten: (c) OpenStreetMap-Mitwirkende (ODbL).
"""
import gzip
import json
import math
import os
import re
import sys

import numpy as np
from rasterio.crs import CRS
from rasterio.warp import transform

SRC, OUT = sys.argv[1], sys.argv[2]
PLANE = CRS.from_string("+proj=tmerc +lat_0=51.43 +lon_0=7.665 +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m")
HALF, TILE = 128000.0, 8000.0
N = int(2 * HALF / TILE)


def klass(v):
    n = max([int(q) for q in re.findall(r"\d+", v or "")] or [110000])
    return 2 if n >= 300000 else 1 if n >= 200000 else 0


rows, xs, ys = [], [], []
with open(os.path.join(SRC, "power.geojsonl"), encoding="utf-8") as f:
    for line in f:
        q = json.loads(line.strip("\x1e\n "))
        p = q["properties"]
        if p.get("power") != "line" or p.get("location") == "underground" or q["geometry"]["type"] != "LineString":
            continue
        c = q["geometry"]["coordinates"]
        rows.append((klass(p.get("voltage")), len(c)))
        xs += [a[0] for a in c]
        ys += [a[1] for a in c]
x, y = transform(CRS.from_epsg(4326), PLANE, xs, ys)
pts = np.stack([np.asarray(x), -np.asarray(y)], 1)
fields = json.load(open(os.path.join(OUT, "meta.json"), encoding="utf-8"))["airfields"]


def free(a, b):
    """Spannfeld a-b liegt nicht auf einem Flugplatz oder in dessen An- und Abflug."""
    m = (a + b) / 2
    if max(abs(m[0]), abs(m[1])) >= HALF:
        return False
    for q in fields:
        dx, dz = m[0] - q["x"], m[1] - q["z"]
        if dx * dx + dz * dz > 3000.0 ** 2:
            continue
        h = math.radians(q["heading"])
        along, across = dx * math.sin(h) - dz * math.cos(h), dx * math.cos(h) + dz * math.sin(h)
        if abs(along) < max(q["length"], 1000.0) / 2 + 900 and abs(across) < 550:
            return False
    return True


tiles = [[] for _ in range(N * N)]
at, spans, cut = 0, 0, 0
for cls, n in rows:
    line = pts[at:at + n]
    at += n
    run, key = [], None
    for i in range(n - 1):
        a, b = line[i], line[i + 1]
        m = (a + b) / 2
        k = int((m[1] + HALF) // TILE) * N + int((m[0] + HALF) // TILE) if free(a, b) else None
        if k is None:
            cut += 1
        if k != key and key is not None and len(run) > 1:
            tiles[key].append((cls, run))
        if k != key:
            run, key = [a], k
        run.append(b)
        spans += k is not None
    if key is not None and len(run) > 1:
        tiles[key].append((cls, run))

off, start, cl, out = [0], [0], [], []
for t in tiles:
    for c, run in t:
        cl.append(c)
        out += run
        start.append(len(out))
    off.append(len(cl))
arrays = [np.array(off, "<i4"), np.array(start, "<i4"), np.array(cl, "<i4"), np.asarray(out).astype("<f4")]
raw = np.array([4] + [a.nbytes for a in arrays], "<i4").tobytes() + b"".join(a.tobytes() for a in arrays)
path = os.path.join(OUT, "power.bin")
with open(path, "wb") as f:
    f.write(np.array([len(raw)], "<i4").tobytes() + gzip.compress(raw, 9, mtime=0))
km = sum(float(np.hypot(*np.diff(np.asarray(r), axis=0).T).sum()) for t in tiles for _, r in t) / 1000
print(f"{spans} Spannfelder, {km:.0f} km Leitung, {cut} weggelassen (Karte, Flugplätze), {os.path.getsize(path) / 1e6:.2f} MB")
