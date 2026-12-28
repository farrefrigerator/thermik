"""Schritt 3: Wegpunkte und Einzelbauwerke der NRW-Karte.

    <python mit rasterio, numpy> tools/map/3_places.py <Ordner mit poi.geojsonl, *.bld.geojsonl, edly.cup> <data/nrw>

places.bin   Wegpunkte (JSON, gzip): [Art, Name, x, z, Stufe, Zusatz]; Stufe 1 (wichtig) bis 4 (nur nah)
objects.bin  Bauwerke nach Kacheln (4 km): Art, x, z, Winkel, Breite, Tiefe, Höhe

Quellen: OpenStreetMap-Mitwirkende (ODbL); Wendepunkte der Platzmeisterschaft EDLY 2026
(Worldwide Soaring Turnpoint Exchange).
"""
import csv
import gzip
import json
import math
import os
import re
import sys
from collections import Counter, defaultdict
from multiprocessing import Pool

import numpy as np
from rasterio.crs import CRS
from scipy.spatial import cKDTree
from rasterio.warp import transform

SRC, OUT = sys.argv[1], sys.argv[2]
GEO = CRS.from_epsg(4326)
PLANE = CRS.from_string("+proj=tmerc +lat_0=51.43 +lon_0=7.665 +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m")
HALF, TILE = 128000.0, 4000.0
MIN_AREA = 900.0        # m², ab hier wird ein Gebäude einzeln gezeichnet
WORKERS = 8

# Bauwerke (objects.bin); Reihenfolge wie Places.Obj im Spiel
HALL, BARN, CHURCH, CASTLE, PALACE, RUIN, MILL, WATERTOWER, TOWER, MAST, STADIUM, BRIDGE, MONASTERY, DAM = range(14)


def lonlat(lo, la):
    x, y = transform(GEO, PLANE, lo, la)
    return np.asarray(x), -np.asarray(y)


def rings(g):
    if g["type"] == "Polygon":
        return [g["coordinates"][0]]
    if g["type"] == "MultiPolygon":
        return [p[0] for p in g["coordinates"]]
    return []


def number(v, d=0.0):
    m = re.search(r"\d+(?:[.,]\d+)?", str(v or ""))
    return float(m.group().replace(",", ".")) if m else d


def box(ring):
    """Rechteck um einen Umriss: Mitte (Länge, Breite), Winkel, Breite, Tiefe, Fläche (m)."""
    la0, lo0 = ring[0][1], ring[0][0]
    k = 111320.0 * math.cos(math.radians(la0))
    p = [((q[0] - lo0) * k, (q[1] - la0) * 111200.0) for q in ring]
    area = 0.0
    best = (0.0, 1.0, 0.0)
    for (x0, y0), (x1, y1) in zip(p[:-1], p[1:]):
        area += x0 * y1 - x1 * y0
        d = math.hypot(x1 - x0, y1 - y0)
        if d > best[0]:
            best = (d, (x1 - x0) / d, (y1 - y0) / d)
    _, c, s = best
    u = [x * c + y * s for x, y in p]
    v = [-x * s + y * c for x, y in p]
    cu, cv = (min(u) + max(u)) / 2, (min(v) + max(v)) / 2
    x, y = cu * c - cv * s, cu * s + cv * c
    return lo0 + x / k, la0 + y / 111200.0, math.atan2(s, c), max(u) - min(u), max(v) - min(v), abs(area) / 2


FARM = {"barn", "farm", "farm_auxiliary", "cowshed", "sty", "stable", "agricultural", "shed", "riding_hall", "silo", "slurry_tank"}
HEIGHT = {"industrial": 11, "warehouse": 11, "retail": 7, "supermarket": 6, "commercial": 10, "hospital": 20, "school": 11, "university": 18, "office": 18,
          "apartments": 14, "residential": 13, "hotel": 18, "greenhouse": 5, "parking": 12, "hangar": 10, "sports_hall": 10, "public": 13, "train_station": 12,
          "house": 9, "terrace": 9, "kindergarten": 5, "carport": 3, "roof": 6, "garage": 3, "garages": 3}


def buildings(job):
    """Teil einer Gebäudedatei auswerten (nach Bytes geteilt)."""
    path, a, b = job
    out, seen = [], 0
    with open(path, "rb") as f:
        f.seek(a)
        if a:
            f.readline()
        while f.tell() < b:
            line = f.readline()
            if not line:
                break
            seen += 1
            i = line.find(b'"properties"')
            church = b'"building":"church"' in line[i:] or b'"building":"cathedral"' in line[i:]
            # Schnelltest: kleine Häuser haben eng beieinander liegende Ecken
            if not church:
                n = re.findall(rb"\[(\d+\.\d+),(\d+\.\d+)\]", line[:min(i, 6000)])
                if not n:
                    continue
                lo = [float(q[0]) for q in n]
                la = [float(q[1]) for q in n]
                if (max(lo) - min(lo)) * 69500 * (max(la) - min(la)) * 111200 < MIN_AREA:
                    continue
            d = json.loads(line)
            p = d["properties"]
            t = p.get("building", "yes")
            if t in ("roof", "carport", "ruins", "construction", "slurry_tank", "silo", "no") or p.get("layer", "0").startswith("-") or p.get("location") == "underground":
                continue
            for r in rings(d["geometry"]):
                lo, la, ang, w, dp, area = box(r)
                if church:
                    if area > 90:
                        out.append((CHURCH, lo, la, ang, w, dp, number(p.get("height")), p.get("name", "")))
                    continue
                if area < MIN_AREA:
                    continue
                fill = max(area / max(w * dp, 1.0), 0.45)
                if fill < 0.8:          # L- und U-förmige Grundrisse: gleich große Rechtecke
                    k = math.sqrt(fill / 0.9)
                    w, dp = w * k, dp * k
                h = number(p.get("height")) or (number(p.get("building:levels")) * 3.3 + 1.5 if p.get("building:levels") else 0.0)
                if not h:
                    h = HEIGHT.get(t, 9.0) if t not in FARM else 8.0
                out.append((BARN if t in FARM else HALL, lo, la, ang, w, dp, min(h, 200.0), ""))
    return out, seen


def poi():
    """Benannte Wegpunkte und besondere Bauwerke aus poi.geojsonl."""
    wp, obj = [], []
    junction = defaultdict(list)
    with open(os.path.join(SRC, "poi.geojsonl"), encoding="utf-8") as f:
        for line in f:
            d = json.loads(line)
            p, g = d["properties"], d["geometry"]
            nm = p.get("name", "").strip()
            rs = rings(g)
            if rs:
                lo, la, ang, w, dp, area = box(max(rs, key=len))
                area = sum(box(r)[5] for r in rs) if len(rs) > 1 else area
            elif g["type"] == "Point":
                lo, la = g["coordinates"][:2]
                ang = w = dp = area = 0.0
            else:
                continue
            famous = 1 if ("wikipedia" in p or "wikidata" in p) else 0
            hist, man, bld, plc = p.get("historic", ""), p.get("man_made", ""), p.get("building", ""), p.get("place", "")
            ht = number(p.get("height"))
            add = lambda kind, lvl, extra="": wp.append((kind, nm, lo, la, lvl, extra))
            low = nm.lower()
            if plc in ("village", "hamlet", "suburb") and nm:
                pop = number(str(p.get("population", "")).replace(".", ""))
                add("dorf" if plc != "suburb" else "teil", {"village": 2 if pop > 4000 else 3, "suburb": 3 if pop > 5000 else 4, "hamlet": 4}[plc])
            elif p.get("highway") == "motorway_junction":
                if nm:
                    junction[nm].append((lo, la))
            elif hist in ("castle", "manor", "fort") or bld == "castle" or (hist == "ruins" and re.search(r"burg|schloss|schloß", low)):
                ruin = hist == "ruins" or p.get("ruins") == "yes" or "ruine" in low
                pal = bool(re.search(r"schloss|schloß|palais|residenz|haus |gut |herrenhaus|rittergut", low)) or p.get("castle_type") in ("stately", "palace", "manor") or hist == "manor"
                size = max(w, dp, 38.0)
                obj.append((RUIN if ruin else (PALACE if pal else CASTLE), lo, la, ang, min(size, 110.0), min(max(dp, 30.0), 90.0), ht))
                if nm:
                    add("burg" if not pal else "schloss", 2 if famous else 3, "Ruine" if ruin else "")
            elif hist == "monastery" or bld == "monastery" or (nm and re.match(r"(Kloster|Abtei|Stift) ", nm) and (hist or bld or p.get("tourism"))):
                obj.append((MONASTERY, lo, la, ang, min(max(w, 50.0), 110.0), min(max(dp, 45.0), 90.0), ht))
                if nm:
                    add("kloster", 2 if famous else 3)
            elif man == "windmill" or hist == "windmill" or bld == "windmill":
                obj.append((MILL, lo, la, 0.0, 9.0, 9.0, 20.0))
                if nm:
                    add("muehle", 3)
            elif man == "water_tower":
                obj.append((WATERTOWER, lo, la, 0.0, 14.0, 14.0, ht or 42.0))
                wp.append(("turm", nm or "Wasserturm", lo, la, 3, ""))
            elif man in ("tower", "communications_tower", "obelisk", "lighthouse") or hist == "tower" or bld == "tower":
                tt = p.get("tower:type", "")
                if tt in ("cooling", "lighting", "bell_tower", "siren", "minaret") or (not nm and ht < 40):
                    continue
                com = tt == "communication" or man == "communications_tower"
                obj.append((MAST if com and "tower:construction" in p and p["tower:construction"] in ("guyed_mast", "lattice", "guyed_lattice") else TOWER, lo, la, 0.0, 9.0, 9.0, ht or (75.0 if com else 26.0)))
                if nm:
                    add("turm", 2 if (ht >= 100 or famous) else 4, f"{ht:.0f} m" if ht else "")
            elif man == "mast" and ht >= 60:
                obj.append((MAST, lo, la, 0.0, 3.0, 3.0, ht))
                wp.append(("turm", nm or "Sendemast", lo, la, 3 if ht >= 120 else 4, f"{ht:.0f} m"))
            elif p.get("leisure") == "stadium" or bld == "stadium":
                if area > 9000:
                    obj.append((STADIUM, lo, la, ang, w, dp, 16.0 if number(p.get("capacity")) > 12000 else 7.0))
                if nm:
                    add("stadion", 2 if number(p.get("capacity")) > 12000 else 4)
            elif man == "bridge" or p.get("bridge:structure"):
                if max(w, dp) >= 170 and min(w, dp) >= 5:
                    a2 = ang if w >= dp else ang + math.pi / 2
                    obj.append((BRIDGE, lo, la, a2, max(w, dp), min(max(min(w, dp), 8.0), 45.0), 0.0))
                    if nm:
                        add("bruecke", 3 if max(w, dp) > 400 or famous else 4)
            elif p.get("waterway") == "dam":
                if max(w, dp) >= 80:
                    a2 = ang if w >= dp else ang + math.pi / 2
                    obj.append((DAM, lo, la, a2, max(w, dp), min(max(min(w, dp), 6.0), 60.0), 0.0))
                if nm:
                    add("damm", 3)
            elif p.get("natural") == "peak" and nm:
                e = number(p.get("ele"))
                add("berg", 2 if e >= 600 else (3 if e >= 350 or famous else 4), f"{e:.0f} m" if e else "")
            elif p.get("natural") == "water" or p.get("landuse") == "reservoir":
                if nm and area > 20000 and p.get("water") not in ("river", "canal", "stream", "ditch", "basin", "wastewater"):
                    add("see", 1 if area > 1e6 else (2 if area > 2.5e5 else (3 if area > 6e4 else 4)))
            elif (p.get("landuse") == "forest" or p.get("natural") == "wood") and nm:
                if area > 2.5e5:
                    add("wald", 1 if area > 1.2e7 else (2 if area > 3e6 else (3 if area > 1e6 else 4)))
            elif p.get("landuse") == "quarry" and nm and area > 1e5:
                add("grube", 2 if area > 4e6 else 3)
            elif man == "spoil_heap" or (p.get("landuse") == "landfill" and nm and "halde" in low):
                if nm:
                    add("halde", 3)
            elif p.get("power") == "plant" and nm and number(p.get("plant:output:electricity")) >= 50 and "MW" in str(p.get("plant:output:electricity")) and p.get("plant:source") not in ("solar", "wind"):
                add("werk", 2)
            elif p.get("railway") == "station" and nm:
                add("bahnhof", 4)
            elif p.get("tourism") in ("theme_park", "zoo") and nm:
                add("ziel", 2 if famous else 3)
            elif p.get("tourism") == "attraction" and nm and famous:
                add("ziel", 3)
            elif p.get("tourism") == "viewpoint" and nm and famous:
                add("ziel", 4)
            elif p.get("leisure") == "nature_reserve" and nm and area > 4e6:
                add("natur", 3)
            elif bld == "cathedral" and nm:
                add("kirche", 2)
    for nm, q in junction.items():
        # Auf- und Abfahrten zusammenfassen; gleichnamige weit auseinander getrennt halten
        while q:
            a = q[0]
            near = [b for b in q if abs(b[0] - a[0]) < 0.05 and abs(b[1] - a[1]) < 0.035]
            q = [b for b in q if b not in near]
            big = re.search(r"^(Kreuz|Dreieck|Autobahnkreuz|Autobahndreieck)|kreuz|dreieck", nm)
            wp.append(("kreuz", nm, sum(b[0] for b in near) / len(near), sum(b[1] for b in near) / len(near), 2 if big else 4, "" if big else "Anschlussstelle"))
    return wp, obj


SUFFIX = {"B": "(Bahnhof)", "X": "(Autobahn)", "K": "(Kirche, Kloster)", "D": "(Denkmal)"}   # nur sicher bekannte Kürzel


def turnpoints():
    out = []
    with open(os.path.join(SRC, "edly.cup"), encoding="latin-1") as f:
        for r in list(csv.reader(f))[1:]:
            nm = r[0].strip()
            while "Ã" in nm:        # die Quelle hat einzelne doppelt kodierte Umlaute
                try:
                    nm = nm.encode("latin-1").decode("utf-8")
                except UnicodeError:
                    break
            if nm.endswith("_0") or len(r) < 6:
                continue
            la = int(r[3][:2]) + float(r[3][2:8]) / 60.0
            lo = int(r[4][:3]) + float(r[4][3:9]) / 60.0
            m = re.match(r"^(.*?)\s*>(\w)$", nm)
            extra = SUFFIX.get(m.group(2), "") if m else ""
            out.append(("tp", nm, lo, la, 2, ("Wendepunkt EDLY " + extra).strip()))
    return out


def main():
    jobs = []
    for n in ("nrw", "nds"):
        path = os.path.join(SRC, n + ".bld.geojsonl")
        size = os.path.getsize(path)
        k = max(1, size // 60_000_000)
        jobs += [(path, size * i // k, size * (i + 1) // k) for i in range(k)]
    with Pool(WORKERS) as pool:
        res = pool.imap_unordered(buildings, jobs)
        wp, special = poi()
        bld, seen = [], 0
        for r, n in res:
            bld += r
            seen += n
    print(f"{seen} Gebäude gelesen, {len(bld)} einzeln gezeichnet")
    wp += turnpoints()

    # ---- Bauwerke
    allobj = [o[:7] for o in bld] + special
    a = np.array(allobj, float)
    x, z = lonlat(a[:, 1], a[:, 2])
    keep = (np.abs(x) < HALF - 300) & (np.abs(z) < HALF - 300)
    church = a[:, 0] == CHURCH
    # Kirchenhöhe aus der Größe schätzen, wo sie fehlt
    a[:, 6] = np.where(church & (a[:, 6] == 0), np.clip(16 + 1.5 * np.sqrt(a[:, 4] * a[:, 5]), 22, 95), a[:, 6])
    o = np.stack([a[:, 0], x, z, -a[:, 3], a[:, 4], a[:, 5], a[:, 6]], 1)[keep]
    # doppelt erfasste Bauwerke (Punkt und Umriss, Burg und Gebäude) zusammenfassen
    # wo ein Wahrzeichen mit eigenem Modell steht, kein zweites Bauwerk
    marks = json.load(open(os.path.join(OUT, "meta.json"), encoding="utf-8"))["marks"]
    for m in marks:
        o = o[np.hypot(o[:, 1] - m["x"], o[:, 2] - m["z"]) > (170.0 if m["model"] in ("arena", "stadion", "dom", "schloss", "zeche") else 60.0)]
    # Gebäude, die zu einer Burg, einem Schloss oder Kloster gehören, stecken schon im Modell
    keepers = o[np.isin(o[:, 0], (CASTLE, PALACE, MONASTERY))]
    tree = cKDTree(keepers[:, 1:3])
    plain = np.isin(o[:, 0], (HALL, BARN, CHURCH))
    dist, near = tree.query(o[:, 1:3])
    o = o[~(plain & (dist < 0.5 * keepers[near, 4] + 22.0))]
    order = np.argsort(-(o[:, 0] >= CASTLE).astype(int), kind="stable")
    seen_cells, sel = {}, []
    for i in order:
        k = int(o[i, 0])
        if k >= CASTLE and k not in (BRIDGE, DAM):
            c = (int(o[i, 1] // 60), int(o[i, 2] // 60))
            if any(seen_cells.get((c[0] + dx, c[1] + dz)) == k for dx in (-1, 0, 1) for dz in (-1, 0, 1)):
                continue
            seen_cells[c] = k
        sel.append(i)
    o = o[sel]
    n = int(2 * HALF / TILE)
    t = ((o[:, 2] + HALF) // TILE).astype(int) * n + ((o[:, 1] + HALF) // TILE).astype(int)
    idx = np.argsort(t, kind="stable")
    off = np.searchsorted(t[idx], np.arange(n * n + 1))
    raw = np.array([2, off.astype("<i4").nbytes, o.astype("<f4").nbytes], "<i4").tobytes() + off.astype("<i4").tobytes() + o[idx].astype("<f4").tobytes()
    save("objects.bin", raw)
    names = ["Halle", "Stall", "Kirche", "Burg", "Schloss", "Ruine", "Mühle", "Wasserturm", "Turm", "Mast", "Stadion", "Brücke", "Kloster", "Damm"]
    print({names[int(k)]: v for k, v in sorted(Counter(o[:, 0]).items())})

    # ---- Wegpunkte: doppelte Namen in der Nähe nur einmal, wichtigster Eintrag zuerst
    for r in bld:
        if r[0] == CHURCH and r[7]:
            wp.append(("kirche", r[7], r[1], r[2], 3 if r[4] * r[5] > 1100 else 4, ""))
    x, z = lonlat([w[2] for w in wp], [w[3] for w in wp])
    big = json.load(open(os.path.join(OUT, "meta.json"), encoding="utf-8"))
    have = defaultdict(list)
    for k in ("towns", "peaks", "lakes", "marks"):
        for q in big[k]:
            have[q["name"]].append((q["x"], q["z"]))
    final = []
    for i in sorted(range(len(wp)), key=lambda i: (wp[i][4], wp[i][0] == "kirche")):
        w = wp[i]
        if abs(x[i]) > HALF - 1500 or abs(z[i]) > HALF - 1500:
            continue
        lim = 3000 if w[0] in ("dorf", "see", "wald", "berg") else 700
        if any(math.hypot(x[i] - q[0], z[i] - q[1]) < lim for q in have[w[1]]):
            continue
        have[w[1]].append((x[i], z[i]))
        final.append([w[0], w[1], int(round(x[i])), int(round(z[i])), w[4], w[5]])
    save("places.bin", json.dumps(final, ensure_ascii=False, separators=(",", ":")).encode())
    print(len(final), "Wegpunkte:", dict(Counter(f[0] for f in final).most_common()))
    print("Stufen:", dict(Counter(f[4] for f in final)))


def save(name, raw):
    path = os.path.join(OUT, name)
    with open(path, "wb") as f:
        f.write(np.array([len(raw)], "<i4").tobytes() + gzip.compress(raw, 9, mtime=0))
    print(f"  {name}: {os.path.getsize(path) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
