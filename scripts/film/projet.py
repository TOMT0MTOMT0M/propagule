"""Où est le dépôt, et quel est le projet donné par --projet= : la même règle que projet.sh."""
import re
import subprocess
import sys
from pathlib import Path

ICI = Path(__file__).absolute().parent
# L'arbre principal, même depuis une copie de travail : c'est lui qui porte out/.
RACINE = Path(subprocess.run(["git", "-C", str(ICI), "rev-parse", "--path-format=absolute", "--git-common-dir"], capture_output=True, text=True, encoding="utf-8", check=True).stdout.strip()).parent


def projet(outil):
    """Le dossier de --projet=<nom sous out/film/, ou dossier>. `outil` : le mot du verdict en cas d'échec."""
    dit = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--projet=")), "")
    if not dit:
        sys.exit(f"{outil}: FAIL projet manquant : --projet=<nom sous out/film/, ou dossier>")
    # Un chemin relatif part de l'arbre principal, un chemin entier reste tel quel.
    dossier = RACINE / (dit if re.search(r"[/\\]", dit) else f"out/film/{dit}")
    if not dossier.is_dir():
        sys.exit(f"{outil}: FAIL projet absent : {dossier}")
    return dossier
