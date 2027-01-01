"""Lecteur de GDScript 4.8 : découpe un script en classes, fonctions, instructions et expressions, avec la place exacte de
chaque terme dans le texte. Bibliothèque standard seule. Il ne devine aucun type : scripts/verif-fils.py les demande à Godot.
Les priorités des opérateurs sont celles de l'analyseur du moteur (modules/gdscript/gdscript_parser.h)."""
import re

TOKEN = re.compile(r'''
  (?P<space>[ \t\r]+|\\\r?\n|\#[^\n]*)
 |(?P<nl>\n)
 |(?P<str>(?:r|&|\^)?(?:"""(?:\\.|[^\\])*?"""|\'\'\'(?:\\.|[^\\])*?\'\'\'|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'))
 |(?P<num>0[xX][\da-fA-F_]+|0[bB][01_]+|(?:\d[\d_]*(?:\.(?!\.)[\d_]*)?|\.\d[\d_]*)(?:[eE][+-]?\d+)?)
 |(?P<id>[^\W\d]\w*)
 |(?P<op>\*\*=|<<=|>>=|\.\.\.|->|\*\*|==|!=|<=|>=|&&|\|\||<<|>>|\+=|-=|\*=|/=|%=|&=|\|=|\^=|\.\.|[-+*/%=<>!&|^~()\[\]{},:;.$@?])
''', re.X | re.S)

ASSIGN = {"=", "+=", "-=", "*=", "/=", "%=", "**=", "&=", "|=", "^=", "<<=", ">>="}
BINARY = {"or": 4, "||": 4, "and": 5, "&&": 5, "in": 7, "==": 8, "!=": 8, "<": 8, ">": 8, "<=": 8, ">=": 8,
          "|": 9, "^": 10, "&": 11, "<<": 12, ">>": 12, "+": 13, "-": 13, "*": 14, "/": 14, "%": 14, "**": 17}
AS, TERNARY, NOT, IN, SIGN, BITNOT, IS, AWAIT, POST = 2, 3, 6, 7, 15, 16, 18, 19, 20
LOGIC = {"or", "||", "and", "&&"}  # des sauts pour le moteur, jamais un opérateur
CONSTANTS = {"PI", "TAU", "INF", "NAN", "true", "false", "null"}


class ReadError(Exception):
    pass


class Token:
    __slots__ = ("kind", "text", "s", "e", "indent")

    def __init__(self, kind, text, s, e):
        self.kind, self.text, self.s, self.e, self.indent = kind, text, s, e, 0


class Node:
    """Une expression : `kind`, sa place [s, e[ dans le texte, ses morceaux."""
    __slots__ = ("kind", "s", "e", "kids", "name", "unit", "anchor")

    def __init__(self, kind, s, e, kids=(), name="", unit=None):
        self.kind, self.s, self.e, self.kids, self.name, self.unit, self.anchor = kind, s, e, list(kids), name, unit, None


class Anchor:
    """Là où l'on peut glisser une instruction qui voit les mêmes variables que l'expression."""
    __slots__ = ("at", "member", "static")

    def __init__(self, at=None, member=False, static=False):
        self.at, self.member, self.static = at, member, static


class Op:
    __slots__ = ("op", "terms", "s", "e", "nested")

    def __init__(self, op, terms, s, e, nested=False):
        self.op, self.terms, self.s, self.e, self.nested = op, terms, s, e, nested


class Unit:
    """Une fonction, une fonction anonyme, un accès de propriété, ou les valeurs de départ d'une classe (`<init>`)."""

    def __init__(self, name, cls, parent=None, line=0):
        self.name, self.cls, self.parent, self.line = name, cls, parent, line
        self.params, self.locals, self.ops, self.exprs, self.lambdas = [], {}, [], [], []

    @property
    def full(self):
        head = self.parent.full + "/" if self.parent else (".".join(self.cls.path) + "." if self.cls.path else "")
        return head + self.name


class Cls:
    def __init__(self, script, path):
        self.script, self.path = script, path
        self.extends, self.global_name = None, ""
        self.consts, self.funcs, self.inner, self.accessors, self.members = {}, {}, {}, {}, {}
        self.init = Unit("<init>", self)


class Reader:
    def __init__(self, script, text):
        self.script, self.text = script, text
        self.lines = [0] + [m.end() for m in re.finditer("\n", text)]
        self.tokens = self._cut()
        self.i, self.multi = 0, [False]
        self.unit = self.anchor = self.cls = None
        self.units = []
        self.root = Cls(script, ())
        self._class_body(self.root, -1)
        if self._raw().kind != "end" and self.tokens[self.i + 1:self.i + 2][0].kind != "end":
            self._fail("texte non lu")

    # --- morceaux ---
    def line(self, at):
        lo, hi = 0, len(self.lines)
        while hi - lo > 1:
            mid = (lo + hi) // 2
            lo, hi = (mid, hi) if self.lines[mid] <= at else (lo, mid)
        return lo + 1

    def _cut(self):
        out, at, text = [], 0, self.text
        while at < len(text):
            m = TOKEN.match(text, at)
            if not m:
                raise ReadError(f"{self.script}:{self.line(at)} signe inconnu {text[at]!r}")
            at = m.end()
            if m.lastgroup == "space":
                continue
            if m.lastgroup == "nl":
                if out and out[-1].kind != "nl":
                    out.append(Token("nl", "\n", m.start(), at))
                continue
            if out and out[-1].kind == "nl":
                out[-1].indent = self._indent(m.start())
            elif not out:
                out.append(Token("nl", "\n", 0, 0))
                out[-1].indent = self._indent(m.start())
            out.append(Token(m.lastgroup, m.group(), m.start(), at))
        if out and out[-1].kind != "nl":
            out.append(Token("nl", "\n", at, at))
        if out:
            out[-1].indent = -1
        out.append(Token("end", "", at, at))
        return out

    def _indent(self, at):
        start = self.text.rfind("\n", 0, at) + 1
        lead = re.match(r"[ \t]*", self.text[start:at]).group()
        return sum(4 if c == "\t" else 1 for c in lead)

    def _fail(self, why):
        t = self._raw()
        raise ReadError(f"{self.script}:{self.line(t.s)} {why} (près de {t.text!r})")

    def _raw(self):
        return self.tokens[self.i]

    def _peek(self):
        if self.multi[-1]:
            while self.tokens[self.i].kind == "nl":
                self.i += 1
        return self.tokens[self.i]

    def _next(self):
        t = self._peek()
        self.i += 1
        return t

    def _is(self, *texts):
        t = self._peek()
        return t.text in texts and t.kind in ("id", "op")

    def _take(self, *texts):
        if self._is(*texts):
            return self._next()
        return None

    def _need(self, text):
        t = self._take(text)
        if not t:
            self._fail(f"{text!r} attendu")
        return t

    def _end(self):
        return self.tokens[self.i - 1].e

    # --- classes ---
    def _class_body(self, cls, parent_indent):
        before, self.cls = self.cls, cls
        t = self._raw()
        if t.kind == "nl":
            deep = t.indent
            while deep > parent_indent and self._raw().kind == "nl" and self._raw().indent == deep:
                self.i += 1
                self._member(cls, deep)
                while self._take(";"):
                    if self._raw().kind != "nl":
                        self._member(cls, deep)
        elif t.kind != "end":
            self._member(cls, parent_indent)
        self.cls = before

    def _member(self, cls, deep):
        start = self._raw().s
        static = False
        while self._is("@"):
            self._annotation(Anchor(start, True), cls.init)
            if self._raw().kind == "nl":
                if self._raw().indent != deep:
                    return
                self.i += 1
        if self._take("static"):
            static = True
        t = self._raw()
        if t.kind == "nl" or t.kind == "end":
            return
        if t.kind == "str" or t.text == "pass":
            self.i += 1
        elif t.text == "class_name":
            self.i += 1
            cls.global_name = self._next().text
            if self._take("extends"):
                cls.extends = self._extends()
        elif t.text == "extends":
            self.i += 1
            cls.extends = self._extends()
        elif t.text == "class":
            self.i += 1
            name = self._next().text
            inner = Cls(self.script, cls.path + (name,))
            cls.inner[name] = inner
            if self._take("extends"):
                inner.extends = self._extends()
            self._need(":")
            self._class_body(inner, deep)
        elif t.text == "signal":
            self.i += 1
            self._next()
            if self._is("("):
                self._params(Unit("<signal>", cls))
        elif t.text == "enum":
            self.i += 1
            if not self._is("{"):
                self._next()
            self._open("{")
            while not self._is("}"):
                self._next()
            self._close("}")
        elif t.text == "const":
            self.i += 1
            name = self._next().text
            self._maybe_type()
            self._need("=")
            cls.consts[name] = self._quiet(cls)
        elif t.text == "var":
            self.i += 1
            self._property(cls, start, static, deep)
        elif t.text == "func":
            self._function(cls)
        else:
            self._fail("membre inconnu")

    def _quiet(self, cls):
        """Une constante : le moteur la calcule en lisant, rien n'est exécuté."""
        keep = (self.unit, self.anchor)
        self.unit, self.anchor = Unit("<const>", cls), Anchor(None)
        node = self._expr()
        self.unit, self.anchor = keep
        return node

    def _extends(self):
        t = self._next()
        node = Node("str" if t.kind == "str" else "id", t.s, t.e, name=t.text)
        while self._take("."):
            t = self._next()
            node = Node("attr", node.s, t.e, [node], t.text)
        return node

    def _annotation(self, anchor, unit):
        self._need("@")
        self._next()
        if self._is("("):
            keep = (self.unit, self.anchor)
            self.unit, self.anchor = Unit("<annotation>", unit.cls), anchor
            self._args("(", ")")
            self.unit, self.anchor = keep

    def _property(self, cls, start, static, deep):
        name = self._next().text
        keep = (self.unit, self.anchor)
        self.unit, self.anchor = cls.init, Anchor(start, True, static)
        cls.members[name] = None
        accessors = False
        if self._take(":"):
            if self._raw().kind == "nl" or (self._is("get", "set") and self.tokens[self.i + 1].text in ("=", ":", "(")):
                accessors = True
            elif not self._is("="):
                self._type()
        if not accessors and self._take("="):
            node = self._expr()
            cls.members[name] = node
            cls.init.exprs.append(node)
        if accessors or self._take(":"):
            self._accessors(cls, name, deep)
        self.unit, self.anchor = keep

    def _accessors(self, cls, name, deep):
        cls.accessors.setdefault(name, [])
        block = self._raw().kind == "nl"
        inside = self._raw().indent if block else 0
        while True:
            if block:
                if self._raw().kind != "nl" or self._raw().indent != inside or inside <= deep:
                    return
                self.i += 1
            t = self._next()
            if t.text not in ("get", "set"):
                self._fail("get ou set attendu")
            if self._take("="):
                cls.accessors[name].append(self._next().text)
            else:
                unit = Unit(f"{name}.{t.text}", cls, line=self.line(t.s))
                if self._take("("):
                    if not self._is(")"):
                        unit.params.append(self._next().text)
                    self._need(")")
                self._need(":")
                self._body(unit, Anchor(None), inside if block else deep)
                cls.accessors[name].append(unit)
            self._take(",")
            if not block and not self._is("get", "set"):
                return

    def _function(self, cls):
        t = self._need("func")
        name = self._next().text
        unit = Unit(name, cls, line=self.line(t.s))
        cls.funcs[name] = unit
        self._signature_and_body(unit)

    def _signature_and_body(self, unit):
        first = Anchor(None)
        keep = (self.unit, self.anchor)
        self.unit, self.anchor = unit, first
        self._params(unit)
        if self._take("->"):
            self._type()
        self.unit, self.anchor = keep
        if not self._take(":"):
            return  # fonction abstraite
        self._body(unit, first, -1)

    def _params(self, unit):
        self._open("(")
        while not self._is(")"):
            self._take("...")
            unit.params.append(self._next().text)
            self._maybe_type()
            if self._take("="):
                unit.exprs.append(self._expr())
            if not self._take(","):
                break
        self._close(")")

    def _maybe_type(self):
        if self._take(":") and not self._is("="):
            self._type()

    def _type(self):
        t = self._next()
        if t.kind != "id":
            self.i -= 1
            self._fail("type attendu")
        while self._take("."):
            self._next()
        if self._is("["):
            self._open("[")
            while not self._is("]"):
                self._type()
                self._take(",")
            self._close("]")

    def _open(self, text):
        self._need(text)
        self.multi.append(True)

    def _close(self, text):
        t = self._need(text)
        self.multi.pop()
        return t

    # --- instructions ---
    def _body(self, unit, first, deep):
        self.units.append(unit)
        keep = (self.unit, self.anchor)
        self.unit, self.anchor = unit, first
        self.multi.append(False)
        self._block(deep, first)
        self.multi.pop()
        self.unit, self.anchor = keep

    def _block(self, deep, first=None):
        t = self._raw()
        if t.kind != "nl":
            while True:
                self._statement(deep, first)
                first = None
                if not self._take(";") or self._raw().kind == "nl":
                    return
        inside = t.indent
        while self._raw().kind == "nl" and self._raw().indent == inside and inside > deep:
            self.i += 1
            self._statement(inside, first)
            first = None
            while self._take(";"):
                if self._raw().kind != "nl":
                    self._statement(inside, None)

    def _root(self, node):
        self.unit.exprs.append(node)
        return node

    def _statement(self, deep, first):
        start = self._raw().s
        if first is not None:
            first.at = start
        outer, self.anchor = self.anchor, Anchor(start)
        while self._is("@"):
            self._annotation(self.anchor, self.unit)
            if self._raw().kind == "nl":
                self.i += 1
        t = self._raw()
        word = t.text if t.kind == "id" else ""
        if word in ("pass", "break", "continue", "breakpoint"):
            self.i += 1
        elif word == "return":
            self.i += 1
            n = self._raw()
            if n.kind != "nl" and n.kind != "end" and n.text not in (";", ")", ",", "]", "}"):
                self._root(self._expr())
        elif word == "const":
            self.i += 1
            name = self._next().text
            self._maybe_type()
            self._need("=")
            self.unit.locals.setdefault(name, []).append(self._quiet(self.cls))
        elif word == "var" or (word == "static" and self.tokens[self.i + 1].text == "var"):
            self.i += 1
            name = self._next().text
            self._maybe_type()
            if self._take("="):
                self.unit.locals.setdefault(name, []).append(self._root(self._expr()))
            else:
                self.unit.locals.setdefault(name, [])
        elif word == "if":
            self.i += 1
            anchor = self.anchor
            while True:
                self.anchor = anchor
                self._root(self._expr())
                self._need(":")
                self._block(deep)
                if self._follow("elif", deep):
                    continue
                if self._follow("else", deep):
                    self._need(":")
                    self._block(deep)
                break
        elif word == "while":
            self.i += 1
            self._root(self._expr())
            self._need(":")
            self._block(deep)
        elif word == "for":
            self.i += 1
            self.unit.locals.setdefault(self._next().text, [])
            self._maybe_type()
            self._need("in")
            self._root(self._expr())
            self._need(":")
            self._block(deep)
        elif word == "match":
            self._match(deep)
        else:
            target = self._root(self._expr())
            if self._is(*ASSIGN):
                op = self._next().text
                value = self._root(self._expr())
                if op != "=":
                    self._op(op, [target, value], target.s, value.e)
                elif target.kind == "id":
                    self.unit.locals.setdefault("=" + target.name, []).append(value)
        self.anchor = outer

    def _follow(self, word, deep):
        t, n = self._raw(), self.tokens[min(self.i + 1, len(self.tokens) - 1)]
        if t.kind == "nl" and t.indent == deep and n.kind == "id" and n.text == word:
            self.i += 2
            return True
        return bool(t.kind == "id" and t.text == word and self._take(word))

    def _match(self, deep):
        start = self._next().s
        test = self._root(self._expr())
        end = self._need(":").s
        inside, plain, nested = self._raw().indent, False, []
        while self._raw().kind == "nl" and self._raw().indent == inside and inside > deep:
            self.i += 1
            while True:
                kind, at, to = self._pattern(nested)
                plain = plain or kind == "value"
                if not self._take(","):
                    break
            first = Anchor(None)
            if self._take("when"):
                outer, self.anchor = self.anchor, first
                self._root(self._expr())
                self.anchor = outer
            self._need(":")
            self._block(inside, first)
        if plain:
            self._op("match", [test], start, end)
        for s, e in nested:
            self.unit.ops.append(Op("match", [], s, e, True))

    def _pattern(self, nested, deep=False):
        t = self._peek()
        kind = "free"
        if self._take("var"):
            self.unit.locals.setdefault(self._next().text, [])
        elif t.text == "_" or t.text == "..":
            self._next()
        elif t.text in ("[", "{"):
            self._open(t.text)
            close = "]" if t.text == "[" else "}"
            while not self._is(close):
                if t.text == "{" and not self._is(".."):
                    self._root(self._expr())
                    if self._take(":"):
                        self._pattern(nested, True)
                else:
                    self._pattern(nested, True)
                if not self._take(","):
                    break
            self._close(close)
        else:
            node = self._root(self._expr())
            kind = "value"
            if deep:
                nested.append((node.s, node.e))
        return kind, t.s, self._end()

    # --- expressions ---
    def _op(self, op, terms, s, e):
        for term in terms:
            term.anchor = term.anchor or self.anchor
        self.unit.ops.append(Op(op, terms, s, e))

    def _expr(self, least=1):
        left = self._prefix()
        while True:
            t = self._peek()
            if t.kind not in ("op", "id"):
                return left
            text = t.text
            if text in ("(", "[", ".") and POST >= least:
                left = self._postfix(left, text)
            elif text == "if" and TERNARY >= least:
                self._next()
                test = self._expr(TERNARY)
                self._need("else")
                other = self._expr(TERNARY)
                left = Node("ternary", left.s, other.e, [left, test, other])
            elif text == "as" and AS >= least:
                self._next()
                self._type()
                left = Node("cast", left.s, self._end(), [left])
            elif text == "is" and IS >= least:
                self._next()
                self._take("not")
                self._type()
                left = Node("is", left.s, self._end(), [left])
            elif text == "not" and IN >= least:
                self._next()
                self._need("in")
                left = self._binary(left, "in", self._expr(IN + 1))
            elif text in BINARY and BINARY[text] >= least:
                self._next()
                left = self._binary(left, text, self._expr(BINARY[text] + 1))
            else:
                return left

    def _binary(self, left, op, right):
        if op not in LOGIC:
            self._op(op, [left, right], left.s, right.e)
        return Node("binary", left.s, right.e, [left, right], op)

    def _postfix(self, left, text):
        if text == ".":
            self._next()
            t = self._next()
            left.anchor = left.anchor or self.anchor
            return Node("attr", left.s, t.e, [left], t.text)
        if text == "(":
            args = self._args("(", ")")
            return Node("call", left.s, self._end(), [left] + args)
        args = self._args("[", "]")
        return Node("index", left.s, self._end(), [left] + args)

    def _args(self, opening, closing):
        self._open(opening)
        out = []
        while not self._is(closing):
            out.append(self._expr())
            if not self._take(","):
                break
        self._close(closing)
        return out

    def _prefix(self):
        t = self._next()
        if t.kind == "num":
            return Node("num", t.s, t.e, name=t.text)
        if t.kind == "str":
            return Node("str", t.s, t.e, name=t.text)
        text = t.text
        if text in ("not", "!", "-", "+", "~"):
            kid = self._expr({"not": NOT, "!": NOT, "~": BITNOT}.get(text, SIGN))
            if kid.kind != "num":
                self._op(text, [kid], t.s, kid.e)
            return Node("unary", t.s, kid.e, [kid], text)
        if text == "await":
            kid = self._expr(AWAIT)
            return Node("await", t.s, kid.e, [kid])
        if text == "(":
            self.multi.append(True)
            kid = self._expr()
            end = self._close(")")
            return Node("group", t.s, end.e, [kid])
        if text == "[":
            self.i -= 1
            kids = self._args("[", "]")
            return Node("array", t.s, self._end(), kids)
        if text == "{":
            return self._dictionary(t)
        if text == "func":
            return self._lambda(t)
        if text in ("$", "%"):
            return self._node_path(t)
        if t.kind == "id":
            return Node("const" if text in CONSTANTS else "id", t.s, t.e, name=text)
        self.i -= 1
        self._fail("expression attendue")

    def _dictionary(self, t):
        self.multi.append(True)
        kids = []
        while not self._is("}"):
            key = self._expr()
            if self._take("="):
                key = Node("str", key.s, key.e, name=repr(key.name))  # forme { nom = valeur }
            else:
                self._need(":")
            kids += [key, self._expr()]
            if not self._take(","):
                break
        end = self._close("}")
        return Node("dict", t.s, end.e, kids)

    def _lambda(self, t):
        if not self._is("("):
            self._next()
        unit = Unit(f"lambda{len(self.unit.lambdas) + 1}", self.cls, self.unit, self.line(t.s))
        self.unit.lambdas.append(unit)
        self._signature_and_body(unit)
        return Node("lambda", t.s, self._end(), unit=unit)

    def _node_path(self, t):
        if self._peek().kind == "str":
            self._next()
        else:
            self._take("%")
            self._next()
            while self._is("/"):
                self._next()
                self._take("%")
                self._next()
        return Node("path", t.s, self._end())
