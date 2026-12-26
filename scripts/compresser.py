"""Partie « images et parcours » de scripts/compresser.sh (décision 162). Ne pas appeler à la main.

    python scripts/compresser.py <qualité> <âge en heures> <essai 0|1> <liste des films et sons> <cible>...
    python scripts/compresser.py --poser <provisoire> <définitif>
    python scripts/compresser.py --sous <out du projet> <cible>       (code 0 si la cible est dedans)
    python scripts/compresser.py --largeur <film.rgb> <largeur> <hauteur>

Change les .png et .ppm de 300 Ko et plus en .jpg (couleur pleine), supprime l'original après relecture du
.jpg, et écrit dans <liste des films et sons> les .rgb, .avi et .wav trouvés : le script appelant s'en charge
avec ffmpeg. Dernière ligne : « BILAN n avant après laissés échecs » (octets).

Tout fichier compressé s'écrit sous un nom provisoire, se relit, est forcé sur le disque, puis prend son nom :
un arrêt au milieu, même un gel du PC, laisse l'original. `--poser` fait ces deux derniers pas pour un film ou
un son.

Un dossier n'est pas parcouru si c'est une copie du projet (il contient .git), un cache de Godot, un dossier
de compilation, un dossier de jeu d'essai (appdata, data-*) ou la version jouable : on n'y trouve que des
fichiers du jeu, jamais des captures.
"""
import os
import sys
import time

from PIL import Image, ImageChops, ImageStat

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
        keep = top_marked or "GARDER-PNG" in files or os.path.dirname(folder) in marked
        if keep:
            marked.add(folder)
        for name in files:
            yield os.path.join(folder, name), keep


def settle(draft, final):
    """Force `draft` sur le disque, puis lui donne son nom, sans jamais écraser un fichier déjà là."""
    with open(draft, "r+b") as file:
        os.fsync(file.fileno())
    os.rename(draft, final)  # sous Windows, échoue si `final` existe


def shrink(path, dst, quality):
    """Écrit `dst` à partir de l'image `path`. Faux si l'image doit rester telle quelle."""
    draft = f"{dst}.{os.getpid()}.part"
    try:
        with Image.open(path) as im:
            im.load()
            # Gris 16 bits ou flottant (hauteurs, mesures), plusieurs images : le JPG les abîmerait.
            if im.mode[0] in "IF" or getattr(im, "n_frames", 1) > 1:
                return False
            if im.mode in ("RGBA", "LA", "PA") or "transparency" in im.info:
                if im.convert("RGBA").getchannel("A").getextrema()[0] < 255:
                    return False
            dims = im.size
            if im.format == "PPM" and os.path.getsize(path) > dims[0] * dims[1] * 3 + 4096:
                return False  # plusieurs images à la suite dans le même fichier
            im.convert("RGB").save(draft, "JPEG", quality=quality, subsampling=0, optimize=True)
        with Image.open(draft) as back:
            back.load()
            if back.size != dims:
                raise ValueError("dimensions différentes après relecture")
        if os.path.getsize(draft) >= os.path.getsize(path):
            return False
        settle(draft, dst)
        return True
    finally:
        if os.path.exists(draft):
            os.remove(draft)


def true_width(path, width, height):
    """Largeur qui range le mieux les lignes de ce film brut : `width` si elle est juste.

    À la bonne largeur, deux lignes voisines se ressemblent ; à une autre, l'image est brouillée. Le poids du
    fichier ne le dit pas : un film 1920x1080 lu en 960x540 tombe juste, avec quatre fois plus d'images.
    """
    frame = width * height * 3
    count = os.path.getsize(path) // frame
    tried = {width, height, width * 2, width // 2, width * 4, 480, 640, 720, 960, 1080, 1280, 1440, 1920, 2560, 3840}
    score = dict.fromkeys(tried, 0.0)
    with open(path, "rb") as film:
        for part in (0.25, 0.5, 0.75):
            film.seek(int(count * part) * frame)
            data = film.read(max(frame, 3840 * 3 * 8))
            for wide in tried:
                rows = len(data) // (wide * 3)
                if rows < 3:
                    score[wide] = float("inf")
                    continue
                image = Image.frombytes("RGB", (wide, rows), data[: wide * rows * 3])
                gap = ImageChops.difference(image.crop((0, 1, wide, rows)), image.crop((0, 0, wide, rows - 1)))
                score[wide] += sum(ImageStat.Stat(gap).mean)
    best = min(score, key=score.get)
    return best if score[best] < score[width] * 0.7 else width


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
        for path, keep in entries:
            ext = os.path.splitext(path)[1].lower()
            if ext not in IMAGES and ext not in MEDIA:
                continue
            dst = os.path.splitext(path)[0] + ".jpg"
            try:
                size, born = os.path.getsize(path), os.path.getmtime(path)
                if keep or born > limit:
                    kept += 1
                elif ext in MEDIA:
                    media.append(path)
                elif size < MIN_IMAGE:
                    kept += 1
                elif os.path.exists(dst):
                    if born > os.path.getmtime(dst):
                        raise ValueError("un .jpg plus ancien porte déjà ce nom : retirer celui des deux qui ne sert plus")
                    kept += 1
                elif dry:
                    done += 1
                    before += size
                elif shrink(path, dst, quality):
                    os.remove(path)
                    done += 1
                    before += size
                    after += os.path.getsize(dst)
                else:
                    kept += 1
            except Exception as error:
                failed += 1
                print(f"  échec, original gardé : {path} ({error})")
    with open(media_list, "w", encoding="utf-8", newline="\n") as out:
        out.write("".join(p.replace("\\", "/") + "\n" for p in media))
    print(f"BILAN {done} {before} {after} {kept} {failed}")


if __name__ == "__main__":
    if sys.argv[1] == "--poser":
        settle(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == "--sous":
        root, target = (os.path.normcase(os.path.realpath(p)) for p in sys.argv[2:4])
        sys.exit(0 if target.startswith(root + os.sep) else 1)
    elif sys.argv[1] == "--largeur":
        print(true_width(sys.argv[2], int(sys.argv[3]), int(sys.argv[4])))
    else:
        main()
