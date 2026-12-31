#!/usr/bin/env python3
"""Textes du jeu : les relever tous, puis reporter des corrections.

    python scripts/textes.py extract [sortie.json]
        Relève tout texte que le joueur peut lire (chaînes des scripts et des scènes
        de `godot/`), avec son fichier et sa ligne. Sortie par défaut : out/textes/textes.json.

    python scripts/textes.py apply corrections.json [--dry]
        Reporte dans les fichiers les corrections exportées par la page de relecture :
        une liste de {"file", "line", "old", "new"}. Une correction dont l'ancien texte
        n'est plus à sa place est refusée, jamais devinée.

Le relevé est large exprès : mieux vaut une chaîne technique de trop, qu'on ignore,
qu'un texte du jeu oublié. Les scènes de preuve, les bancs et les outils sont écartés.
"""
import hashlib
import json
import os
import re
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
GODOT = os.path.join(ROOT, "godot")

SKIP_DIRS = {".godot", "addons", "tools", "scripts", "trailer", "bake"}
SKIP_FILE = re.compile(r"(_proof|_bench|_probe|_preview|_test|_check|_count|_sonde)\.gd$|^_")
SKIP_LINE = re.compile(
    r"^\s*(print|printerr|prints|print_rich|push_error|push_warning|assert|printraw)\s*\("
    r"|\b(preload|load|get_node|get_node_or_null|has_node|find_child|has_method|call|call_deferred"
    r"|emit_signal|connect|is_action|get_action|add_to_group|is_in_group|set_shader_parameter"
    r"|get_shader_parameter|has_meta|get_meta|set_meta|set_instance_shader_parameter"
    r"|get_setting|set_setting|has_setting|get_cmdline|begins_with|ends_with|trim_prefix|trim_suffix"
    r"|OS\.|FileAccess|DirAccess|ResourceLoader|JSON\.|ClassDB|Engine\.|ProjectSettings)\b"
)
STRING = re.compile(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'')
ACCENT = re.compile(r"[éèêëàâäùûüçîïôöœÉÈÊÀÂÙÛÇÎÔŒ’…«»]")
WORD = re.compile(r"[A-Za-zÀ-ÿœŒ]{2,}")
TECH = re.compile(r"^[a-z0-9_./:%@#\-\[\]{}<>=+*,;()|\\ ]*$")
LOG = re.compile(r"^[A-Z][A-Z0-9_\- ]{2,}[:=]")
PATH = re.compile(r"^(res|user|uid)://|\.(gd|tscn|png|jpg|wav|ogg|mp3|json|glsl|gdshader|tres|res|dll|md|txt|log)\b")
SHADER = re.compile(r"\b(uniform|vec[234]|sampler2D|shader_type|render_mode|void )\b")
CAMEL = re.compile(r"^[A-Z][a-z0-9]+(?:[A-Z0-9][a-z0-9]*)+$")
TEXT_HINT = re.compile(r"text|title|label|words|tooltip|caption|name|\btr\(|hint|note|line|tip|say|title", re.I)
SINGLE = re.compile(r"^[A-ZÀ-ÝŒ][a-zà-ÿœ’'\-]{2,}[ ?!.…:]*$")


def strip_comment(line):
    """Coupe le commentaire de fin de ligne, sans toucher aux # dans les chaînes."""
    out, quote, skip = [], None, False
    for ch in line:
        if skip:
            out.append(ch)
            skip = False
        elif quote:
            out.append(ch)
            if ch == "\\":
                skip = True
            elif ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
            out.append(ch)
        elif ch == "#":
            break
        else:
            out.append(ch)
    return "".join(out)


def is_player_text(raw, line, in_ui):
    text = raw.strip()
    if len(text) < 2 or PATH.search(text) or LOG.match(text) or SHADER.search(text):
        return False
    words = WORD.findall(text)
    if not words:
        return False
    if TECH.match(text) and not ACCENT.search(text):
        # identifiant, clé, format : aucune majuscule, aucun accent
        return False
    if ACCENT.search(text):
        return True
    if " " in text and len(words) >= 2:
        # phrase sans accent : au moins un mot en minuscules d'au moins trois lettres
        return any(w.islower() and len(w) >= 3 for w in words) and not text.isupper()
    if SINGLE.match(text) and not CAMEL.match(text):
        return bool(in_ui or TEXT_HINT.search(line))
    return False


def extract():
    items = []
    for base, dirs, files in os.walk(GODOT):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
        rel_dir = os.path.relpath(base, ROOT).replace("\\", "/")
        top = rel_dir.split("/")[1] if "/" in rel_dir else ""
        in_ui = top in ("ui", "game", "editor", "kyste", "opening", "shore", "world")
        for name in sorted(files):
            if name.endswith(".gd"):
                if SKIP_FILE.search(name):
                    continue
            elif not name.endswith(".tscn"):
                continue
            path = os.path.join(base, name)
            rel = os.path.relpath(path, ROOT).replace("\\", "/")
            try:
                lines = open(path, encoding="utf-8").read().split("\n")
            except (OSError, UnicodeDecodeError):
                continue
            for number, full in enumerate(lines, 1):
                if name.endswith(".tscn"):
                    if not re.match(r"^(text|placeholder_text|tooltip_text|title|dialog_text) = ", full):
                        continue
                    line = full
                else:
                    if full.lstrip().startswith("#"):
                        continue
                    line = strip_comment(full)
                    if SKIP_LINE.search(line):
                        continue
                for index, match in enumerate(STRING.finditer(line)):
                    raw = match.group(1) if match.group(1) is not None else match.group(2)
                    if raw is None or not is_player_text(raw, line, in_ui):
                        continue
                    if match.start() > 0 and line[match.start() - 1] in "&^$":
                        continue  # nom interne (&"...") ou chemin de nœud (^"...")
                    items.append(
                        {
                            "id": "%s:%d:%d" % (rel, number, index),
                            "file": rel,
                            "line": number,
                            "text": raw,
                            "code": line.strip()[:160],
                        }
                    )
    seen = {}
    for item in items:
        # clé stable même si la ligne bouge : fichier, texte, rang de ce texte dans le fichier
        base = item["file"] + "|" + item["text"]
        seen[base] = seen.get(base, 0) + 1
        item["k"] = hashlib.md5(("%s|%d" % (base, seen[base])).encode("utf-8")).hexdigest()[:12]
    return items


def cmd_extract(args):
    out = args[0] if args else os.path.join(ROOT, "out", "textes", "textes.json")
    items = extract()
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("[\n")
        handle.write(",\n".join(json.dumps(item, ensure_ascii=False) for item in items))
        handle.write("\n]\n")
    files = len({item["file"] for item in items})
    print("TEXTES: %d textes dans %d fichiers -> %s" % (len(items), files, out))


def cmd_apply(args):
    dry = "--dry" in args
    args = [a for a in args if a != "--dry"]
    if not args:
        sys.exit("usage: textes.py apply corrections.json [--dry]")
    fixes = json.load(open(args[0], encoding="utf-8"))
    done, refused = 0, []
    by_file = {}
    for fix in fixes:
        by_file.setdefault(fix["file"], []).append(fix)
    for rel, group in sorted(by_file.items()):
        path = os.path.join(ROOT, rel)
        if not os.path.isfile(path) or not os.path.normpath(path).startswith(GODOT):
            refused += [(fix, "fichier absent ou hors de godot/") for fix in group]
            continue
        lines = open(path, encoding="utf-8").read().split("\n")
        for fix in group:
            old, new = fix["old"], fix["new"]
            if old == new:
                continue
            if '"' in new.replace('\\"', "") or "\n" in new:
                refused.append((fix, "guillemet droit ou saut de ligne brut dans le nouveau texte"))
                continue
            placed = False
            for offset in (0, -1, 1, -2, 2, -3, 3):
                at = fix["line"] - 1 + offset
                if 0 <= at < len(lines):
                    for quote in ('"', "'"):
                        token = quote + old + quote
                        if lines[at].count(token) == 1:
                            lines[at] = lines[at].replace(token, quote + new + quote)
                            placed = True
                            break
                if placed:
                    break
            if placed:
                done += 1
            else:
                refused.append((fix, "ancien texte introuvable autour de la ligne"))
        if not dry:
            with open(path, "w", encoding="utf-8", newline="\n") as handle:
                handle.write("\n".join(lines))
    for fix, why in refused:
        print("REFUS %s:%s : %s" % (fix.get("file"), fix.get("line"), why))
    print("TEXTES: %d corrections %s, %d refusées" % (done, "possibles" if dry else "reportées", len(refused)))
    if refused:
        sys.exit(1)


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in ("extract", "apply"):
        sys.exit(__doc__)
    (cmd_extract if sys.argv[1] == "extract" else cmd_apply)(sys.argv[2:])
