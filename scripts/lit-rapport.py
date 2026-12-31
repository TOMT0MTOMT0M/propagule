"""Dit où un programme a planté, d'après le rapport de Windows (.dmp) : module, adresse, et la pile devinée.

    python scripts/lit-rapport.py [fichier.dmp]     sans fichier : le dernier rapport de Godot

La pile part de l'instruction fautive. Elle est devinée : toute valeur de la pile du fil fautif qui tombe dans un module chargé, dans l'ordre. Des
restes d'appels finis s'y mêlent. Les adresses sont relatives au module : elles se comparent d'un rapport à l'autre.
"""
import glob
import os
import struct
import sys

THREADS, MODULES, EXCEPTION = 3, 4, 6
MOST = 40
# Premier retour de pile du défaut de GDScript 4.8 décrit dans docs/technique/gdscript-et-fils.md.
FIRST_RUN = "Godot_v4.8-stable_win64.exe+0x660538"


def newest():
    found = glob.glob(os.path.join(os.environ["LOCALAPPDATA"], "CrashDumps", "Godot_v4.8*.dmp"))
    return max(found, key=os.path.getmtime) if found else None


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else newest()
    if not path:
        print("RAPPORT: none")
        return 1
    data = open(path, "rb").read()
    get = lambda form, at: struct.unpack_from("<" + form, data, at)
    _, _, count, table = get("4sIII", 0)
    streams = {}
    for i in range(count):
        kind, _, at = get("III", table + 12 * i)
        streams[kind] = at
    modules = []
    at = streams[MODULES]
    for i in range(get("I", at)[0]):
        base, size, _, _, name = get("QIIII", at + 4 + 108 * i)
        text = data[name + 4 : name + 4 + get("I", name)[0]].decode("utf-16-le")
        modules.append((base, size, os.path.basename(text)))

    def where(value):
        for base, size, name in modules:
            if base <= value < base + size:
                return "%s+0x%x" % (name, value - base)

    at = streams[EXCEPTION]
    thread, _, code, _, _, address = get("IIIIQQ", at)
    extra = get("I", at + 32)[0]
    about = get("%dQ" % min(extra, 2), at + 40) if extra else ()
    print("RAPPORT: %s" % os.path.basename(path))
    print("  code 0x%08X, thread %d, at %s" % (code, thread, where(address) or hex(address)))
    if code == 0xC0000005 and len(about) == 2:
        print("  %s of 0x%x" % ({0: "read", 1: "write", 8: "execution"}.get(about[0], "?"), about[1]))
    # Registre RSP du contexte fautif : au-dessous, c'est la pile de Windows qui écrit le rapport.
    top = get("Q", get("I", streams[EXCEPTION] + 164)[0] + 0x98)[0]
    at = streams[THREADS]
    for i in range(get("I", at)[0]):
        ident, _, _, _, _, start, size, memory = get("IIIIQQII", at + 4 + 48 * i)
        if ident == thread:
            if start <= top < start + size:
                memory, size = memory + top - start, start + size - top
            shown = [where(v) for (v,) in struct.iter_unpack("<Q", data[memory : memory + size // 8 * 8])]
            if shown and shown[0] == FIRST_RUN:
                print("  CONNU: premier passage de GDScript sur plusieurs fils (docs/technique/gdscript-et-fils.md)")
            for line in [s for s in shown if s][:MOST]:
                print("    " + line)
    return 0


sys.exit(main())
