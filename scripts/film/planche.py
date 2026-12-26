"""Planche d'images de prises, avec le nom et l'instant de chacune (3 par ligne).

    python scripts/film/planche.py --projet=<p> <sortie.jpg> <plan|image>[@seconde] …
    python scripts/film/planche.py --projet=<p> <sortie.jpg> <plan> … --images=12 [--de=1.0] [--duree=5.8]

--images : autant d'images réparties dans chaque plan donné, sur toute sa longueur ou sur la partie utile (--de, --duree).
Juger un plan sur six à douze images : trois cachent les défauts de cadrage. Un plan se cherche dans plans/ du projet
(« 7a-foret », « essai-7a-foret », « 7a-foret-2.jpg ») ; un chemin entier marche aussi.
"""
import subprocess
import sys
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageDraw

from projet import projet

sys.stdout.reconfigure(encoding="utf-8")
PLANS = projet("PLANCHE") / "plans"
O = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
libres = [a for a in sys.argv[1:] if not a.startswith("--")]
if len(libres) < 2 or set(O) - {"projet", "images", "de", "duree"}:
    sys.exit("PLANCHE: FAIL usage : planche.py --projet=<p> <sortie.jpg> <plan>[@seconde] … [--images=12 --de=1.0 --duree=5.8]")
demandes = []
for a in libres[1:]:
    nom, _, t = a.partition("@")
    fichier = PLANS / (nom if Path(nom).suffix else nom + ".mp4")
    if "images" not in O:
        demandes.append((fichier, float(t or 0)))
        continue
    dit = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(fichier)], capture_output=True, text=True).stdout.strip()
    if not dit:
        sys.exit(f"PLANCHE: FAIL illisible ou absent : {fichier}")
    de, n = float(O.get("de", 0)), int(O["images"])
    duree = float(O.get("duree", float(dit) - de))
    demandes += [(fichier, de + duree * (i + 0.5) / n) for i in range(n)]
cases, manque = [], []
for fichier, t in demandes:
    # Une image fixe ne se lit pas avec -ss.
    d = subprocess.run(["ffmpeg", "-v", "error", *(["-ss", f"{t:.3f}"] if t else []), "-i", str(fichier), "-frames:v", "1", "-vf", "scale=640:360", "-f", "image2pipe", "-c:v", "png", "-"], stdin=subprocess.DEVNULL, capture_output=True).stdout
    im = Image.open(BytesIO(d)).convert("RGB") if d else Image.new("RGB", (640, 360), (90, 0, 0))
    ImageDraw.Draw(im).text((8, 8), f"{fichier.stem} {t:.2f} s", fill="white", stroke_width=2, stroke_fill="black")
    cases.append(im)
    if not d:
        manque.append(f"{fichier.name} à {t:.2f} s")
s = Image.new("RGB", (1920, 360 * -(-len(cases) // 3)))
for i, c in enumerate(cases):
    s.paste(c, (i % 3 * 640, i // 3 * 360))
Path(libres[0]).parent.mkdir(parents=True, exist_ok=True)
s.save(libres[0], quality=90)
print(f"PLANCHE: FAIL pas d'image : {', '.join(manque)}" if manque else f"PLANCHE: PASS {libres[0]}, {len(cases)} images")
sys.exit(bool(manque))
