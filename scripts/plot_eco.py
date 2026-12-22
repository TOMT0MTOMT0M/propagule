"""Trace une chronique d'écosystème (sortie de l'exemple `chronicle` de eco_sim) en PNG.

Usage : python scripts/plot_eco.py out/eco/chronicle-1.csv [autres.csv ...]
"""

import csv
import sys
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROLES = {
    "photosynthesis": ("Photosynthèse", "#2a9d4a"),
    "absorption": ("Absorption", "#3b7dd8"),
    "scavenging": ("Charognage", "#c98a1b"),
    "predation": ("Prédation", "#c8393b"),
}


def read(path):
    with open(path, encoding="utf-8", newline="") as file:
        return list(csv.DictReader(file))


def plot(path):
    rows = read(path)
    water = read(path.with_name(path.stem + "-water.csv"))
    time = [int(row["generation"]) for row in water]
    index = {generation: i for i, generation in enumerate(time)}
    by_role = {role: [0.0] * len(time) for role in ROLES}
    richness = {role: [0] * len(time) for role in ROLES}
    counts = defaultdict(lambda: [float("nan")] * len(time))
    roles = {}
    for row in rows:
        i = index[int(row["generation"])]
        by_role[row["role"]][i] += int(row["biomass"]) / 1e6
        richness[row["role"]][i] += 1
        counts[row["species"]][i] = int(row["count"]) or float("nan")
        roles[row["species"]] = row["role"]

    figure, axes = plt.subplots(4, 1, figsize=(13, 14), sharex=True)
    colours = [colour for _, colour in ROLES.values()]
    names = [name for name, _ in ROLES.values()]
    for role, (name, colour) in ROLES.items():
        axes[0].plot(time, by_role[role], color=colour, label=name, lw=1.3)
    axes[0].set_yscale("symlog", linthresh=1)
    axes[0].set_ylabel("Biomasse (millions)")
    axes[0].legend(ncol=4, loc="lower right", fontsize=8)
    for species, values in counts.items():
        axes[1].plot(time, values, color=ROLES[roles[species]][1], lw=0.8, alpha=0.75)
    axes[1].set_yscale("log")
    axes[1].set_ylabel("Effectif de chaque espèce")
    axes[2].stackplot(time, richness.values(), colors=colours, labels=names, alpha=0.85)
    axes[2].set_ylabel("Espèces vivantes")
    for key, name, colour in (
        ("nutrients", "Nutriments", "#6b4fb3"),
        ("organics", "Matière dissoute", "#3b7dd8"),
        ("detritus", "Restes", "#c98a1b"),
    ):
        axes[3].plot(time, [int(r[key]) / 1e6 for r in water], color=colour, label=name, lw=1)
    axes[3].set_ylabel("Ressources (millions)")
    axes[3].set_xlabel("Génération")
    axes[3].legend(ncol=3, loc="upper right", fontsize=8)
    for axis in axes:
        axis.grid(alpha=0.25)
        axis.margins(x=0)
    figure.suptitle(f"Écosystème L2 : {path.stem}")
    figure.tight_layout()
    target = path.with_suffix(".png")
    figure.savefig(target, dpi=90)
    plt.close(figure)
    print(target)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    for argument in sys.argv[1:]:
        plot(Path(argument))
