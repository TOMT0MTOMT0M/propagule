"""Résume un passage de `perf-open.sh` : temps d'image après l'installation, puis temps de carte par passe."""
import csv
import json
import os
import re
import sys

base, skip = sys.argv[1], float(sys.argv[2])
name = os.path.basename(base)
if not os.path.exists(base + ".csv"):
    sys.exit("PERF-OPEN: FAIL %s, no frames written (see %s.log)" % (name, base))
rows = [(float(r["t_s"]), float(r["frame_ms"])) for r in csv.DictReader(open(base + ".csv"))]
kept = sorted(ms for t, ms in rows if t > skip)
if len(kept) < 100:
    sys.exit("PERF-OPEN: FAIL %s, only %d frames after %.0f s" % (name, len(kept), skip))
log = open(base + ".log", encoding="utf-8", errors="replace").read()
errors = len(re.findall(r"^(?:SCRIPT ERROR|SHADER ERROR)", log, re.M))
quality = re.search(r"quality (\w+)", log)
near = [l.split() for l in open(base + ".voisins") if len(l.split()) >= 4]
others = sum(int(l[1]) > 1 for l in near)
load = sorted(int(l[2]) for l in near if l[2].isdigit())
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
print(
    "PERF-OPEN: %s (%s, cpu median %s %%, script or shader errors %d)"
    % ("POLLUTED" if others else "CLEAN", name, load[len(load) // 2] if load else "?", errors)
)
