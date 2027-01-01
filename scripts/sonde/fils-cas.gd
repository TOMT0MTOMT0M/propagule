extends RefCounted
## Cas connus de scripts/verif-fils.sh --essai. Jamais exécuté, jamais dans le jeu : Godot l'analyse seulement.
## En bout de ligne, `# SANS TYPE: a | b` donne les termes que l'outil doit trouver ; une ligne sans marque ne doit rien
## rendre. Un cas de plus : une ligne ici, avec ou sans marque.

const Shapes := preload("res://landscape/shapes.gd")
const TABLE := {"high": 2.0, "deep": {"wide": 3.0}}
const ROWS := [{"wide": 1.0}, {"wide": 2.0}]

enum Kind { SOFT, HARD }

var loose = 3.0
var firm := 3.0
var start = firm * loose # SANS TYPE: loose
static var shared := {}


func dictionaries(form: Dictionary, wide: float) -> void:
	var a: float = form.high * wide # SANS TYPE: form.high
	var high: float = form.high
	var b := high * wide
	var c: Vector3 = Vector3.UP * form.high # SANS TYPE: form.high
	var d: float = float(form.high) * wide
	var e := (form.high as float) * wide
	var f: bool = form["high"] > form["low"] # SANS TYPE: form["high"] | form["low"]
	var g: float = form.get("high", 1.0) + 1.0 # SANS TYPE: form.get("high", 1.0)
	var h: float = maxf(form.high, 1.0) + 1.0
	form.high += 1.0 # SANS TYPE: form.high
	form["n"] = 1.0
	b += form.high # SANS TYPE: form.high
	b -= high


func arrays(plain: Array, reals: Array[float], packed: PackedFloat32Array, nested: Array[Dictionary]) -> void:
	var i := 1
	var a: float = plain[0] + 1.0 # SANS TYPE: plain[0]
	var b := reals[i] + 1.0
	var c := packed[i - 1] / 2.0
	var d: float = nested[0].high / 2.0 # SANS TYPE: nested[0].high
	var e: float = plain.map(func(x: float) -> float: return x * 2.0)[0] * 3.0 # SANS TYPE: plain.map(func(x: float) -> float: return x * 2.0)[0]
	var f := plain + reals
	plain[i] *= 2.0 # SANS TYPE: plain[i]
	reals[i] *= 2.0


func parameters(any, soft = 2.0, hard := 2.0) -> void:
	var a = any * 2.0 # SANS TYPE: any
	var b = soft + hard # SANS TYPE: soft
	var c := hard ** 2.0
	var d := -hard
	var e = -any # SANS TYPE: any
	var f = a # typé ni l'un ni l'autre : une copie n'est pas un calcul
	var g = 5
	var h = g + 1 # SANS TYPE: g
	var k: float = f + g if hard > 1.0 else 0.0 # SANS TYPE: f | g


func known() -> float:
	return 1.0


func unknown():
	return 1.0


func returns() -> void:
	var a := known() * 2.0
	var b = unknown() * 2.0 # SANS TYPE: unknown()
	var c = self.unknown() * known() # SANS TYPE: self.unknown()
	var d = loose * firm # SANS TYPE: loose
	var e := absf(firm) * 2.0
	var f = abs(loose) * 2.0 # SANS TYPE: abs(loose)


func loops(plain: Array, reals: Array[float], bag: Dictionary) -> void:
	for x in plain:
		firm = x * 2.0 # SANS TYPE: x
	for x: float in plain:
		firm = x * 2.0
	for x in reals:
		firm = x * 2.0
	for i in 4:
		firm = i * 2.0
	for i in range(1, 4):
		firm = i * 2.0
	for key in bag:
		if key == "high": # SANS TYPE: key
			continue
	while firm < bag.high: # SANS TYPE: bag.high
		firm += 1.0


func lambdas(plain: Array) -> void:
	var a := func(x): return x * 2.0 # SANS TYPE: x
	var b := func(x: float) -> float: return x * 2.0
	plain.sort_custom(func(p, q): return p.z < q.z) # SANS TYPE: p.z | q.z
	plain.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.z < q.z)
	plain.map(
		func(x):
			var y: float = x
			if y > 1.0:
				return y * 2.0
			return x + 1.0, # SANS TYPE: x
	)
	var c = a.call(1.0) + 1.0 # SANS TYPE: a.call(1.0)
	var d: float = b.call(1.0)


func constants(i: int, name: String) -> void:
	var a := 2.0 * TABLE.high
	var b := 2.0 * TABLE.deep.wide
	var c: float = 2.0 * ROWS[i].wide # SANS TYPE: ROWS[i].wide
	var d: float = 2.0 * TABLE[name] # SANS TYPE: TABLE[name]
	var e := Kind.HARD
	var f := e == Kind.SOFT
	var g := i % 3
	var h := i / 3


func texts(form: Dictionary, name: String) -> void:
	var a := "%s et %d" % [form.name, form.count]
	var b: String = "%s # %% \" pas un commentaire" % form.name # SANS TYPE: form.name
	var c: String = "a" + form.name # SANS TYPE: form.name
	var d := name + "a % b"
	var e: bool = form.name == "x" # SANS TYPE: form.name
	var f := &"tag" == StringName(name)
	var g := """un texte
long * %s""" % name


func logic(form: Dictionary, plain: Array, flag: bool) -> void:
	var a: bool = form.on and flag or form.off
	var b: bool = not form.on # SANS TYPE: form.on
	var c: bool = !form.on # SANS TYPE: form.on
	var d := not flag
	var e: bool = form.name in plain # SANS TYPE: form.name
	var f: bool = "x" not in form
	var g: bool = "x" in form.list # SANS TYPE: form.list
	var h: int = form.bits & 3 # SANS TYPE: form.bits
	var k: int = ~form.bits # SANS TYPE: form.bits
	var m: int = 1 << form.shift # SANS TYPE: form.shift
	if form.on:
		pass
	elif form.size > 2: # SANS TYPE: form.size
		pass
	elif flag: a = form.a + form.b # SANS TYPE: form.a | form.b
	else: a = flag


func objects(node: Node, any, maker: Shapes.Builder) -> void:
	var a := node == null # SANS TYPE: node (objet Node)
	var b := not node # SANS TYPE: node (objet Node)
	var c := is_instance_valid(node)
	var d := node is Node3D
	if node:
		pass
	if maker != null: # SANS TYPE: maker (objet Builder)
		pass
	var e = any == null # SANS TYPE: any


func matches(any, kind: Kind, pair: Array) -> void:
	match any: # SANS TYPE: any
		1:
			pass
		var other when other > 2: # SANS TYPE: other
			pass
	match kind:
		Kind.SOFT:
			pass
	match any:
		_:
			pass
	match pair:
		[1, var _b]: # SANS TYPE: élément du motif
			pass


func continued(form: Dictionary, wide: float) -> void:
	var a: float = (
		wide # SANS TYPE: wide * form.high
		* form.high # SANS TYPE: form.high
		+ 1.0
	)
	var b := wide \
		* 2.0
	var c: float = wide * (form.high) # SANS TYPE: (form.high)
	var d: float = [form.high, form.low].max() - wide; var e := wide * 2.0 # SANS TYPE: [form.high, form.low].max()
	assert(form.high > 1.0, "trop bas") # SANS TYPE: form.high


class Inner:
	var weight = 1.0
	var size := 1.0:
		get:
			return size * weight # SANS TYPE: weight
		set(value):
			size = value * 2.0

	static func twice(x) -> float:
		return x * 2.0 # SANS TYPE: x
