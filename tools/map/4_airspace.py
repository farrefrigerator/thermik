"""Schritt 4: Lufträume der NRW-Karte aus dem amtlichen Datensatz der DFS.

    python3 -I tools/map/4_airspace.py <DE-ASP-National-DFS.txt> <data/nrw>

Quelle: http://download.xcsoar.org/content/airspace/country/DE-ASP-National-DFS.txt (OpenAir-Fassung
des Datensatzes "ED Airspace StrokedBorders"), (c) DFS Deutsche Flugsicherung GmbH, CC BY 4.0.
Schreibt airspace.json: {"stand", "list": [[Klasse, Name, Zeiten, unten m, unten AGL, oben m, oben AGL,
[Zeiten Werktag, Samstag, Sonntag], [x, z, x, z, ...]], ...]}. Flugflächen gelten mit Standarddruck (FL65 = 6500 ft).
"""
import json
import math
import re
import sys

SRC, OUT = sys.argv[1], sys.argv[2]
HALF = 128000.0
FT = 0.3048
LAT0, LON0 = 51.43, 7.665
A, F = 6378137.0, 1 / 298.257223563
E2 = F * (2 - F)
NAMES = [("Ue", "Ü"), ("Duesseldorf", "Düsseldorf"), ("Koeln", "Köln"), ("Muenster", "Münster"), ("Osnabrueck", "Osnabrück"),
         ("Moenchengladbach", "Mönchengladbach"), ("Noervenich", "Nörvenich"), ("Bueckeburg", "Bückeburg"), ("Buechel", "Büchel"),
         ("Duennwald", "Dünnwald"), ("Juelich", "Jülich"), ("Sued", "Süd"), ("Muelheim", "Mülheim"), ("Loemuehle", "Loemühle"),
         ("Giessen", "Gießen"), ("Luetzellinden", "Lützellinden")]


def meridian(p):
    return A * ((1 - E2 / 4 - 3 * E2 ** 2 / 64 - 5 * E2 ** 3 / 256) * p - (3 * E2 / 8 + 3 * E2 ** 2 / 32 + 45 * E2 ** 3 / 1024) * math.sin(2 * p)
                + (15 * E2 ** 2 / 256 + 45 * E2 ** 3 / 1024) * math.sin(4 * p) - 35 * E2 ** 3 / 3072 * math.sin(6 * p))


def plane(la, lo):
    """Transversale Mercatorabbildung wie in 2_build.py; z zeigt nach Süden."""
    p, dl = math.radians(la), math.radians(lo - LON0)
    ep = E2 / (1 - E2)
    n = A / math.sqrt(1 - E2 * math.sin(p) ** 2)
    t, c, a = math.tan(p) ** 2, ep * math.cos(p) ** 2, dl * math.cos(p)
    x = n * (a + (1 - t + c) * a ** 3 / 6 + (5 - 18 * t + t * t + 72 * c - 58 * ep) * a ** 5 / 120)
    y = meridian(p) - meridian(math.radians(LAT0)) + n * math.tan(p) * (
        a * a / 2 + (5 - t + 9 * c + 4 * c * c) * a ** 4 / 24 + (61 - 58 * t + t * t + 600 * c - 330 * ep) * a ** 6 / 720)
    return x, -y


def points(s):
    v = [(int(a) + int(b) / 60 + float(c or 0) / 3600) * (-1 if d in "SW" else 1)
         for a, b, c, d in re.findall(r"(\d+):(\d+):?([\d.]*)\s*([NSEW])", s)]
    return [plane(v[i], v[i + 1]) for i in range(0, len(v), 2)]


def level(s):
    s = s.upper()
    if s in ("GND", "SFC"):
        return 0.0, True
    n = float(re.search(r"\d+", s).group())
    return (n * 100 * FT, False) if s.startswith("FL") else (n * FT, "AGL" in s)


def arc(c, a, b, cw):
    """Bogen von a nach b um c, alle 5 Grad ein Punkt."""
    r0, r1 = math.dist(c, a), math.dist(c, b)
    w0, w1 = math.atan2(a[1] - c[1], a[0] - c[0]), math.atan2(b[1] - c[1], b[0] - c[0])
    d = (w1 - w0) % math.tau        # z nach Süden: im Uhrzeigersinn = wachsender Winkel
    if not cw:
        d -= math.tau
    n = max(2, int(abs(d) / math.radians(5)))
    return [(c[0] + (r0 + (r1 - r0) * i / n) * math.cos(w0 + d * i / n), c[1] + (r0 + (r1 - r0) * i / n) * math.sin(w0 + d * i / n)) for i in range(n + 1)]


def thin(p, tol=25.0):
    """Douglas-Peucker: Landesgrenzen haben mehr Punkte, als die Karte zeigen kann."""
    if len(p) < 3:
        return p
    (x0, y0), (x1, y1) = p[0], p[-1]
    l = math.hypot(x1 - x0, y1 - y0)
    ds = [abs((x1 - x0) * (y0 - q[1]) - (x0 - q[0]) * (y1 - y0)) / l if l > 1 else math.dist(q, p[0]) for q in p]
    i = max(range(len(p)), key=ds.__getitem__)
    return thin(p[:i + 1], tol)[:-1] + thin(p[i:], tol) if ds[i] > tol else [p[0], p[-1]]


def title(s):
    """'ED-R111 JUELICH H24' -> ('ED-R111 Jülich', 'H24')"""
    m = re.search(r"\s(H24|HX|NOTAM|SR-SS|\d{4}\(|\d{2}[A-Z]{3}-|(?:MON|TUE|WED|THU|FRI|SAT|SUN)\b)", s)
    name, when = (s[:m.start()], s[m.start() + 1:]) if m else (s, "")
    name = re.sub(r"/(NORDRHEIN-WESTFALEN|NIEDERSACHSEN|HESSEN|RHEINLAND-PFALZ)", "", name)
    keep = r"^(CTR|TMZ|RMZ|ATZ|PARA|ED-[RD]\d*[A-Z]?|[A-Z])$"
    out = " ".join(w if re.match(keep, w) else re.sub(r"[A-Z]+", lambda q: q.group().capitalize(), w) for w in name.split())
    for a, b in NAMES[1:]:
        out = out.replace(a, b)
    return out.replace("Sector", "Sektor"), when


DAYS = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]


def plan(cls, when):
    """Betrieb je [Werktag, Samstag, Sonntag] als [von, bis] in Ortszeit, [] = zu. Zeiten der Quelle
    sind UTC, Winterwert + 1 h = Sommerwert + 2 h. Von mehreren Jahreszeiten zählt die erste (Sommer)."""
    if when == "HX":
        return [[], [0, 24], [0, 24]] if cls == "W" else [[0, 24], [], []]
    if when.startswith("NOTAM"):
        return [[], [], []]
    when = re.sub(r"^\S+-\S+: ", "", when.split(" / ")[0]).replace("+NOTAM", "").replace("EXC HOL", "")
    out = []
    for d in (2, 5, 6):
        res = []
        for part in when.split(",") if when.strip() else ["H24"]:
            days = re.findall(r"\b(MON|TUE|WED|THU|FRI|SAT|SUN)(?:-(MON|TUE|WED|THU|FRI|SAT|SUN))?\b", part)
            if days and not any((d - DAYS.index(a)) % 7 <= ((DAYS.index(b or a) - DAYS.index(a)) % 7) for a, b in days):
                continue
            m = re.search(r"(\d{4})(?:\(\d+\))?-(?:(\d{4})|SS)", part)
            res = [0, 24] if not m else [int(m.group(1)[:2]) + int(m.group(1)[2:]) / 60 + 1,
                                         min(24, int(m.group(2)[:2]) + int(m.group(2)[2:]) / 60 + 1) if m.group(2) else 24]
            break
        out.append(res)
    return out


def main():
    raw, cur, x, cw = [], None, None, True
    stand = ""
    for line in open(SRC, encoding="utf-8", errors="replace"):
        line = line.strip()
        m = re.search(r"effective (\d{4}-\d\d-\d\d)", line)
        if m and not stand:
            stand = m.group(1)
        if not line or line[0] == "*":
            continue
        k, _, v = line.partition(" ")
        v = v.strip()
        if k == "AC":
            cur, cw = {"c": v, "p": []}, True
            raw.append(cur)
        elif k in ("AN", "AH", "AL"):
            cur[k] = v
        elif k == "DP":
            cur["p"] += points(v)
        elif k == "V" and v[0] == "X":
            x = points(v)[0]
        elif k == "V" and v[0] == "D":
            cw = "+" in v
        elif k == "DC":
            r = float(v) * 1852.0
            cur["p"] = [(x[0] + r * math.cos(math.radians(a)), x[1] + r * math.sin(math.radians(a))) for a in range(0, 360, 6)]
        elif k == "DB":
            a, b = points(v)
            cur["p"] += arc(x, a, b, cw)
        else:
            raise SystemExit("unbekannte Zeile: " + line)
    out = []
    for q in raw:
        p = q["p"]
        if len(p) > 3 and math.dist(p[0], p[-1]) < 5.0:
            p = p[:-1]
        if max(a[0] for a in p) < -HALF or min(a[0] for a in p) > HALF or max(a[1] for a in p) < -HALF or min(a[1] for a in p) > HALF:
            continue
        if len(p) > 80:
            h = len(p) // 2
            p = thin(p[:h + 1])[:-1] + thin(p[h:] + p[:1])[:-1]
        lo, hi = level(q["AL"]), level(q["AH"])
        name, when = title(q["AN"])
        out.append([q["c"], name, when, round(lo[0], 1), lo[1], round(hi[0], 1), hi[1], plan(q["c"], when), [round(c) for a in p for c in a]])
    with open(OUT + "/airspace.json", "w", encoding="utf-8") as f:
        json.dump({"stand": stand, "quelle": "DFS Deutsche Flugsicherung GmbH, CC BY 4.0", "list": out}, f, ensure_ascii=False, separators=(",", ":"))
    print("%d Lufträume, Stand %s" % (len(out), stand))


main()
