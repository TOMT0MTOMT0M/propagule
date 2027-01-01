"""Journal commun des jeux qui se ferment d'un coup : out/studio/arrets.log de l'arbre principal, une ligne par arrêt.

Appelé par lance-rapport.py et leger-lance.py. Le rapport de Windows se lit avec `python scripts/lit-rapport.py`.
"""
import os
import time

STUDIO = "T:/propagule/out/studio"


def noter_arret(code, command):
    line = "%s 0x%08X dans %s : %s\n" % (
        time.strftime("%Y-%m-%d %H:%M:%S"), code & 0xFFFFFFFF, os.getcwd().replace("\\", "/"), " ".join(command[1:])[:400])
    try:
        with open(STUDIO + "/arrets.log", "a", encoding="utf-8") as log:
            log.write(line)
    except OSError as error:
        print("ARRETS: not written, %s" % error, flush=True)
