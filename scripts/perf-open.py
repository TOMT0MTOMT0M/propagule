"""Résume un passage de `perf-open.sh` : temps d'image après l'installation, puis temps de carte par passe."""
import csv
import json
import os
import re
import sys
import time

base, name = sys.argv[1], os.path.basename(sys.argv[1])


def light():
    """Part of the run (0 to 1) during which a windowless game ran elsewhere: the log of light places says so."""
    clock = lambda told: sum(int(n) * k for n, k in zip(told.split(":"), (3600, 60, 1)))
    marks = [l.split()[0] for l in open(base + ".voisins") if l.strip()]
    journal = os.path.join(os.path.dirname(__file__), "..", "out", "studio", "leger.log")
    if len(marks) < 2 or not os.path.exists(journal):
        return 0.0
    day = time.strftime("%Y-%m-%d", time.localtime(os.path.getmtime(base + ".voisins")))
    first, last = clock(marks[0]), clock(marks[-1])
    spans, open_ones = [], {}
    for line in open(journal, encoding="utf-8", errors="replace"):
        told = re.match(r"(\S+) (\S+) ([-+]) (?:place \d+ )?(.*), (?:attendu )?(\d+) s", line)
        if not told or told[1] != day:
            continue
        at = clock(told[2])
        if told[3] == "+":
            open_ones[told[4]] = at
        else:
            open_ones.pop(told[4], None)
            spans.append((at - int(told[5]), at))
    # Pas encore rendue : une place ne se garde pas plus d'un quart d'heure.
    spans += [(at, at + 900) for at in open_ones.values()]
    seconds = set()
    for start, end in spans:
        seconds.update(range(max(start, first), min(end, last)))
    return len(seconds) / max(last - first, 1)


def verdict():
    log = open(base + ".log", encoding="utf-8", errors="replace").read()
    errors = re.findall(r"^(?:SCRIPT ERROR|SHADER ERROR|ERROR: RUBAN).*", log, re.M)
    near = [l.split() for l in open(base + ".voisins") if len(l.split()) >= 4]
    load = sorted(int(l[2]) for l in near if len(l) == 5 and l[2].isdigit())
    heat = max((float(l[-2].rstrip(",")) for l in near), default=0)
    for line in errors[:5]:
        print(line)
    print(
        "PERF-OPEN: %s (%s, windowless neighbour %.0f %% of the time, cpu median %s %%, card %.0f °C at most, script or shader errors %d)"
        % ("POLLUTED" if any(int(l[1]) > 1 for l in near) else "CPU SHARED" if light() > 0.05 else "CLEAN", name, 100 * light(), load[len(load) // 2] if load else "?", heat, len(errors))
    )


# Les coupes : une ligne par famille, ses quatre passes, et l'écart à la moyenne des références.
if sys.argv[2] == "coupes":
    PARTS = (("mouv", "Motion Pass"), ("prepasse", "Depth Pre-Pass"), ("ombres", "Shadows"), ("opaque", "Opaque Pass"))
    cuts = []
    for line in open(base + ".log", encoding="utf-8", errors="replace"):
        head = re.match(r"CUT ([\w-]+): mean ([\d.]+) ms, worst ([\d.]+), gpu ([\d.]+) ms, ([\d.]+) M tris, (\d+) draws", line)
        part = re.match(r"PASS ([\d.]+) ms  (.*)", line)
        if head:
            cuts.append((head[1], [float(v) for v in head.groups()[1:]], {}))
        elif part and cuts:
            for key, word in PARTS:
                if word in part[2]:
                    cuts[-1][2][key] = cuts[-1][2].get(key, 0.0) + float(part[1])
    marks = [c for c in cuts if c[0] == "reference"]
    if not marks:
        sys.exit("PERF-OPEN: FAIL %s, no reference (see %s.log)" % (name, base))
    card = sum(c[1][2] for c in marks) / len(marks)
    print("%-20s %7s %7s %7s %7s | %s" % ("coupe", "carte", "écart", "Mtri", "appels", " ".join("%8s" % k for k, _ in PARTS)))
    for title, (_, _, gpu, tris, draws), parts in cuts:
        print("%-20s %7.2f %+7.2f %7.2f %7d | %s" % (title, gpu, gpu - card, tris, draws, " ".join("%8.2f" % parts.get(k, 0.0) for k, _ in PARTS)))
    verdict()
    sys.exit()

# Les scripts : ms par image dessinée, par fichier puis par fonction. Le profileur ralentit ce qu'il mesure.
if sys.argv[2] == "scripts":
    told = re.search(r"SCRIPTS: (\d+) frames, (\d+) physics steps", open(base + ".log", encoding="utf-8", errors="replace").read())
    if not told or not os.path.exists(base + ".json"):
        sys.exit("PERF-OPEN: FAIL %s, no profile (see %s.log and .sink)" % (name, base))
    frames = int(told[1])
    table = json.load(open(base + ".json", encoding="utf-8"))
    files = {}
    for row in table:
        path = row["name"].split("::")[0]
        files[path] = files.get(path, 0.0) + row["self"]
    print("%d frames, %d physics steps, %.2f ms of script per frame" % (frames, int(told[2]), sum(files.values()) * 1000 / frames))
    for path, spent in sorted(files.items(), key=lambda e: -e[1])[:25]:
        print("%8.3f ms  %s" % (spent * 1000 / frames, path))
    print("-- functions: self ms, total ms, calls per frame")
    for row in sorted(table, key=lambda r: -r["self"])[:40]:
        print("%8.3f %8.3f %8.1f  %s" % (row["self"] * 1000 / frames, row["total"] * 1000 / frames, row["calls"] / frames, row["name"]))
    verdict()
    sys.exit()

skip = float(sys.argv[2])
if not os.path.exists(base + ".csv"):
    sys.exit("PERF-OPEN: FAIL %s, no frames written (see %s.log)" % (name, base))
rows = [(float(r["t_s"]), float(r["frame_ms"])) for r in csv.DictReader(open(base + ".csv"))]
kept = sorted(ms for t, ms in rows if t > skip)
if len(kept) < 100:
    sys.exit("PERF-OPEN: FAIL %s, only %d frames after %.0f s" % (name, len(kept), skip))
quality = re.search(r"quality (\w+)", open(base + ".log", encoding="utf-8", errors="replace").read())
print(
    "OPEN %s: mean %.2f ms, median %.2f, p99 %.2f, worst %.1f, over 33.3 ms: %d, over 50: %d, %d frames, %s"
    % (
        name, sum(kept) / len(kept), kept[len(kept) // 2], kept[int(len(kept) * 0.99)], kept[-1],
        sum(ms > 33.3 for ms in kept), sum(ms > 50 for ms in kept), len(kept), quality[1] if quality else "?",
    )
)
sums, count = {}, 0
if os.path.exists(base + ".csv.passes.jsonl"):
    for line in open(base + ".csv.passes.jsonl", encoding="utf-8"):
        try:
            row = json.loads(line)
        except ValueError:
            continue
        if row.get("t", 0) > skip and "gpu" in row:
            count += 1
            for key, value in row.items():
                if key.startswith(("gpu", "cpu", "tris", "draws")) and isinstance(value, (int, float)):
                    sums[key] = sums.get(key, 0.0) + value
for key, value in sorted(sums.items(), key=lambda e: -e[1]):
    if value / count >= 0.15:
        print("  %9.2f  %s" % (value / count, key))
verdict()
