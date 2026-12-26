"""Partie « images et parcours » de scripts/compresser.sh (décision 162). Ne pas appeler à la main.

    python scripts/compresser.py <qualité> <âge en heures> <essai 0|1> <liste des films et sons> <cible>...

Change les .png et .ppm de 300 Ko et plus en .jpg (couleur pleine), supprime l'original après relecture du
.jpg, et écrit dans <liste des films et sons> les .rgb, .avi et .wav trouvés : le script appelant s'en charge
avec ffmpeg. Dernière ligne : « BILAN n avant après laissés échecs » (octets).

Un dossier n'est pas parcouru si c'est une copie du projet (il contient .git), un cache de Godot, un dossier
de compilation, un dossier de jeu d'essai (appdata, data-*) ou la version jouable : on n'y trouve que des
fichiers du jeu, jamais des captures.
"""
import os
import sys
import time

from PIL import Image

SKIP_NAMES = {".godot", ".git", "target", "cible", "jouable", "refs", "node_modules"}
IMAGES = (".png", ".ppm")
MEDIA = (".rgb", ".avi", ".wav")
MIN_IMAGE = 300 * 1024


def skipped(name):
    low = name.lower()
    return low in SKIP_NAMES or "appdata" in low or low.startswith("data-")


def marked_above(folder):
    """Vrai si ce dossier ou un de ses parents, jusqu'à out/, porte un fichier GARDER-PNG."""
    folder = os.path.abspath(folder)
    while True:
        if os.path.exists(os.path.join(folder, "GARDER-PNG")):
            return True
        parent = os.path.dirname(folder)
        if parent == folder or os.path.basename(folder).lower() == "out":
            return False
        folder = parent


def walk(root):
    marked = set()  # dossiers sous GARDER-PNG : la marque vaut pour tout ce qu'ils contiennent
    top_marked = marked_above(root)
    for folder, dirs, files in os.walk(root):
        if ".git" in dirs or ".git" in files:
            dirs[:] = []
            continue
        dirs[:] = [d for d in dirs if not skipped(d)]
        keep_png = top_marked or "GARDER-PNG" in files or os.path.dirname(folder) in marked
        if keep_png:
            marked.add(folder)
        for name in files:
            yield os.path.join(folder, name), keep_png


def main():
    quality, age_hours, dry = int(sys.argv[1]), float(sys.argv[2]), sys.argv[3] == "1"
    media_list, targets = sys.argv[4], sys.argv[5:]
    limit = time.time() - age_hours * 3600
    done = before = after = kept = failed = 0
    media = []
    for target in targets:
        if os.path.isdir(target):
            entries = walk(target)
        else:
            entries = [(target, marked_above(os.path.dirname(target) or "."))]
        for path, keep_png in entries:
            ext = os.path.splitext(path)[1].lower()
            if ext in MEDIA:
                try:
                    if os.path.getmtime(path) <= limit:
                        media.append(path)
                    else:
                        kept += 1
                except OSError:
                    pass
                continue
            if ext not in IMAGES:
                continue
            dst = os.path.splitext(path)[0] + ".jpg"
            try:
                size = os.path.getsize(path)
                if keep_png or size < MIN_IMAGE or os.path.exists(dst) or os.path.getmtime(path) > limit:
                    kept += 1
                    continue
                if dry:
                    done += 1
                    before += size
                    continue
                with Image.open(path) as im:
                    im.load()
                    if im.mode in ("RGBA", "LA", "PA") or "transparency" in im.info:
                        if im.convert("RGBA").getchannel("A").getextrema()[0] < 255:
                            kept += 1
                            continue
                    dims = im.size
                    im.convert("RGB").save(dst, "JPEG", quality=quality, subsampling=0, optimize=True)
                with Image.open(dst) as back:
                    back.load()
                    if back.size != dims:
                        raise ValueError("dimensions différentes après relecture")
                os.remove(path)
                done += 1
                before += size
                after += os.path.getsize(dst)
            except Exception as error:  # l'original reste, le .jpg à moitié écrit part
                failed += 1
                print(f"  échec, original gardé : {path} ({error})")
                try:
                    if os.path.exists(dst) and os.path.exists(path):
                        os.remove(dst)
                except OSError:
                    pass
    with open(media_list, "w", encoding="utf-8", newline="\n") as out:
        out.write("".join(p.replace("\\", "/") + "\n" for p in media))
    print(f"BILAN {done} {before} {after} {kept} {failed}")


if __name__ == "__main__":
    main()
