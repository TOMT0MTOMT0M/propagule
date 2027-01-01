"""Cherche les calculs sans type connu dans le GDScript qui tourne sur un fil (docs/technique/gdscript-et-fils.md).
Se lance par scripts/verif-fils.sh, qui prend la place légère et prête Godot. Bibliothèque standard seule.

1. scripts/fils.txt dit quelles fonctions partent sur un fil. On suit leurs appels : même script, scripts préchargés,
   classes nommées, méthodes d'un objet dont Godot connaît le type.
2. Aucun type n'est deviné ici. Pour chaque terme E d'un opérateur, une copie du script (sous out/) reçoit, juste avant
   l'instruction, `var _p = (E as PCKPacker)`. L'avertissement UNSAFE_CAST, réglé en erreur, y sort si E est sans type ;
   sinon l'erreur de conversion donne le type. Le calcul d'origine n'est pas touché : toutes les sondes d'un script
   tiennent dans une seule copie, qui n'est jamais exécutée.
3. Est en défaut ce que le moteur compile en OPCODE_OPERATOR : un terme sans type, ou un objet (même typé : `noeud == null`).
   `and` et `or` sont des sauts, jamais des opérateurs. `match` sur une valeur sans type compare comme `==`."""
import argparse, json, os, re, shutil, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gdscript_lu import Node, ReadError, Reader

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\", "/")
ASIDE = re.compile(r"(^|/)(tools|tests|addons)/|_bench|_proof|_preview")
BUILTIN = set("""bool int float String Vector2 Vector2i Rect2 Rect2i Vector3 Vector3i Transform2D Vector4 Vector4i Plane
Quaternion AABB Basis Transform3D Projection Color StringName NodePath RID Callable Signal Dictionary Array
PackedByteArray PackedInt32Array PackedInt64Array PackedFloat32Array PackedFloat64Array PackedStringArray
PackedVector2Array PackedVector3Array PackedColorArray PackedVector4Array null Nil""".split())
WHOLE = {"int", "Vector2i", "Vector3i", "Vector4i"}
SURE = {"const", "num", "str", "array", "dict", "lambda", "path"}
LATER = {"call_deferred", "set_deferred", "call_deferred_thread_group"}


class Game:
    """Les scripts du jeu, lus à la demande, et ce que leurs noms désignent."""

    def __init__(self, swap):
        self.texts, self.read, self.swap = {}, {}, swap
        for base, dirs, files in os.walk(ROOT + "/godot"):
            dirs[:] = [d for d in dirs if not d.startswith(".")]
            for f in files:
                if f.endswith(".gd"):
                    path = os.path.join(base, f).replace("\\", "/")
                    self.texts[path[len(ROOT) + 1:]] = path
        self.texts.update(swap)
        for name, path in self.texts.items():
            with open(path, encoding="utf-8-sig", newline="") as f:
                self.texts[name] = f.read().replace("\r\n", "\n")
        self.globals, self.func_names = {}, {}
        for name, text in self.texts.items():
            m = re.search(r"^(?:@\w+\s+)*class_name\s+(\w+)", text, re.M)
            if m:
                self.globals[m.group(1)] = name
            for m in re.finditer(r"^[ \t]*(?:static )?func\s+(\w+)", text, re.M):
                self.func_names.setdefault(m.group(1), set()).add(name)
        self.children = {}

    def script(self, name):
        if name not in self.read:
            self.read[name] = Reader(name, self.texts[name]) if name in self.texts else None
            if self.read[name]:
                for cls in classes(self.read[name].root):
                    base = self.base(cls)
                    if base:
                        self.children.setdefault(id(base), []).append(cls)
        return self.read[name]

    def root(self, name):
        found = self.script(name)
        return found.root if found else None

    def file(self, cls, literal):
        path = re.sub(r"^[&^r](?=[\"'])", "", literal).strip("\"'")
        if not path.endswith(".gd"):
            return None
        if path.startswith("res://"):
            return "godot/" + path[6:]
        return os.path.normpath(os.path.join(os.path.dirname(cls.script), path)).replace("\\", "/")

    def base(self, cls):
        if cls.extends is None:
            return None
        if cls.extends.kind == "str":
            return self.root(self.file(cls, cls.extends.name) or "")
        return self.entity(cls.extends, cls)

    def chain(self, cls):
        seen = 0
        while cls and seen < 12:
            yield cls
            cls, seen = self.base(cls), seen + 1

    def outers(self, cls):
        found, out = self.root(cls.script) if cls.path else None, []
        for step in cls.path[:-1]:
            out.append(found)
            found = found.inner[step]
        if cls.path:
            out.append(found)
        return out[::-1]

    def member(self, cls, name):
        for c in self.chain(cls):
            if name in c.inner:
                return c.inner[name]
            if name in c.consts:
                return self.entity(c.consts[name], c)
        return None

    def entity(self, node, cls):
        """La classe que désigne une expression (`Shapes`, `Shapes.Builder`, `preload("…")`), sinon rien."""
        if node.kind == "group":
            return self.entity(node.kids[0], cls)
        if node.kind == "id":
            for c in [cls] + self.outers(cls):
                # `extends Inner` se cherche dehors : pas de tour dans sa propre lignée.
                found = c.inner.get(node.name) or (self.entity(c.consts[node.name], c) if node.name in c.consts else None)
                found = found or (self.member(c, node.name) if node is not c.extends else None)
                if found:
                    return found
            return self.root(self.globals[node.name]) if node.name in self.globals else None
        if node.kind == "attr":
            found = self.entity(node.kids[0], cls)
            return self.member(found, node.name) if found else None
        if node.kind == "call" and node.kids[0].kind == "id" and node.kids[0].name in ("preload", "load"):
            path = node.kids[1] if len(node.kids) > 1 else None
            if path and path.kind == "id":
                path = next((c.consts[path.name] for c in self.chain(cls) if path.name in c.consts), path)
            if path and path.kind == "str":
                path = self.file(cls, path.name)
                return self.root(path) if path else None
        return None

    def made(self, node, unit, depth=0):
        """Les classes dont une expression rend un objet neuf (`Shapes.Builder.new()`, `new()`), par les variables locales."""
        if depth > 6:
            return []
        if node.kind in ("group", "cast"):
            return self.made(node.kids[0], unit, depth + 1)
        if node.kind == "ternary":
            return self.made(node.kids[0], unit, depth + 1) + self.made(node.kids[2], unit, depth + 1)
        if node.kind == "id":
            held = scope(unit, node.name)
            return [c for n in (held[1] or [] if held else []) for c in self.made(n, held[0], depth + 1)]
        if node.kind == "call" and node.kids[0].name == "new":
            head = node.kids[0]
            found = unit.cls if head.kind == "id" else self.entity(head.kids[0], unit.cls) if head.kind == "attr" else None
            return [found] if found else []
        return []

    def method(self, cls, name, wide=True):
        """La fonction `name` d'une classe ou de ses parents, et celles qui la remplacent dans ses héritières."""
        out = []
        if name.endswith("*"):
            return [u for c in self.chain(cls) for n, u in c.funcs.items() if n.startswith(name[:-1])]
        for c in self.chain(cls):
            if name in c.funcs:
                out = [c.funcs[name]]
                break
        if out and wide and name != "_init":
            todo = list(self.children.get(id(cls), []))
            while todo:
                c = todo.pop()
                todo += self.children.get(id(c), [])
                if name in c.funcs:
                    out.append(c.funcs[name])
        return out

    def access(self, cls, name):
        for c in self.chain(cls):
            if name in c.accessors:
                return [c.funcs[a] if isinstance(a, str) else a for a in c.accessors[name] if not isinstance(a, str) or a in c.funcs]
        return []

    def birth(self, cls):
        out = []
        for c in self.chain(cls):
            out.append(c.init)
            if "_init" in c.funcs:
                out.append(c.funcs["_init"])
        return out


def classes(cls):
    yield cls
    for inner in cls.inner.values():
        yield from classes(inner)


def units(reader):
    return reader.units + [c.init for c in classes(reader.root)]


def walk(node):
    yield node
    for kid in node.kids:
        yield from walk(kid)


def scope(unit, name):
    """Le nom est-il à la fonction ? Rend (fonction, valeurs données) ou None."""
    while unit:
        if name in unit.locals:
            return unit, unit.locals[name] + unit.locals.get("=" + name, [])
        if name in unit.params:
            return unit, None
        unit = unit.parent
    return None


class Follow:
    """Les appels d'une fonction. Trois sortes : une fonction sûre, une méthode dont il faut le type, une note."""

    def __init__(self, game):
        self.game, self.known, self.accessor_names = game, {}, set()

    def callables(self, node, unit, depth=0):
        """Les fonctions que vaut une expression `Callable` ; None si l'on ne sait pas toutes les dire."""
        game, cls = self.game, unit.cls
        if depth > 6:
            return None
        if node.kind in ("group", "cast"):
            return self.callables(node.kids[0], unit, depth + 1)
        if node.kind == "lambda":
            return [node.unit]
        if node.kind == "ternary":
            one, two = self.callables(node.kids[0], unit, depth + 1), self.callables(node.kids[2], unit, depth + 1)
            return one + two if one is not None and two is not None else None
        if node.kind == "id":
            held = scope(unit, node.name)
            if held and held[1] is not None:
                return self._all([(n, held[0]) for n in held[1]], depth)
            if held:
                return self._all(self._given(held[0], node.name), depth)
            for c in [cls] + game.outers(cls):
                found = game.method(c, node.name)
                if found:
                    return found
            return None
        if node.kind == "call":
            head = node.kids[0]
            if head.kind == "attr" and head.name in ("bind", "bindv", "unbind"):
                return self.callables(head.kids[0], unit, depth + 1)
            if head.kind == "id" and head.name == "Callable" and len(node.kids) == 3 and node.kids[2].kind == "str":
                return self.callables(Node("attr", 0, 0, [node.kids[1]], node.kids[2].name.strip("&\"'")), unit, depth + 1)
            return None
        if node.kind == "attr":
            base = node.kids[0]
            owner = cls if base.kind == "id" and base.name == "self" else game.entity(base, cls)
            if owner:
                return game.method(owner, node.name) or None
            root = game.root(cls.script)
            near = [u for u in units(game.script(cls.script)) if u.name == node.name]
            for const in root.consts.values() if not near else []:
                other = game.entity(const, root)
                near += game.method(other, node.name, False) if other else []
            return near if len(near) == 1 else None
        return None

    def _all(self, pairs, depth):
        out = []
        for node, unit in pairs:
            found = self.callables(node, unit, depth + 1)
            if found is None:
                return None
            out += found
        return out or None

    def _given(self, unit, name):
        """Ce que les appels du même script donnent au paramètre `name`."""
        if unit.parent:
            return []
        rank, out = unit.params.index(name), []
        for other in units(self.game.script(unit.cls.script)):
            for root in other.exprs:
                for n in walk(root):
                    if n.kind == "call" and n.kids[0].kind in ("id", "attr") and n.kids[0].name == unit.name and len(n.kids) > rank + 1:
                        out.append((n.kids[rank + 1], other))
        return out

    def edges(self, unit):
        if id(unit) not in self.known:
            self.known[id(unit)] = out = []
            for root in unit.exprs:
                self._visit(root, unit, out)
        return self.known[id(unit)]

    def _visit(self, node, unit, out):
        game, cls, kids = self.game, unit.cls, node.kids
        if node.kind == "lambda":
            out.append(("unit", node.unit))
            return
        if node.kind == "id":
            held = scope(unit, node.name)
            if held:
                for value in held[1] or []:
                    if value.kind == "lambda":
                        out.append(("unit", value.unit))
                return
            for c in [cls] + game.outers(cls):
                found = game.method(c, node.name) or ([] if unit.name.startswith(node.name + ".") else game.access(c, node.name))
                if found:
                    out += [("unit", u) for u in found]
                    return
            return
        if node.kind == "attr":
            self._reach(kids[0], node.name, node, unit, out)
            self._visit(kids[0], unit, out)
            return
        if node.kind == "call":
            head, rest = kids[0], kids[1:]
            named = rest[0].name.strip("&\"'") if rest and rest[0].kind == "str" else None
            if rest and rest[0].kind == "binary" and rest[0].name == "+" and rest[0].kids[0].kind == "str":
                named = rest[0].kids[0].name.strip("&\"'") + "*"  # call("_" + nom) : toutes celles qui commencent ainsi
            if head.kind == "id" and head.name == "super":
                top = unit
                while top.parent:
                    top = top.parent
                base = game.base(cls)
                out += [("unit", u) for u in (game.method(base, top.name, False) if base else [])]
            elif head.kind == "id" and head.name in ("call", "callv") and named:
                out += [("unit", u) for u in game.method(cls, named)]
            elif head.kind in ("id", "attr") and head.name in LATER:
                # Remis au fil principal : ce n'est plus notre affaire. Les arguments, si.
                if head.kind == "attr" and head.kids[0].kind == "attr":
                    self._visit(head.kids[0].kids[0], unit, out)
            elif head.kind == "attr" and head.name in ("call", "callv") and named:
                self._reach(head.kids[0], named, node, unit, out)
                self._visit(head.kids[0], unit, out)
            elif head.kind == "attr" and head.name in ("call", "callv"):
                found = self.callables(head.kids[0], unit)
                if found:
                    out += [("unit", u) for u in found]
                else:
                    out.append(("note", node, "Callable non suivi"))
                self._visit(head.kids[0], unit, out)
            else:
                self._visit(head, unit, out)
            for kid in rest:
                self._visit(kid, unit, out)
            return
        for kid in kids:
            self._visit(kid, unit, out)

    def _reach(self, base, name, node, unit, out):
        game, cls = self.game, unit.cls
        if base.kind == "id" and base.name in ("self", "super"):
            owner = cls if base.name == "self" else game.base(cls)
        else:
            owner = None if base.kind == "id" and scope(unit, base.name) else game.entity(base, cls)
        if owner and name == "new":
            out += [("unit", u) for u in game.birth(owner)]
        elif owner or game.made(base, unit):
            for one in [owner] if owner else game.made(base, unit):
                out += [("unit", u) for u in game.method(one, name) or game.access(one, name)]
        elif name.endswith("*"):
            out.append(("note", node, "nom de fonction calculé, non suivi"))
        elif name in game.func_names or name in self.accessor_names:
            out.append(("method", base, name, node))


def close_over(game, names):
    """Lit les scripts donnés et tous ceux qu'ils nomment."""
    todo, seen = list(names), set()
    while todo:
        name = todo.pop()
        if name in seen or not game.script(name):
            continue
        seen.add(name)
        text = game.texts[name]
        for m in re.finditer(r"""["']([^"'\n]+\.gd)["']""", text):
            todo.append(game.file(game.root(name), m.group(1)))
        todo += [game.globals[w] for w in set(re.findall(r"\b[A-Z]\w+", text)) if w in game.globals]
    return seen


def read_list(path):
    out = []
    with open(path, encoding="utf-8") as f:
        for number, raw in enumerate(f, 1):
            line = raw.split("#")[0].strip()
            if not line:
                continue
            left, _, why = line.partition("|")
            script, *funcs = left.split()
            out.append((number, script, funcs, why.strip()))
    return out


def launches(game, follow):
    """Chaque lancement de fil du jeu : (script, ligne, fonction qui lance, fonctions lancées ou None)."""
    out = []
    for name in sorted(game.texts):
        text = game.texts[name]
        if ASIDE.search(name) or not re.search(r"WorkerThreadPool\s*\.\s*add_|\bThread\s*\.\s*new\b", text):
            continue
        reader = game.script(name)
        threads, starts = [], []
        for unit in units(reader):
            for root in unit.exprs:
                for n in walk(root):
                    if n.kind != "call" or n.kids[0].kind != "attr":
                        continue
                    head = n.kids[0]
                    base = head.kids[0]
                    if head.name in ("add_task", "add_group_task") and base.kind == "id" and base.name == "WorkerThreadPool":
                        out.append((name, reader.line(n.s), unit, follow.callables(n.kids[1], unit)))
                    elif head.name == "new" and base.kind == "id" and base.name == "Thread":
                        threads.append((reader.line(n.s), unit))
                    elif head.name == "start" and len(n.kids) > 1:
                        found = follow.callables(n.kids[1], unit)
                        if found:
                            starts.append((name, reader.line(n.s), unit, found))
        out += starts if starts else [(name, line, unit, None) for line, unit in threads]
    return out


class Probe:
    """Les copies à sondes d'un passage, et ce que Godot en dit."""

    def __init__(self, game, room):
        self.game, self.room, self.nodes, self.types = game, room, {}, {}

    def want(self, unit, node):
        if node.kind in SURE or node.anchor is None or node.anchor.at is None:
            return
        self.nodes.setdefault(unit.cls.script, {})[id(node)] = node

    def write(self):
        os.makedirs(self.room, exist_ok=True)
        jobs, self.lines = [], {}
        for number, (name, nodes) in enumerate(sorted(self.nodes.items())):
            text, out, at, line, seen = self.game.texts[name], [], 0, 1, {}
            for node in sorted(nodes.values(), key=lambda n: n.anchor.at):
                a = node.anchor
                part = text[at:a.at]
                out.append(part)
                line += part.count("\n")
                at = a.at
                lead = text[text.rfind("\n", 0, a.at) + 1:a.at]
                gap = "\n" + lead if not lead.strip() else "; "
                word = "static var" if a.static else "var"
                spread = text.count("\n", node.s, node.e) + 1  # le moteur ne place pas toujours la faute à la première ligne
                for kind in ("PCKPacker", "int"):
                    body = f"{word} _vf{len(seen)}{kind[0]} = (\n(" + text[node.s:node.e] + f") as {kind}){gap}"
                    for row in range(line + 1, line + 1 + spread):
                        seen[row] = ((id(node), kind),)
                    out.append(body)
                    line += body.count("\n")
            out.append(text[at:].rstrip() + "\n\n\nstatic func _vf_sentinel(v) -> void:\n\tvar _vf = (\n")
            line += out[-1].count("\n")
            out.append("(v) as int)\n")
            seen[line] = (("sentinel", "int"),)
            self.lines[name] = seen
            copy = f"{self.room}/{number:03d}-{os.path.basename(name)}.txt"
            with open(copy, "w", encoding="utf-8", newline="\n") as f:
                f.write("".join(out))
            jobs.append({"path": "res://" + name[6:] if name.startswith("godot/") else name, "copy": copy})
        self.jobs = jobs
        with open(self.room + "/jobs.json", "w", encoding="utf-8") as f:
            json.dump(jobs, f)

    def run(self, bash, godot, log):
        """Prend une place légère le temps de Godot seulement, et la rend."""
        script = (f'. "{ROOT}/scripts/leger-token.sh"; leger_token_take "dir-technique verif-fils"; '
                  f'"{sys.executable}" "{ROOT}/scripts/leger-lance.py" 240 "$@"'.replace("\\", "/"))
        args = [log, godot, "--headless", "--path", ROOT + "/godot", "--script", ROOT + "/scripts/sonde/verif-fils.gd",
                "--", self.room + "/jobs.json", self.room + "/said.json"]
        home = self.room + "/appdata"
        os.makedirs(home, exist_ok=True)
        began = time.time()
        code = subprocess.run([bash, "-c", script, "verif-fils"] + args, cwd=ROOT, env={**os.environ, "APPDATA": home}).returncode
        self.spent = time.time() - began
        return code

    def read(self):
        """Range le type de chaque terme : nom du type, « ? » s'il n'en a pas, « objet … » pour un objet."""
        with open(self.room + "/said.json", encoding="utf-8") as f:
            said = json.load(f)
        odd, raw = [], {}
        for name, seen in self.lines.items():
            path = "res://" + name[6:] if name.startswith("godot/") else name
            heard, extra = {}, []
            for line, text in said.get(path, []):
                keys = seen.get(line)
                cast = re.search(r'Cannot convert from "(.*)" to "(.*)"', text)
                loose = re.search(r'Casting "Variant" to "(.*)" is unsafe', text)
                if keys and (loose or cast):
                    # Le terme peut porter sa propre conversion, sur la même ligne : seule compte celle de la sonde.
                    for key, kind in keys:
                        if kind == (loose.group(1) if loose else cast.group(2)):
                            heard[(key, kind)] = "?" if loose else cast.group(1)
                elif keys and "Cannot cast a value of type" in text:
                    continue  # la même faute, dite deux fois
                else:
                    extra.append(f"{name}: copie ligne {line} : {text}")
            if ("sentinel", "int") not in heard:
                odd += extra[:3] or [f"{name}: Godot n'a rien dit de la copie"]
                continue
            self.extra = getattr(self, "extra", []) + extra
            for keys in seen.values():
                for key, kind in keys:
                    if key == "sentinel" or kind != "PCKPacker":
                        continue
                    said_a, said_b = heard.get((key, "PCKPacker")), heard.get((key, "int"))
                    if said_a is None and said_b is None:
                        self.types[key] = "?"
                        odd.append(f"{name}: type non dit par Godot, copie dans {self.room}")
                    elif said_a is None:
                        self.types[key] = "objet " + ("Object" if said_b == "?" else said_b)
                    elif said_a == "?":
                        self.types[key] = "?"
                    elif re.sub(r"\[.*", "", said_a) in BUILTIN:
                        self.types[key] = said_a
                    elif said_b is None:
                        self.types[key] = "int"  # une énumération
                    else:
                        self.types[key] = "objet " + said_a
        return odd


def of_type(game, scripts, home, name):
    """Les classes du jeu que le moteur appelle `name`."""
    name = name.removeprefix("objet ")
    path, _, inner = name.partition("::")
    out = []
    for script in scripts:
        for cls in classes(game.root(script)):
            tail = cls.path[-1] if cls.path else (cls.global_name or "")
            whole = "res://" + script[6:]
            if name == tail or (path == whole and inner.replace("::", ".") == ".".join(cls.path)) or \
                    (not cls.path and name in (whole, os.path.basename(script))):
                out.append(cls)
    near = [c for c in out if c.script == home]
    return near or out


def short(text, most=90):
    text = re.sub(r"\s+", " ", re.sub(r"#[^\n]*", "", text)).strip()
    return text if len(text) <= most else text[:most - 1] + "…"


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description="Calculs sans type connu dans le GDScript des fils.")
    p.add_argument("script", nargs="?", help="ne rendre que les défauts de ce script (godot/…)")
    p.add_argument("--source", help="lire le script dans ce fichier plutôt qu'à sa place (une vieille version)")
    p.add_argument("--fonctions", help="partir de ces fonctions du script (a,b ou *) et non de la liste")
    p.add_argument("--liste", default=ROOT + "/scripts/fils.txt")
    p.add_argument("--sortie", help="garder dans ce dossier les copies et le journal de Godot")
    p.add_argument("--essai", action="store_true", help="contrôler l'outil sur scripts/sonde/fils-cas.gd")
    p.add_argument("--relire", action="store_true", help="reprendre ce que Godot a déjà dit dans --sortie, sans le relancer")
    p.add_argument("--bash", default="bash")
    p.add_argument("--godot", default=os.environ.get("PROPAGULE_GODOT", "T:/tools/godot/4.8/Godot_v4.8-stable_win64.exe"))
    p.add_argument("--notes", action="store_true", help="écrire aussi les notes en entier")
    p.add_argument("--json", help="ranger les défauts dans ce fichier")
    p.add_argument("--releve", action="store_true", help="n'échouer que si un script dépasse scripts/fils-releve.txt")
    p.add_argument("--baisser", action="store_true", help="abaisser scripts/fils-releve.txt à ce qui reste")
    a = p.parse_args()
    keep = a.sortie
    a.sortie = a.sortie or f"{ROOT}/out/verif-fils/{os.getpid()}"
    began = time.time()
    only = a.script.replace("\\", "/") if a.script else None
    if only and only.startswith(ROOT):
        only = only[len(ROOT) + 1:]
    if a.essai:
        only, a.source, a.fonctions = "godot/fils_cas.gd", ROOT + "/scripts/sonde/fils-cas.gd", "*"
    game = Game({only: a.source} if a.source else {})
    if only and only not in game.texts:
        sys.exit(f"FILS: FAIL (script absent : {only})")
    follow, wrong, entries = Follow(game), [], []
    try:
        if a.fonctions:
            found = units(game.script(only))
            wanted = a.fonctions.split(",")
            entries = [(u, "") for u in found if a.fonctions == "*" or u.full in wanted]
        else:
            entries, wrong = listed(game, follow, read_list(a.liste))
        scripts = close_over(game, {u.cls.script for u, _ in entries})
        rows, notes, whole, counted, odd = check(game, follow, scripts, entries, a)
    except ReadError as e:
        print(f"FILS: FAIL (script illisible : {e})")
        return 1
    if only:
        rows, notes = [r for r in rows if r["script"] == only], [n for n in notes if n.startswith(only + ":")]
        whole = [w for w in whole if w.startswith(only + ":")]
        counted = {k: v for k, v in counted.items() if k == only}
        wrong = [w for w in wrong if only in w]
    bad, held = [r for r in rows if not r["alone"]], [r for r in rows if r["alone"]]
    if a.essai:
        return trial(game.texts[only], rows)
    if a.json:
        with open(a.json, "w", encoding="utf-8") as f:
            json.dump({"rows": rows, "notes": notes, "whole": whole}, f, ensure_ascii=False, indent=1)
    if not odd and not keep:
        shutil.rmtree(a.sortie, ignore_errors=True)
    count = f"{len(counted)} scripts, {sum(counted.values())} calculs"
    if (a.releve or a.baisser) and not only:
        return ratchet(bad, wrong + odd, a.baisser)
    if bad or wrong or odd:
        more = f", {len(wrong)} erreurs de liste" if wrong else ""
        more += f", {len(odd)} copies non lues par Godot" if odd else ""
        print(f"FILS: FAIL ({len(bad)} calculs sans type{more})")
    else:
        print(f"FILS: PASS ({count})")
    for line in wrong + odd:
        print(line)
    for r in bad:
        print(f"{r['script']}:{r['line']}  {r['terms']}  dans {r['text']}")
    for r in held:
        print(f"note: {r['script']}:{r['line']}  {r['terms']}  dans {r['text']}  (un seul fil : {r['alone']})")
    if a.notes:
        for n in sorted(set(notes)) + sorted(set(whole)):
            print("note: " + n)
    print(f"notes: {len(set(notes))} appels non suivis, {len(set(whole))} divisions entières (typées ; seul le jeu exporté est concerné)"
          + ("" if a.notes else ", détail avec --notes") + f" ; {count}, {time.time() - began:.0f} s"
          + f" dont {getattr(a, 'spent', 0):.0f} pour Godot et sa place", file=sys.stderr)
    return 1 if bad or wrong or odd else 0


RECORD = "scripts/fils-releve.txt"


def recorded(text):
    return {path: int(n) for n, path in (line.split() for line in text.splitlines() if line.strip() and line[0] != "#")}


def allowed():
    """Par script, le plus bas de toutes les versions du relevé : le remonter à la main ne sert donc à rien."""
    def git(*args):
        return subprocess.run(["git", "-C", ROOT, *args], capture_output=True, encoding="utf-8", check=True).stdout
    versions = [git("show", f"{h}:{RECORD}") for h in git("log", "--format=%H", "--", RECORD).split()]
    if os.path.exists(f"{ROOT}/{RECORD}"):
        with open(f"{ROOT}/{RECORD}", encoding="utf-8") as f:
            versions.append(f.read())
    versions = [recorded(v) for v in versions]
    return {s: min(v.get(s, 0) for v in versions) for s in versions[0]} if versions else None


def ratchet(bad, broken, lower):
    """Ne pas empirer : échoue si un script a plus de calculs sans type que le relevé, qui ne fait que descendre."""
    now = {}
    for r in bad:
        now[r["script"]] = now.get(r["script"], 0) + 1
    top = allowed()
    if top is None and not lower:
        broken = broken + [f"{RECORD} absent : bash scripts/verif-fils.sh --baisser"]
    top = dict(now) if top is None else top
    worse = {s: n for s, n in now.items() if n > top.get(s, 0)}
    total, most = sum(now.values()), sum(top.values())
    if lower and not broken:
        rows = sorted((min(n, top.get(s, 0)), s) for s, n in now.items() if top.get(s, 0))
        with open(f"{ROOT}/{RECORD}", "w", encoding="utf-8", newline="\n") as f:
            f.write("# Calculs sans type encore admis dans chaque script à fils (docs/technique/gdscript-et-fils.md). Ne fait que descendre :\n"
                    "# bash scripts/verif-fils.sh --baisser, jamais à la main. Un script absent d'ici n'a droit à aucun.\n")
            f.writelines(f"{n} {s}\n" for n, s in reversed(rows))
    print(f"FILS-CHECK: {'FAIL' if worse or broken else 'PASS'} ({total} calculs sans type, {most} admis"
          + (f", {len(worse)} scripts au-dessus du relevé" if worse else "") + ")")
    for line in broken:
        print(line)
    for s, n in sorted(worse.items()):
        print(f"{s} : {n} calculs sans type, {top.get(s, 0)} admis")
        for r in bad:
            if r["script"] == s:
                print(f"  {r['script']}:{r['line']}  {r['terms']}  dans {r['text']}")
    if total < most and not lower:
        print("note: le relevé peut descendre : bash scripts/verif-fils.sh --baisser, puis le commiter")
    return 1 if worse or broken else 0


def trial(text, rows):
    """L'essai de l'outil : ce qu'il trouve, contre les marques `# SANS TYPE:` du script de cas."""
    want, have, wrong = {}, {}, []
    for number, line in enumerate(text.split("\n"), 1):
        if "# SANS TYPE: " in line and not line.startswith("#"):
            want[number] = {short(t, 50) if "(objet" not in t else t for t in line.split("# SANS TYPE: ")[1].strip().split(" | ")}
    for r in rows:
        have.setdefault(r["line"], set()).update(r["list"])
    for number in sorted(set(want) | set(have)):
        if want.get(number, set()) != have.get(number, set()):
            wrong.append(f"ligne {number}  attendu {sorted(want.get(number, []))}, trouvé {sorted(have.get(number, []))}")
    print(f"FILS-ESSAI: {'FAIL' if wrong else 'PASS'} ({len(want)} lignes sans type, {len(text.splitlines())} lignes lues)")
    print("\n".join(wrong), end="\n" if wrong else "")
    return 1 if wrong else 0


def listed(game, follow, rows):
    """Les fonctions de la liste, et ses erreurs : une ligne périmée, un lancement qu'elle ne dit pas."""
    entries, wrong, said, relays = [], [], set(), set()
    for number, script, funcs, why in rows:
        reader = game.script(script)
        if not reader:
            wrong.append(f"scripts/fils.txt:{number}  script absent : {script}")
            continue
        known = {u.full: u for u in units(reader)}
        for f in funcs:
            relay = f.startswith("relais:")
            unit = known.get(f.removeprefix("relais:"))
            if not unit:
                wrong.append(f"scripts/fils.txt:{number}  {script} n'a plus de fonction {f}")
            elif relay:
                relays.add((script, unit.full))
            else:
                said.add((script, unit.full))
                entries.append((unit, why.partition(":")[2].strip() or why))
    for script, line, unit, found in launches(game, follow):
        if found is None and (script, unit.full) not in relays:
            wrong.append(f"{script}:{line}  lancement non suivi : ajouter à scripts/fils.txt ses fonctions et « relais:{unit.full} »")
        for u in found or []:
            if (u.cls.script, u.full) not in said:
                wrong.append(f"{script}:{line}  lancement hors liste : ajouter « {u.cls.script}  {u.full} » à scripts/fils.txt")
    return entries, wrong


def check(game, follow, scripts, entries, a):
    for name in scripts:
        for cls in classes(game.root(name)):
            follow.accessor_names |= set(cls.accessors)
    by_name = {}
    for name in scripts:
        for u in units(game.script(name)):
            by_name.setdefault(u.name.split(".")[0], []).append(u)

    # D'abord large (une méthode d'objet : toutes celles de ce nom), pour ne lancer Godot qu'une fois.
    probe, wide, todo = Probe(game, a.sortie), set(), [u for u, _ in entries]
    while todo:
        unit = todo.pop()
        if id(unit) in wide:
            continue
        wide.add(id(unit))
        for op in unit.ops:
            for term in op.terms:
                probe.want(unit, term)
        for edge in follow.edges(unit):
            if edge[0] == "unit":
                todo.append(edge[1])
            elif edge[0] == "method":
                probe.want(unit, edge[1])
                todo += by_name.get(edge[2], [])
    probe.write()
    log = a.sortie + "/godot.log"
    code = 0 if a.relire else probe.run(a.bash, a.godot, log)
    if code == 75:
        print("FILS: REFUSED (Tom joue, rien lancé)")
        sys.exit(75)
    if not os.path.exists(probe.room + "/said.json"):
        return [], [], [], {}, [f"Godot n'a pas fini (code {code}), journal : {log}"]
    odd = probe.read()
    a.spent = getattr(probe, "spent", 0)
    with open(a.sortie + "/imprevu.txt", "w", encoding="utf-8") as f:
        f.write("\n".join(getattr(probe, "extra", [])))

    # Puis juste : les types disent quelle méthode est appelée. Les fonctions à plusieurs fils passent d'abord.
    reached, notes, single = {}, [], {id(u) for u, why in entries if why}
    for unit, alone in sorted(entries, key=lambda e: bool(e[1])):
        todo = [unit]
        while todo:
            u = todo.pop()
            if id(u) in reached or (not alone and id(u) in single):
                continue
            reached[id(u)] = (u, alone)
            reader = game.script(u.cls.script)
            for edge in follow.edges(u):
                if edge[0] == "unit":
                    todo.append(edge[1])
                    continue
                node = edge[1] if edge[0] == "note" else edge[3]
                where = f"{u.cls.script}:{reader.line(node.s)}  {short(reader.text[node.s:node.e], 60)}"
                if edge[0] == "note":
                    notes.append(f"{where}  {edge[2]}")
                    continue
                kind = probe.types.get(id(edge[1]), "?" if edge[1].kind not in SURE else "sûr")
                if kind.startswith("objet "):
                    found = []
                    for cls in of_type(game, scripts, u.cls.script, kind):
                        found += game.birth(cls) if edge[2] == "new" else game.method(cls, edge[2]) or game.access(cls, edge[2])
                    todo += found
                    if not found and edge[2] in game.func_names and kind in ("objet Object", "objet RefCounted", "objet Resource", "objet Node", "objet GDScript"):
                        notes.append(f"{where}  appel sur un {kind[6:]}, non suivi")
                elif kind == "?" and edge[2] in game.func_names:
                    notes.append(f"{where}  appel dynamique non suivi ({len(game.func_names[edge[2]])} scripts ont {edge[2]})")

    rows, whole, counted = [], [], {}
    for u, alone in reached.values():
        reader = game.script(u.cls.script)
        for op in u.ops:
            if all(t.kind in SURE for t in op.terms) and not op.nested:
                continue
            if any(t.anchor and t.anchor.at is None for t in op.terms):
                continue
            counted[u.cls.script] = counted.get(u.cls.script, 0) + 1
            kinds = [probe.types.get(id(t), "int" if t.kind == "num" and t.name.isdigit() else "sûr") for t in op.terms]
            faulty = [(t, k) for t, k in zip(op.terms, kinds) if k == "?" or k.startswith("objet")]
            terms = [short(reader.text[t.s:t.e], 50) + ("" if k == "?" else f" ({k})") for t, k in faulty]
            where, text = reader.line(faulty[0][0].s if faulty else op.s), short(reader.text[op.s:op.e])
            if op.nested:
                terms = ["élément du motif"]
            if terms:
                rows.append({"script": u.cls.script, "line": where, "terms": ", ".join(terms), "list": terms, "text": text, "in": u.full, "alone": alone})
            elif op.op in ("/", "%", "/=", "%=") and kinds[0] in WHOLE and kinds[1] in WHOLE:
                whole.append(f"{u.cls.script}:{where}  division entière  {text}")
    rows.sort(key=lambda r: (r["script"], r["line"], r["text"]))
    return rows, notes, whole, counted, odd


if __name__ == "__main__":
    sys.exit(main())
