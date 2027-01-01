extends RefCounted
## La pose de l'herbe triée du monde ouvert (spec 029, lot 2) : quelles tuiles sont là, lesquelles se trient, combien
## de touffes chaque quart dessine. `open_cover.gd` lui passe la main quand le tri est allumé ; éteint, ce fichier ne
## sert pas. Le noyau est dans `grass_cook.gd`.
##
## **Une image ne paie que ce qui se verrait.** Est fait dans l'image même : une tuile neuve dont l'œil peut voir un
## brin, un paquet de quarts choisi depuis trop loin (`_lag`), une liste dont les arbres tout proches viennent de
## changer. Tout le reste attend son tour et se partage un seul budget (`BUDGET`, envoi à la carte compris) :
## 1. une part pour la grille qui en remplace une autre (`_rises`), et le reste si rien d'autre n'attend ;
## 2. les tuiles dont le sol vient d'arriver, puis les tuiles neuves encore hors de vue ;
## 3. les paquets de quarts à revoir, avant qu'ils ne pressent ;
## 4. les listes à refaire (sol, arbres, densité), les plus proches d'abord ; les comptes revenus de la carte ;
## 5. la rangée où l'œil va, lue d'avance ; les nœuds à rendre.
## Au chargement, après un voyage et pendant la pause, tout se fait d'un coup.
##
## **Jamais un trou, jamais une herbe en double.**
## - Une tuile triée sur un sol ou un couvert qui n'est pas encore là garde toutes ses touffes (`Trees.RAW`) : le
##   shader les juge, comme sans tri. Sa vraie liste peut donc attendre.
## - Une grille dont le côté change se refait à côté, cachée, avec son atlas et sa matière. L'ancienne reste montrée,
##   à son ancienne portée, et suit le joueur ; l'échange se fait en une image pour toutes les familles (`_commit`).

const GrassCook := preload("res://world/grass_cook.gd")
const OpenGround := preload("res://world/open_ground.gd")
const OpenShade := preload("res://world/open_shade.gd")
const Trees := GrassCook.Trees
const QUARTERS := 4
const SPLIT := 2
## Une liste triée se dessine par paquets : le nombre de touffes d'un nœud est un multiple de celui-ci.
const RUNG := 16
## Rang d'une tuile où rien ne pousse.
const BARE := 255
## Tours de grille ajoutés à `cook_shift` : la plus petite tuile de la plus petite grille tient ainsi 16 km.
const TURNS := 4096
## Le couvert des arbres pèse en entier jusqu'à la première distance (m), plus rien après la seconde (`open_shade`).
const BELT := Vector2(66.0, 86.0)
const ROUGH := 0.6
## Tout ce qui peut attendre, par image de `BEAT` (µs), l'envoi à la carte compris. Une image plus longue a droit à
## plus, trois fois au plus : la même part du temps, sinon rien ne finirait à basse cadence.
const BUDGET := 1000
const BEAT := 16667
## La part du budget que prend d'abord une grille en construction. Passé `HASTE` (µs), cette part grandit, deux fois
## de plus par seconde, `RUSH` fois au plus. Une place déjà posée n'y revient jamais (`_settle`) : même en course, ce
## qui reste à poser ne fait que diminuer, et l'échange n'a rien à finir d'un coup. Tout posé, il attend encore les comptes
## de la carte et des paquets à jour (`_is_fresh`), `LATE` (µs) au plus : un garde-fou, que le banc refuse de voir servir.
const RISING := 0.5
const HASTE := 500000
const LATE := 3000000
const RUSH := 4.0
## Au plus tant d'images de suite sans rien faire de ce qui attend, même si le pressé a tout pris.
const PATIENCE := 4
## Au-delà de ce pas (m) d'une image à l'autre, c'est un chargement ou un voyage.
const LEAP := 32.0
const NEVER := Vector2i(1 << 20, 0)
## Tuiles revues ensemble. Un paquet choisi depuis un point vaut jusqu'à un quart de tuile de là (`SLACK`) ; on le
## revoit un peu avant s'il reste du temps (`EARLY`), dans l'image même au bout.
const SLICE := 16
const SLACK := 0.25
## Tuiles de plus par côté qu'une grille peut garder avant d'être refaite plus petite.
const SPARE := 2
## Part du jeu à partir de laquelle un paquet se revoit si l'image a du temps : assez tard pour ne pas le revoir deux
## fois pour rien.
const EARLY := 0.75
## Le sol fin va au moins jusque-là (m) de l’œil quand toute sa fenêtre est là.
const SURE := 370.0
const TRASH := 8
const CALM := 30
## Tuiles qui apprennent un réglage neuf en une fois (`_sweep`).
const SWEEP := 48
## Tuiles lues d'avance gardées : au-delà, celles que personne n'est venu chercher s'en vont.
const MOST_AHEAD := 1000


## Une grille de tuiles d'une famille : ses nœuds, et ce que l'on sait de chacun.
class Grid:
	extends RefCounted
	var bed: Dictionary
	## Rang de la famille, et place de l'atlas : une famille en a deux, pour l'ancienne grille et la nouvelle.
	var index := 0
	var slot := 0
	var size := 1.0
	var side := 0
	var reeds := false
	var material: ShaderMaterial
	var holder: Node3D
	## Par quart, nul là où rien n'a encore poussé ; `made` : les mêmes, sans les nuls, pour qui les passe en revue.
	var nodes: Array[MultiMeshInstance3D] = []
	var made: Array[MultiMeshInstance3D] = []
	var at := NEVER
	var tiles: Array[Vector2i] = []
	## Ce que `_read` a lu sous chaque tuile : l'autre grille de la famille, pendant une construction, s'en sert.
	var told := PackedVector3Array()
	## Par quart : coin (repère du monde), vrai si de l'herbe peut y pousser, barreau montré, barreau de chaque portée.
	var lows := PackedVector2Array()
	var dry := PackedByteArray()
	var rungs := PackedInt32Array()
	var steps := PackedInt32Array()
	## Par tuile : comptes connus, poids des arbres, liste d'origine (`BARE` : rien), à trier de nouveau.
	var known := PackedByteArray()
	var trees := PackedByteArray()
	var ranks := PackedByteArray()
	var stale := PackedByteArray()
	## Barreau de la liste entière, par rang et par quart : ce qu'un quart montre avant le retour de ses comptes.
	var fulls := PackedInt32Array()
	var shown := PackedFloat32Array()
	## Par paquet : l'œil du dernier choix, et le chemin parcouru alors. Le plus ancien est à `cursor`.
	var eyes := PackedVector2Array()
	var paths := PackedFloat64Array()
	var cursor := 0
	## Paquets à revoir avant l'échange, la portée ayant grandi.
	var short := 0
	var ring := Vector2.ZERO
	var span := 0.0
	## Jusqu'où (m) une tuile se montre, sur chaque axe. Une rangée de plus attend au-delà, si la grille en a une
	## (`_want`) : posée, triée et comptée avant d'entrer dans la vue.
	var edge := 0.0
	## Tuiles qui n'ont pas encore appris le dernier réglage, et s'il touche leur liste (la densité) ou les ombres seules.
	var due := 0
	var thin := false
	var stretch := 1.0
	## Places jamais posées d'une grille en construction, la plus proche à la fin.
	var todo := PackedInt64Array()
	var rounded := {}
	var cast := -1
	## Où en est `_foresee` : tuiles lues, pour quelle place et quel cap.
	var seen := 0
	var seen_from := NEVER
	var seen_turn := Vector2i.ZERO


	func count() -> int:
		return side * side


	func tile_at(place: int) -> Vector2i:
		var half := side / 2
		return Vector2i(
			at.x - half + posmod(place % side - at.x + half, side), at.y - half + posmod(place / side - at.y + half, side)
		)


	func place_of(tile: Vector2i) -> int:
		return posmod(tile.y, side) * side + posmod(tile.x, side)


	## Donne à chaque quart de `from` à `to` assez de touffes pour celles que l'œil peut voir : la liste est rangée par
	## tirage de portée, `vertex()` écarte une touffe dès que sa distance × (0,88 + 0,24 × tirage) passe `reach.w`.
	func choose(from: int, to: int, eye: Vector2) -> void:
		var slack := size * SLACK
		var whole := Vector2.ONE * size
		var part := whole / SPLIT
		var most := edge + slack
		var outer := (ring.y + slack) * (ring.y + slack)
		var inner := ring.x - slack
		# En deçà, toutes les classes se voient.
		var full := span / 1.12 + slack
		full *= full
		for first in range(from, to, QUARTERS):
			if dry[first] == 0:
				continue
			# Le premier quart a le coin de la tuile.
			var gap := lows[first] - eye
			gap = gap.max(-gap - whole).max(Vector2.ZERO)
			# Une tuile tout entière hors de vue, ou tout entière là où chaque classe se voit : rien à peser par quart.
			if gap.x > most or gap.y > most or gap.length_squared() > outer:
				for i in range(first, first + QUARTERS):
					if rungs[i] != 0:
						_show(i, 0)
				continue
			if inner <= 0.0 and known[first >> 2] == 1:
				var near := lows[first] - eye
				if near.abs().max((near + whole).abs()).length_squared() <= full:
					for i in range(first, first + QUARTERS):
						if steps[i * 8 + 7] != rungs[i]:
							_show(i, steps[i * 8 + 7])
					continue
			for i in range(first, first + QUARTERS):
				var rung := 0
				var low := lows[i] - eye
				var away := low.max(-low - part).max(Vector2.ZERO).length_squared()
				if away <= outer and (inner <= 0.0 or low.abs().max((low + part).abs()).length() >= inner):
					if known[i >> 2] == 0:
						rung = fulls[ranks[i >> 2] * QUARTERS + (i & 3)]
					elif away <= full:
						rung = steps[i * 8 + 7]
					else:
						var draw := (span / (sqrt(away) - slack) - 0.88) / 0.24
						if draw > 0.0:
							rung = steps[i * 8 + clampi(ceili(draw * 8.0), 1, 8) - 1]
				if rung != rungs[i]:
					_show(i, rung)


	func _show(i: int, rung: int) -> void:
		rungs[i] = rung
		var node := nodes[i]
		if rung > 0:
			node.multimesh = (bed.round_ladder if rounded.has(i) else bed.ladder)[rung - 1]
		node.visible = rung > 0


var cook: GrassCook
## La grille montrée de chaque famille ; nulle si elle est éteinte. Même ordre que `cover._beds`.
var grids: Array[Grid] = []
## Quarts posés à la dernière image.
var laid := 0
## La dernière image (µs) : cartes et tuiles neuves, paquets pressés, ce qui attendait, envoi ; et ce qui y a été fait.
## Pour le journal.
var parts := PackedInt32Array([0, 0, 0, 0])
var done := {}
## Durée d'une image (µs) dite par une preuve ; zéro : mesurée.
var tempo := 0

var _cover: Node3D
var _ground: Node3D
var _told := ""
## Celles qui se construisent, par famille ; nulle : rien à remplacer.
var _rises: Array[Grid] = []
## Ce que chaque famille doit devenir : {on, side, edge, span, ring, stretch, reach, band, shown, fulls}.
var _wants: Array[Dictionary] = []
## Celles qu'il reste à commencer.
var _lacking: Array[int] = []
var _changed := false
var _pending := false
## Les deux matières de chaque famille : la montrée et la prochaine.
var _skins: Array[Array] = []

## L'œil et le joueur vus de dessus, repère du monde ; le chemin de celui des deux qui bouge le plus.
var _eye := Vector2.INF
var _walker := Vector2.ZERO
var _path := 0.0
## Ce chemin, à la dernière image (m).
var _stride := 0.0
var _whole := true
var _loading := true
var _idle := 0
## Durée de la dernière image (µs), son début, et depuis quand une construction dure.
var _beat := BEAT
var _began := 0
var _waited := 0
## Depuis quand tout est posé sans que l'échange ait pu se faire (µs).
var _ripe := 0
var _calm := 0
var _rounded_from := Vector2.INF
## Le cap de l'œil, lissé ; les tuiles lues d'avance (`_foresee`) : (tuile, famille) -> ce que rend `_read`.
var _heading := Vector2.ZERO
var _ahead := {}

## Tuiles neuves hors de vue : (atlas, place) -> [chemin où elles pourront se voir, tuile], et les mêmes par ordre.
var _queue := {}
var _order: Array[Vector2i] = []
var _order_old := false
## Tuiles posées avant leur sol, puis celles dont le sol vient d'arriver.
var _early := {}
var _found := PackedInt64Array()
var _found_old := false
## Listes à refaire, la plus proche à la fin ; `Grid.stale` dit si c'est encore vrai.
var _late := PackedInt64Array()
var _late_old := false
## Changements de carte à répercuter : [case, côté, marge, arbres ?, grilles qui ne le savent pas encore].
var _news: Array[Array] = []
## Comptes revenus de la carte, par atlas : place -> trente-deux nombres.
var _fresh: Array[Dictionary] = []
var _trash := []
## Les grilles montrées, puis celles qui se construisent.
var _active: Array[Grid] = []

## Ce que les cartes du shader tiennent : morceaux de sol (`_held_chunks`), carrés de couvert.
var _maps_seen := []
var _maps: Array[Dictionary] = [{}, {}]
var _shade_seen: Array[Vector2i] = []
var _sure := false


func _init(cover: Node3D, with: GrassCook, told: String) -> void:
	_cover = cover
	_ground = cover._ground
	cook = with
	_told = told
	cook.prepare(cover._beds)
	cook.counted.connect(_on_counted)
	var many: int = cover._beds.size()
	grids.resize(many)
	_rises.resize(many)
	for n in many * 2:
		_fresh.append({})
	for bed: Dictionary in cover._beds:
		_skins.append([bed.material])
		_skin(bed.index, 1)
		_wants.append({})
		var most := 0
		for list: Dictionary in bed.lists[-1]:
			most = maxi(most, list.picks.size())
		bed.ladder = _ladder(bed.meshes[0], most)
		if bed.has("rounds"):
			bed.round_ladder = _ladder(bed.rounds[0], most)


## Les mêmes touffes nues, par paquets de `RUNG` : seule leur quantité compte, la place vient de l'atlas.
func _ladder(mesh: Mesh, most: int) -> Array[MultiMesh]:
	var out: Array[MultiMesh] = []
	var rows := PackedFloat32Array()
	for n in ceili(float(most) / RUNG):
		for i in RUNG:
			rows.append_array([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0])
		var rung := MultiMesh.new()
		rung.transform_format = MultiMesh.TRANSFORM_3D
		rung.mesh = mesh
		rung.instance_count = (n + 1) * RUNG
		rung.buffer = rows
		out.append(rung)
	return out


## Mêmes maillages que les listes ordinaires, selon le profil.
func set_meshes() -> void:
	for bed: Dictionary in _cover._beds:
		var mesh: Mesh = bed.sets[0].mesh
		for rung: MultiMesh in bed.ladder:
			rung.mesh = mesh
		if bed.has("round_ladder"):
			for rung: MultiMesh in bed.round_ladder:
				rung.mesh = bed.rounds[maxi(bed.meshes.find(mesh), 0)]


## Un réglage ou la taille du corps a changé : rien ne bouge avant la prochaine image, plusieurs de suite n'en font
## qu'un.
func apply() -> void:
	_changed = true
	_calm = 0


## Tout rend sa place : fin de vie, ou témoin d'une preuve (`sort_grass`).
func clear() -> void:
	for grid in _active.duplicate():
		_retire(grid)
	for bed: Dictionary in _cover._beds:
		bed.nodes = [] as Array[MultiMeshInstance3D]
	while not _trash.is_empty():
		_bin(_trash.pop_back())
	_pending = false
	_lacking.clear()
	_ahead.clear()
	_eye = Vector2.INF


## `eye` et `walker` : vus de dessus, repère du monde. À appeler une fois par image, après le sol et avant le dessin.
func follow(eye: Vector2, walker: Vector2, start: int) -> void:
	var step := maxf(eye.distance_to(_eye), walker.distance_to(_walker)) if _eye.is_finite() else INF
	# Le chargement donne au sol un budget plus grand : l'herbe ne compte pas non plus, jusqu'à l'image d'après.
	var opening: bool = _ground.budget > _ground.BUDGET
	_whole = step > LEAP or _loading or opening or not _cover.can_process()
	_loading = opening
	var moved_by := eye - _eye if _eye.is_finite() else Vector2.ZERO
	_eye = eye
	_walker = walker
	_stride = step
	_beat = clampi(tempo if tempo > 0 else start - _began, 1000, 100000)
	_began = start
	laid = 0
	done = {}
	if _whole:
		_path += LEAP
		_ahead.clear()
	else:
		_path += step
		_heading = _heading.lerp(moved_by.normalized(), 0.1) if step > 0.005 else _heading
	if _ahead.size() > MOST_AHEAD:
		_ahead.clear()
	_follow_maps()
	if _changed:
		_meet()
	for grid in _active:
		_step(grid)
	# Avant les paquets pressés : ceux de l'ancienne grille ne se revoient pas pour rien.
	if not _whole:
		_swap()
	var stepped := Time.get_ticks_usec()
	if _whole:
		_finish()
	else:
		_press()
	var pressed := Time.get_ticks_usec()
	if not _whole:
		_share_out(start, int(BUDGET * clampf(float(_beat) / BEAT, 1.0, 3.0)))
	var shared := Time.get_ticks_usec()
	cook.flush()
	_round_near()
	parts = PackedInt32Array([stepped - start, pressed - stepped, shared - pressed, Time.get_ticks_usec() - shared])


func _list() -> void:
	_active = []
	for list in [grids, _rises]:
		for grid: Grid in list:
			if grid != null:
				_active.append(grid)


func _grid(slot: int) -> Grid:
	for grid in _active:
		if grid.slot == slot:
			return grid
	return null


# --- Le budget ---


## Ce qui se verrait : à faire dans l'image, quoi qu'il en coûte.
func _press() -> void:
	_sort_queue()
	while not _order.is_empty():
		var key: Vector2i = _order[-1]
		if _queue.has(key):
			if _queue[key][0] > _path:
				break
			_lay_waiting(key)
		_order.pop_back()
	for grid in grids:
		if grid == null:
			continue
		for n in grid.paths.size():
			if _lag(grid) < 1.0:
				break
			_look(grid)


## Ce que l'œil a parcouru depuis le choix du plus ancien paquet, en part du jeu qu'il a.
func _lag(grid: Grid) -> float:
	return (_path - grid.paths[grid.cursor]) / (grid.size * SLACK)


## Ce qui peut attendre, chacun son tour : `budget` depuis `start`, envoi à venir compris. La construction a d'abord sa
## part, quoi que le pressé ait pris.
func _share_out(start: int, budget: int) -> void:
	if _pending:
		_waited += _beat
		var least := budget * RISING * clampf(1.0 + (_waited - HASTE) / 5e5, 1.0, RUSH)
		var ends := Time.get_ticks_usec() + int(least)
		while _advance() and Time.get_ticks_usec() < ends:
			pass
	else:
		_waited = 0
		_ripe = 0
	var until := start + budget - cook.usual
	if Time.get_ticks_usec() >= until:
		_idle += 1
		if _idle < PATIENCE:
			return
		until = 0
	_idle = 0
	while _one():
		if Time.get_ticks_usec() >= until:
			return


## La plus proche des tuiles dont le sol vient d'arriver : de la terre nue tant qu'elle n'est pas posée.
func _place_found() -> bool:
	if _found_old:
		_found.sort()
		_found_old = false
	var key := _unpack(_found[-1])
	_found.resize(_found.size() - 1)
	var grid := _grid(key.x)
	if grid != null and key.y < grid.count() and not _queue.has(key) and grid.tiles[key.y] != NEVER:
		_place(grid, key.y, grid.tiles[key.y])
	return _count(&"found")


## Une seule petite chose de ce qui attend, la plus utile d'abord. Faux s'il n'y a plus rien.
func _one() -> bool:
	if not _found.is_empty():
		return _place_found()
	while not _order.is_empty():
		var key: Vector2i = _order.pop_back()
		if _queue.has(key):
			_lay_waiting(key)
			return _count(&"queue")
	for grid in grids:
		if grid != null and _lag(grid) >= EARLY:
			_look(grid)
			return _count(&"looks")
	if not _news.is_empty():
		_spread()
		return _count(&"news")
	for grid in _active:
		if grid.due > 0:
			_sweep(grid)
			return _count(&"sweep")
	if _late_old:
		_late.sort()
		_late_old = false
	while not _late.is_empty():
		var key := _unpack(_late[-1])
		_late.resize(_late.size() - 1)
		var grid := _grid(key.x)
		if grid != null and key.y < grid.count() and grid.stale[key.y] == 1:
			_cook_tile(grid, key.y)
			_choose_tile(grid, key.y)
			return _count(&"late")
	for slot in _fresh.size():
		for place: int in _fresh[slot]:
			_take(slot, place)
			return _count(&"counts")
	if _pending and _advance():
		return true
	if _foresee():
		return _count(&"ahead")
	if not _trash.is_empty():
		for n in mini(TRASH, _trash.size()):
			_bin(_trash.pop_back())
		return _count(&"trash")
	return false


## Un pas de la construction. Faux s'il n'y a qu'à attendre les comptes, ou l'échange de l'image suivante. Ce qui laisse
## de la terre nue passe d'abord : la part d'une construction longue prend sinon toute l'image.
func _advance() -> bool:
	if not _found.is_empty():
		return _place_found()
	if not _lacking.is_empty():
		_raise_next()
		return _count(&"raise")
	# Les grandes tuiles d'abord : les petites, à portée courte, seraient à refaire à chaque pas en attendant.
	var next: Grid = null
	for grid in _rises:
		if grid != null and not grid.todo.is_empty() and (next == null or grid.size > next.size):
			next = grid
	if next != null:
		_build(next)
		return _count(&"rise")
	# Sans ses comptes, une tuile se dessinerait entière : juste, mais lourde.
	for grid in _rises:
		if grid != null:
			for place: int in _fresh[grid.slot]:
				_take(grid.slot, place)
				return _count(&"counts")
	for grid in _active:
		if grid.short > 0 or (grid == _rises[grid.index] and not _is_quick(grid) and _lag(grid) >= EARLY):
			_look(grid)
			return _count(&"looks")
	return false


## L'œil va si vite que tous les paquets de cette grille se revoient à chaque image : ceux d'une grille
## cachée attendent l'échange, où ils remplacent ceux de l'ancienne.
func _is_quick(grid: Grid) -> bool:
	return _stride > grid.size * SLACK


func _bin(node: Node) -> void:
	if node != null:
		node.free()


func _count(what: StringName) -> bool:
	done[what] = done.get(what, 0) + 1
	return true


## Un chargement, un voyage, une pause : tout d'un coup, sans attendre le retour des comptes.
func _finish() -> void:
	while not _lacking.is_empty():
		_raise_next()
	for grid in _rises:
		while grid != null and not grid.todo.is_empty():
			_build(grid)
	if _pending:
		_commit()
	for key: Vector2i in _queue.keys():
		_lay_waiting(key)
	_order.clear()
	while not _found.is_empty():
		_one()
	while not _news.is_empty():
		_spread()
	for grid in _active:
		while grid.due > 0:
			_sweep(grid)
	for packed in _late:
		var key := _unpack(packed)
		var grid := _grid(key.x)
		if grid != null and key.y < grid.count() and grid.stale[key.y] == 1:
			_cook_tile(grid, key.y)
	_late.clear()
	for slot in _fresh.size():
		for place: int in _fresh[slot].keys():
			_take(slot, place)
	for grid in grids:
		if grid != null:
			for n in grid.paths.size():
				_look(grid)
			_stagger(grid)


## Ce qui attend encore, pour les preuves.
func waits() -> Dictionary:
	var due := 0
	for grid in _active:
		due += grid.due
	var fresh := 0
	for counts in _fresh:
		fresh += counts.size()
	return {
		"queue": _queue.size(), "found": _found.size(), "late": _late.size(), "news": _news.size(), "due": due,
		"counts": fresh, "trash": _trash.size(), "grids": int(_pending or _changed), "card": int(not cook.is_settled())
	}


## Vrai quand plus rien n'attend, ni tuile, ni liste, ni compte.
func is_settled() -> bool:
	return waits().values().max() == 0


# --- Les tuiles ---


## Distance vue de dessus (dm, à l'envers : la plus proche est la plus grande), atlas et place, en un seul nombre : un
## tableau de nombres se range sans appeler de script.
func _pack(grid: Grid, place: int, tile: Vector2i) -> int:
	var away := (_eye - (Vector2(tile) + Vector2(0.5, 0.5)) * grid.size).length()
	return maxi((1 << 20) - int(away * 10.0), 0) << 24 | grid.slot << 16 | place


static func _unpack(packed: int) -> Vector2i:
	return Vector2i(packed >> 16 & 255, packed & 65535)


## L'œil a changé de tuile : les places du bord prennent celles d'en face, chacune modulo le côté.
func _step(grid: Grid) -> void:
	var at := Vector2i((_eye / grid.size).floor())
	if at == grid.at:
		return
	var old := grid.at
	var half := grid.side / 2
	grid.at = at
	for y in range(at.y - half, at.y + half + 1):
		var from := at.x - half
		var to := at.x + half + 1
		if absi(y - old.y) <= half:
			if at.x > old.x:
				from = maxi(from, old.x + half + 1)
			else:
				to = mini(to, old.x - half)
		for x in range(from, to):
			_settle(grid, Vector2i(x, y))


## Une tuile neuve : dans l'image même si l'œil peut en voir un brin, sinon dans la file. La place garde d'ici là son
## ancienne tuile, elle aussi hors de vue.
func _settle(grid: Grid, tile: Vector2i) -> void:
	var place := grid.place_of(tile)
	# Encore dans `todo` : elle s'y posera pour la tuile qu'elle aura alors.
	if grid.tiles[place] == NEVER:
		return
	var key := Vector2i(grid.slot, place)
	var beyond := _beyond(grid, tile)
	if beyond > 0.0 and not _whole:
		_queue[key] = [_path + beyond, tile]
		_order_old = true
		return
	_queue.erase(key)
	_place(grid, place, tile)


## Le chemin que l'œil doit encore faire avant de pouvoir voir un brin de cette tuile ; négatif : il le peut déjà.
func _beyond(grid: Grid, tile: Vector2i) -> float:
	var low := Vector2(tile) * grid.size - _eye
	var gap := low.max(-low - Vector2.ONE * grid.size).max(Vector2.ZERO)
	return maxf(gap.length() - grid.ring.y, maxf(gap.x, gap.y) - grid.edge)


func _sort_queue() -> void:
	if not _order_old:
		return
	_order_old = false
	_order.assign(_queue.keys())
	_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _queue[a][0] > _queue[b][0])


func _lay_waiting(key: Vector2i) -> void:
	var tile: Vector2i = _queue[key][1]
	_queue.erase(key)
	var grid := _grid(key.x)
	if grid != null:
		_place(grid, key.y, tile)


func _place(grid: Grid, place: int, tile: Vector2i) -> void:
	var bed := grid.bed
	var size := grid.size
	var corner := Vector2(tile) * size
	var first := place * QUARTERS
	grid.tiles[place] = tile
	_rounded_from = Vector2.INF
	var ahead := Vector3i(tile.x, tile.y, grid.index)
	var told: Vector3 = _ahead[ahead] if _ahead.has(ahead) else _borrow(grid, tile)
	_ahead.erase(ahead)
	grid.told[place] = told
	var heights := Vector2(told.x, told.y)
	var most := told.z
	var key := Vector2i(grid.slot, place)
	if heights.x > heights.y:
		_early[key] = true
	else:
		_early.erase(key)
	if most <= 0.004:
		grid.ranks[place] = BARE
		grid.known[place] = 1
		grid.stale[place] = 0
		_fresh[grid.slot].erase(place)
		for index in range(first, first + QUARTERS):
			grid.dry[index] = 0
			if grid.rungs[index] > 0:
				grid.rungs[index] = 0
				grid.nodes[index].visible = false
		return
	grid.ranks[place] = clampi(ceili((most + 0.02) * 4.0) - 1, 0, bed.lists.size() - 1)
	# Le shader juge la finesse d'un brin depuis le pied du nœud : il doit être au niveau du sol.
	var level := (heights.x + heights.y) * 0.5
	var part := size / SPLIT
	var margin: float = bed.margin
	var box := AABB(
		Vector3(-margin, heights.x - ROUGH - level, -margin),
		Vector3(part + margin * 2.0, heights.y - heights.x + ROUGH * 2.0 + 2.2, part + margin * 2.0)
	)
	for quarter in QUARTERS:
		var index := first + quarter
		var low := corner + Vector2(quarter % SPLIT, quarter / SPLIT) * part
		grid.dry[index] = 1
		grid.lows[index] = low
		if grid.nodes[index] == null:
			grid.nodes[index] = _node(grid)
		var node := grid.nodes[index]
		node.position = Vector3(low.x, level, low.y)
		node.custom_aabb = box
		laid += 1
	_cook_tile(grid, place)
	_choose_tile(grid, place)


## La même tuile est souvent déjà dans l'autre grille de la famille : la grande moitié d'une construction.
func _borrow(grid: Grid, tile: Vector2i) -> Vector3:
	var other := grids[grid.index] if grid != grids[grid.index] else _rises[grid.index]
	if other != null:
		var place := other.place_of(tile)
		var told := other.told[place]
		# Une tuile posée avant son sol est à lire.
		if other.tiles[place] == tile and told.x <= told.y:
			return told
	return _read(grid, tile)


## Hauteurs du sol sous une tuile (à l'envers si le sol manque), et le plus d'herbe qui puisse y pousser : les trois
## quarts du coût d'une tuile, d'où `_foresee`.
func _read(grid: Grid, tile: Vector2i) -> Vector3:
	var corner := Vector2(tile) * grid.size
	var heights: Vector2 = _cover._span(corner, grid.size)
	var most := 0.0
	if heights.x <= heights.y and heights.y > 0.1:
		most = _cover._reeds_most(corner, grid.size) if grid.reeds else _cover._share_most(corner, grid.size)
	return Vector3(heights.x, heights.y, most)


## Lit d'avance une tuile de la rangée ou de la colonne où l'œil va : la poser ne coûtera presque plus rien. Faux si
## tout est lu.
func _foresee() -> bool:
	for grid in grids:
		if grid == null:
			continue
		var turn := Vector2i(signi(int(_heading.x * 4.0)), signi(int(_heading.y * 4.0)))
		if grid.seen_from != grid.at or grid.seen_turn != turn:
			grid.seen_from = grid.at
			grid.seen_turn = turn
			grid.seen = 0
		var half := grid.side / 2
		while grid.seen < grid.side * 2:
			var n := grid.seen % grid.side - half
			var across := grid.seen < grid.side
			grid.seen += 1
			if (turn.x if across else turn.y) == 0:
				continue
			var step := Vector2i(turn.x * (half + 1), n) if across else Vector2i(n, turn.y * (half + 1))
			var tile := grid.at + step
			var key := Vector3i(tile.x, tile.y, grid.index)
			if _ahead.has(key):
				continue
			var told := _read(grid, tile)
			if told.x <= told.y:
				_ahead[key] = told
			return true
	return false


func _node(grid: Grid) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.visible = false
	node.material_override = grid.material
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.cast_shadow = grid.cast
	grid.holder.add_child(node)
	grid.made.append(node)
	return node


func _cast(bed: Dictionary) -> int:
	if not _cover._shadows or (bed.doubled and _cover._plant_shade > 0.0):
		return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return _cover.MODES[bed.shade]


## Le sol d'un morceau est là : les tuiles qui l'attendaient se posent, les plus proches d'abord.
func ground_came() -> void:
	for key: Vector2i in _early:
		var grid := _grid(key.x)
		if grid != null and key.y < grid.count():
			_found.append(_pack(grid, key.y, grid.tiles[key.y]))
	_early.clear()
	_found_old = true
	# Un sol plus fin peut remplacer celui qu'on avait lu.
	_ahead.clear()
	for grid in _active:
		grid.seen_from = NEVER


# --- Les listes ---


## Dresse la liste d'une tuile. Ses comptes d'avant ne valent plus rien : tous les quarts sont pleins d'ici là.
## `corner` se compte depuis l'origine de Godot, comme le shader.
func _cook_tile(grid: Grid, place: int) -> void:
	var tile := grid.tiles[place]
	grid.known[place] = 0
	grid.stale[place] = 0
	var trees := _trees_of(grid, tile)
	if not (_sure and (grid.side / 2 + 1) * grid.size < SURE) and not _is_known(grid, tile, trees):
		trees = Trees.RAW
	grid.trees[place] = trees
	_send(grid, place)


func _send(grid: Grid, place: int) -> void:
	_fresh[grid.slot].erase(place)
	var home: Vector3 = _cover.position
	var corner := Vector2(grid.tiles[place]) * grid.size + Vector2(home.x, home.z)
	cook.cook(grid.slot, place, corner, grid.ranks[place], grid.trees[place])


func _choose_tile(grid: Grid, place: int) -> void:
	grid.choose(place * QUARTERS, (place + 1) * QUARTERS, grid.eyes[place / SLICE])


## Ce que les arbres pèsent sur une tuile, tant que le joueur ne s'éloigne pas de plus d'une demi-tuile.
func _trees_of(grid: Grid, tile: Vector2i) -> int:
	if grid.reeds:
		return Trees.NONE
	var away := ((Vector2(tile) + Vector2(0.5, 0.5)) * grid.size).distance_to(_walker)
	# Demi-diagonale de la tuile, et le jeu.
	var slack := grid.size * (0.7072 + 0.5)
	if away + slack < BELT.x:
		return Trees.WHOLE
	return Trees.NONE if away - slack > BELT.y else Trees.ANY


## Vrai si les cartes que le shader tient à cette image disent tout d'une tuile : son sol fin, et le couvert des arbres
## là où il pèse. Sinon la carte lirait un morceau vide, ou l'arbre d'un autre pays.
func _is_known(grid: Grid, tile: Vector2i, trees: int) -> bool:
	var low := Vector2(tile) * grid.size
	var high := low + Vector2.ONE * (grid.size - 0.01)
	var wide: float = OpenGround.SIDE[OpenGround.FINE]
	var first := Vector2i((low / wide).floor())
	var last := Vector2i((high / wide).floor())
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			# Plus loin que la fenêtre fine (un grand corps voit l'herbe à 400 m), le sol moyen est le vrai.
			if not _maps[0].has(Vector2i(x, y)) and not _maps[1].has(Vector2i(x, y)):
				return false
	if trees == Trees.NONE or _ground.woods == null:
		return true
	first = Vector2i(((low - Vector2.ONE * OpenShade.CELL) / OpenShade.SQUARE).floor())
	last = Vector2i(((high + Vector2.ONE * OpenShade.CELL) / OpenShade.SQUARE).floor())
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, y)
			if _shade_seen[OpenShade._place(key)] != key and _is_close(key):
				return false
	return true


## Un carré de couvert où les arbres peuvent peser sur l'herbe.
func _is_close(key: Vector2i) -> bool:
	var low := Vector2(key) * OpenShade.SQUARE - _walker
	return low.max(-low - Vector2.ONE * OpenShade.SQUARE).max(Vector2.ZERO).length() < BELT.y + OpenShade.CELL


## Le sol fin et les arbres qui arrivent changent ce que le tri a lu. À lire avant toute cuisson de l'image, dans la
## table même que le shader reçoit : un morceau arrivé n'y entre qu'une image plus tard.
func _follow_maps() -> void:
	var material: ShaderMaterial = _skins[0][0]
	var tables := [material.get_shader_parameter("open_fine_at"), material.get_shader_parameter("open_wide_at")]
	var corner: Variant = material.get_shader_parameter("open_corner")
	var seen := [tables, corner, _ground.anchor]
	# Rien à la toute première image : tout reste à lire.
	var old_maps := _maps
	var fresh := corner != null and seen != _maps_seen
	if fresh:
		_maps_seen = seen
		_maps = _held_chunks(tables, corner)
	var held: Array[Vector2i] = _ground.shade._held
	var old_shade := _shade_seen
	if held != _shade_seen:
		_shade_seen = held.duplicate()
	var middle := Vector2i((_walker / OpenShade.SQUARE).floor())
	# Une tuile au-delà de la fenêtre fine se regarde une à une.
	_sure = _maps[0].size() == OpenGround.KEPT[OpenGround.FINE] ** 2
	_sure = _sure and (_ground.woods == null or _ground.shade._full == middle)
	# Les listes ne se refont qu'une fois tout cela connu.
	if fresh:
		# Une place qui passe du sol moyen au fin sort d'une table et entre dans l'autre : une seule fois.
		var changed := {}
		for n in 2:
			for pair: Array in [[_maps[n], old_maps[n]], [old_maps[n], _maps[n]]]:
				for index: Vector2i in pair[0]:
					if not pair[1].has(index):
						changed[index] = true
		for index: Vector2i in changed:
			_touch_all([Rect2(Vector2(index), Vector2.ONE), OpenGround.SIDE[OpenGround.FINE], 0.0, false, []], true)
	if is_same(old_shade, _shade_seen):
		return
	for n in held.size():
		if held[n] == OpenShade.NOWHERE or (n < old_shade.size() and held[n] == old_shade[n]):
			continue
		# Le couvert se lit entre deux cases.
		var news := [Rect2(Vector2(held[n]), Vector2.ONE), OpenShade.SQUARE, OpenShade.CELL, true, _active.duplicate()]
		if _is_close(held[n]):
			_touch_all(news, true)
		else:
			_news.append(news)


## Les morceaux fins que la carte lit, puis les places de même taille, hors de la fenêtre fine, où elle lit le moyen.
func _held_chunks(tables: Array, corner: Vector4) -> Array[Dictionary]:
	var firsts: Array[Vector2i] = []
	for ring in 2:
		var at := Vector2(corner.x, corner.y) if ring == OpenGround.FINE else Vector2(corner.z, corner.w)
		firsts.append(Vector2i((at / OpenGround.SIDE[ring]).round()) + _ground.anchor * OpenGround.PER_STEP[ring])
	var out: Array[Dictionary] = [{}, {}]
	for ring in 2:
		var kept: int = OpenGround.KEPT[ring]
		for n: int in tables[ring].size():
			if tables[ring][n] < 0:
				continue
			var index := firsts[ring] + Vector2i(n % kept, n / kept)
			if ring == OpenGround.FINE:
				out[0][index] = true
				continue
			for i in OpenGround.SPLIT * OpenGround.SPLIT:
				var part := index * OpenGround.SPLIT + Vector2i(i % OpenGround.SPLIT, i / OpenGround.SPLIT)
				if not Rect2i(firsts[0], Vector2i.ONE * OpenGround.KEPT[0]).has_point(part):
					out[1][part] = true
	return out


## Une grille de plus apprend le plus ancien changement de carte. Une grille commencée depuis l'a lu en se posant.
func _spread() -> void:
	var left: Array[Grid] = _news[0][4]
	if not left.is_empty():
		var grid: Grid = left.pop_back()
		if _active.has(grid):
			_touch(grid, _news[0], false)
	if left.is_empty():
		_news.pop_front()


func _touch_all(news: Array, now: bool) -> void:
	for grid in _active:
		_touch(grid, news, now)


## Les tuiles posées sur une place du monde sont à trier de nouveau. `now` : dans l'image même, sauf celles qui ont
## encore toutes leurs touffes.
func _touch(grid: Grid, news: Array, now: bool) -> void:
	if news[3] and grid.reeds:
		return
	var cell: Rect2 = news[0]
	var from: Vector2 = cell.position * news[1] - Vector2.ONE * news[2]
	var to: Vector2 = cell.end * news[1] + Vector2.ONE * news[2]
	var half := Vector2i.ONE * (grid.side / 2)
	var low := Vector2i((from / grid.size).floor()).max(grid.at - half)
	var high := (Vector2i((to / grid.size).ceil()) - Vector2i.ONE).min(grid.at + half)
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var tile := Vector2i(x, y)
			var place := grid.place_of(tile)
			if grid.tiles[place] != tile or grid.ranks[place] == BARE:
				continue
			var trees := grid.trees[place]
			if news[3] and trees == Trees.NONE:
				continue
			if now and trees != Trees.RAW:
				_cook_tile(grid, place)
				_choose_tile(grid, place)
			else:
				_age(grid, place)


func _age(grid: Grid, place: int) -> void:
	if grid.stale[place] == 1:
		return
	grid.stale[place] = 1
	_late.append(_pack(grid, place, grid.tiles[place]))
	_late_old = true


## Gardés pour leur tour : les lire tous dans l'image de leur retour coûterait trop.
func _on_counted(slot: int, place: int, counts: PackedInt32Array) -> void:
	_fresh[slot][place] = counts


## Les comptes revenus de la carte : la place prend sa vraie quantité.
func _take(slot: int, place: int) -> void:
	var counts: PackedInt32Array = _fresh[slot][place]
	_fresh[slot].erase(place)
	var grid := _grid(slot)
	if grid == null or place >= grid.count():
		return
	var at := place * counts.size()
	for count in counts:
		grid.steps[at] = (count + RUNG - 1) / RUNG
		at += 1
	grid.known[place] = 1
	_choose_tile(grid, place)


# --- Les paquets de quarts ---


## Donne à chaque paquet un âge différent : ils tombent l'un après l'autre, jamais tous dans la même image. Un paquet
## peut se dire plus vieux qu'il n'est, jamais plus jeune.
func _stagger(grid: Grid) -> void:
	var many := grid.paths.size()
	for n in many:
		grid.paths[(grid.cursor + n) % many] = _path - grid.size * SLACK * EARLY * float(many - n) / many


## Revoit le plus ancien paquet d'une grille depuis l'œil d'aujourd'hui.
func _look(grid: Grid) -> void:
	var slice := grid.cursor
	var from := slice * SLICE
	var to := mini(from + SLICE, grid.count())
	var many := grid.paths.size()
	grid.cursor = (slice + 1) % many
	# Plusieurs paquets revus dans une image se réécartent, un pas après le précédent.
	var slack := grid.size * SLACK
	grid.paths[slice] = clampf(grid.paths[posmod(slice - 1, many)] + slack / many, _path - slack * 0.25, _path)
	grid.eyes[slice] = _eye
	grid.short = maxi(grid.short - 1, 0)
	_weigh(grid, from, to)
	grid.choose(from * QUARTERS, to * QUARTERS, _eye)


## Une tuile qui entre dans la ceinture où les arbres pèsent à moitié, ou qui en sort, change de liste.
func _weigh(grid: Grid, from: int, to: int) -> void:
	var size := grid.size
	# Les petites familles ne l'atteignent jamais.
	if grid.reeds or (_sure and grid.ring.y + size * 2.5 + 8.0 < BELT.x):
		return
	# `_trees_of`, en ligne.
	var middle := _walker / size - Vector2(0.5, 0.5)
	var near := maxf(BELT.x / size - 1.2072, 0.0)
	var far := BELT.y / size + 1.2072
	var close := (BELT.y / size + 0.7072 + SLACK) ** 2
	near *= near
	far *= far
	for place in range(from, to):
		if grid.ranks[place] == BARE:
			continue
		var before := grid.trees[place]
		var tile := grid.tiles[place]
		if tile == NEVER:
			continue
		var away := middle.distance_squared_to(tile)
		var trees := Trees.WHOLE if away < near else (Trees.NONE if away > far else Trees.ANY)
		if before == Trees.RAW:
			# Toutes ses touffes sont là, rien ne presse ; mais le joueur a pu s'éloigner du couvert qu'elle attendait.
			if grid.stale[place] == 0 and _is_known(grid, tile, trees):
				_age(grid, place)
			continue
		if trees == before:
			# Le vrai couvert est arrivé quand il ne pesait pas encore ici, et il y pèsera avant le prochain regard.
			if trees == Trees.ANY and grid.stale[place] == 1 and away < close:
				_cook_tile(grid, place)
			continue
		# De la ceinture vers un poids connu, la nouvelle liste est prise dans l'ancienne : ses comptes la couvrent
		# jusqu'au retour des siens. Dans l'autre sens, ou si la densité a changé entre-temps, non.
		if before != Trees.ANY or grid.stale[place] == 1 or grid.due > 0 or not _sure:
			_cook_tile(grid, place)
		else:
			grid.trees[place] = trees
			_send(grid, place)


# --- Une grille en remplace une autre ---


## Ce que les réglages et la taille du corps demandent à une famille : les formules de `cover.gd::_apply`.
func _want(bed: Dictionary) -> Dictionary:
	var k: float = _cover._reach * bed.stretch
	var fade: Vector4 = bed.fade * k
	if bed.name == "shade":
		fade = Vector4(-1.0, 0.0, _cover._grass_shade * 0.65, _cover._grass_shade) * k
	if bed.lead:
		fade.x = -1.0
		fade.y = 0.0
	var shown := PackedFloat32Array()
	var fulls := PackedInt32Array()
	for rank: Array in bed.lists:
		var most := int(rank[0].base * _cover._density * bed.live)
		shown.append(float(most))
		for list: Dictionary in rank:
			fulls.append(((list.picks as PackedInt32Array).bsearch(most) + RUNG - 1) / RUNG)
	# Une rangée de plus si celle qui entre se voit déjà : elle se poserait sinon tout entière dans l'image.
	var half := ceili(fade.w / bed.size)
	var spare := 1 if half * bed.size < fade.w * 1.14 + bed.size * SLACK else 0
	return {
		"on": bed.live > 0.0 and (_cover._shadows or bed.shade != _cover.Shade.ONLY),
		"side": (half + spare) * 2 + 1, "edge": half * float(bed.size), "span": fade.w, "ring": Vector2(fade.x * 0.89, fade.w * 1.14),
		"stretch": bed.stretch, "reach": fade, "band": _cover._near_band(bed), "shown": shown, "fulls": fulls
	}


## Un réglage a changé : ce qui tient dans la grille d'aujourd'hui s'y fait, le reste se construit à côté.
func _meet() -> void:
	_changed = false
	_lacking.clear()
	_pending = true
	for index in grids.size():
		var bed: Dictionary = _cover._beds[index]
		var want := _want(bed)
		_wants[index] = want
		var grid := grids[index]
		var rise := _rises[index]
		var fits := grid != null and _fits(grid, want)
		# Trop courte, trop large, ou celle d'aujourd'hui suffit de nouveau.
		if rise != null and (not want.on or fits or not _fits(rise, want)):
			_retire(rise)
			rise = null
		# Éteinte ou trop petite, la grille montrée reste telle quelle jusqu'à l'échange : vidée avant, elle laisserait nu
		# ce que la voisine ne couvre qu'à ce moment-là.
		if not want.on:
			continue
		if fits:
			_dress(grid, want)
			_widen(grid, want)
		elif rise == null:
			_lacking.append(index)
		else:
			_dress(rise, want)
			_aim(rise, want)
	_list()


func _fits(grid: Grid, want: Dictionary) -> bool:
	return grid.side >= want.side and grid.side <= want.side + SPARE


## Ombres et densité : dans la grille montrée, tuile après tuile (`_sweep`). L'ancienne liste reste montrée en attendant.
func _dress(grid: Grid, want: Dictionary) -> void:
	var cast := _cast(grid.bed)
	if cast != grid.cast:
		grid.cast = cast
		grid.due = grid.count()
	if grid.shown == want.shown:
		return
	grid.shown = want.shown
	# Une liste en chemin est comptée à l'ancienne densité : la plus longue des deux la couvre.
	for n in grid.fulls.size():
		grid.fulls[n] = maxi(grid.fulls[n], want.fulls[n])
	cook.set_shown(grid.slot, want.shown)
	grid.due = grid.count()
	grid.thin = true


## Quelques tuiles de plus apprennent le dernier réglage.
func _sweep(grid: Grid) -> void:
	for n in mini(SWEEP, grid.due):
		grid.due -= 1
		var place := grid.due
		for index in range(place * QUARTERS, (place + 1) * QUARTERS):
			if grid.nodes[index] != null and grid.nodes[index].cast_shadow != grid.cast:
				grid.nodes[index].cast_shadow = grid.cast
		if grid.thin and grid.ranks[place] != BARE and grid.tiles[place] != NEVER:
			_age(grid, place)
	grid.thin = grid.thin and grid.due > 0


## La portée change dans la même grille : d'abord assez de quarts pour l'ancienne et la nouvelle, puis l'échange.
func _widen(grid: Grid, want: Dictionary) -> void:
	var ring: Vector2 = want.ring
	if ring == grid.ring and want.span == grid.span and want.edge == grid.edge:
		return
	grid.ring = Vector2(minf(grid.ring.x, ring.x), maxf(grid.ring.y, ring.y))
	grid.span = maxf(grid.span, want.span)
	grid.edge = maxf(grid.edge, want.edge)
	grid.short = grid.paths.size()
	_sight(grid)


## La portée a changé : une tuile qui attendait hors de vue y est peut-être.
func _sight(grid: Grid) -> void:
	for key: Vector2i in _queue:
		if key.x == grid.slot:
			_queue[key][0] = _path + _beyond(grid, _queue[key][1])
			_order_old = true


func _aim(grid: Grid, want: Dictionary) -> void:
	if grid.ring != want.ring or grid.span != want.span:
		grid.ring = want.ring
		grid.span = want.span
		grid.edge = want.edge
		grid.short = grid.paths.size()
		_sight(grid)
	grid.stretch = want.stretch


func _raise(index: int, want: Dictionary) -> Grid:
	var bed: Dictionary = _cover._beds[index]
	var many := grids.size()
	var grid := Grid.new()
	var other := grids[index]
	grid.bed = bed
	grid.index = index
	grid.slot = index + many if other != null and other.slot == index else index
	grid.size = bed.size
	grid.side = want.side
	grid.reeds = bed.of == "reeds"
	grid.material = _skin(index, grid.slot / many)
	grid.holder = Node3D.new()
	grid.holder.visible = false
	_cover.add_child(grid.holder)
	var count := grid.count()
	grid.nodes.resize(count * QUARTERS)
	grid.lows.resize(count * QUARTERS)
	grid.dry.resize(count * QUARTERS)
	grid.rungs.resize(count * QUARTERS)
	grid.steps.resize(count * QUARTERS * GrassCook.CLASSES)
	grid.tiles.resize(count)
	grid.tiles.fill(NEVER)
	grid.told.resize(count)
	for bytes: PackedByteArray in [grid.known, grid.trees, grid.ranks, grid.stale]:
		bytes.resize(count)
	grid.known.fill(1)
	grid.ranks.fill(BARE)
	grid.cast = _cast(bed)
	grid.shown = want.shown
	grid.fulls = want.fulls.duplicate()
	grid.ring = want.ring
	grid.span = want.span
	grid.edge = want.edge
	grid.stretch = want.stretch
	grid.paths.resize(ceili(float(count) / SLICE))
	grid.eyes.resize(grid.paths.size())
	grid.eyes.fill(_eye)
	_stagger(grid)
	grid.at = Vector2i((_eye / grid.size).floor())
	for place in count:
		grid.todo.append(_pack(grid, place, grid.tile_at(place)))
	grid.todo.sort()
	var family := cook.open(grid.slot, bed, count * QUARTERS, want.shown)
	grid.material.set_shader_parameter("cook_atlas", family.atlas)
	grid.material.set_shader_parameter("cook_tufts", family.sheet)
	grid.material.set_shader_parameter("cook_grid", Vector3i(family.cap, family.columns, grid.side))
	grid.material.set_shader_parameter("cook_part", grid.size / SPLIT)
	_tell_grid(grid)
	return grid


## La matière d'une famille, ou sa jumelle : deux grilles n'ont pas la même portée.
func _skin(index: int, which: int) -> ShaderMaterial:
	var pair := _skins[index]
	if pair.size() <= which:
		var from: ShaderMaterial = pair[0]
		var twin: ShaderMaterial = _cover._grass(from.get_shader_parameter("reed"))
		twin.shader = from.shader
		for uniform: Dictionary in from.shader.get_shader_uniform_list():
			twin.set_shader_parameter(uniform.name, from.get_shader_parameter(uniform.name))
		pair.append(twin)
	return pair[which]


## Pose une place d'une grille en construction : elle est cachée, rien ne presse.
func _build(grid: Grid) -> void:
	var place := int(grid.todo[-1]) & 65535
	grid.todo.resize(grid.todo.size() - 1)
	if grid.tiles[place] == NEVER:
		_place(grid, place, grid.tile_at(place))


func _raise_next() -> void:
	var index: int = _lacking.pop_back()
	_rises[index] = _raise(index, _wants[index])
	_list()


## L'échange, s'il peut se faire maintenant.
func _swap() -> void:
	if not _is_built():
		_ripe = 0
		return
	var fresh := _is_fresh()
	_ripe += _beat
	if not fresh and _ripe < LATE:
		return
	_commit()
	_count(&"commit")
	if not fresh:
		_count(&"forced")


## Tout est posé, et choisi pour la portée voulue.
func _is_built() -> bool:
	if not _pending or not _lacking.is_empty():
		return false
	for index in grids.size():
		var rise := _rises[index]
		if rise != null and (not rise.todo.is_empty() or rise.short > 0):
			return false
		if rise == null and grids[index] != null and grids[index].short > 0:
			return false
	return true


## Les grilles neuves sont aussi à jour qu'une grille montrée à cette allure. Comptées, à un huitième près et aux rangées
## des quatre dernières images, dont les comptes sont en route. Et pas plus de paquets périmés que l'œil n'en périme en une
## image ou deux : `_press` les revoit dans l'image de l'échange, comme il l'aurait fait de l'ancienne.
func _is_fresh() -> bool:
	for rise in _rises:
		if rise == null:
			continue
		if rise.known.count(0) > rise.count() / 8 + ceili(_stride * 4.0 / rise.size) * rise.side * 2:
			return false
		var many := rise.paths.size()
		var slack := rise.size * SLACK
		var most := 1 + ceili(many * 1.5 * _stride / slack)
		if most < many and _path - rise.paths[(rise.cursor + most) % many] >= slack:
			return false
	return true


## L'échange, en une image pour toutes les familles : leurs relais se suivent, une seule en retard ferait un anneau
## vide ou double.
func _commit() -> void:
	_pending = false
	for index in grids.size():
		var bed: Dictionary = _cover._beds[index]
		var want := _wants[index]
		if _rises[index] != null or not want.on:
			var rise := _rises[index]
			_rises[index] = null
			if grids[index] != null:
				_retire(grids[index])
			grids[index] = rise
		var grid := grids[index]
		bed.on = grid != null
		bed.span = want.span
		bed.ring = want.ring
		if grid == null:
			bed.side = 0
			bed.nodes = [] as Array[MultiMeshInstance3D]
			continue
		grid.ring = want.ring
		grid.span = want.span
		grid.edge = want.edge
		grid.stretch = want.stretch
		grid.material.set_shader_parameter("reach", want.reach)
		grid.material.set_shader_parameter("near_grass", want.band)
		grid.holder.visible = true
		# Pour les outils qui comptent l'herbe.
		bed.material = grid.material
		bed.side = grid.side
		bed.nodes = grid.made
		bed.tiles = grid.tiles
	_list()
	_rounded_from = Vector2.INF
	if _told != "":
		var places := 0
		for grid in grids:
			places += cook.families[grid.slot].cap * grid.count() * QUARTERS if grid != null else 0
		print("GRASS-COOK: %s, grids in place, %.2f M places, %.1f MB held" % [_told, places / 1e6, cook.held / 1e6])


## Une grille s'en va : cachée tout de suite, ses nœuds rendus peu à peu.
func _retire(grid: Grid) -> void:
	grid.holder.visible = false
	cook.close_family(grid.slot)
	_fresh[grid.slot].clear()
	for list: Dictionary in [_queue, _early]:
		for key: Vector2i in list.keys():
			if key.x == grid.slot:
				list.erase(key)
	_trash.append(grid.holder)
	_trash.append_array(grid.made)
	grid.nodes = []
	grid.made = []
	for list in [grids, _rises]:
		if list[grid.index] == grid:
			list[grid.index] = null
	_list()


# --- L'origine, le brin arrondi ---


## L'origine vient de changer : `by`, ce que l'herbe a glissé dans le repère de Godot (m).
func moved(by: Vector2) -> void:
	cook.shift(by)
	for grid in _active:
		_tell_grid(grid)


## Où commence le repère de Godot dans la grille d'une famille.
func _tell_grid(grid: Grid) -> void:
	grid.material.set_shader_parameter("cook_shift", grid_shift(_cover.position, grid.size, grid.side))


## `home` : la place de l'herbe dans le repère de Godot. Des tours de plus, car le shader ne sait pas prendre le reste
## d'un nombre négatif.
static func grid_shift(home: Vector3, size: float, side: int) -> Vector2i:
	var first := Vector2i((Vector2(-home.x, -home.z) / size).round())
	return Vector2i(posmod(first.x, side), posmod(first.y, side)) + Vector2i.ONE * side * TURNS


## Le maillage arrondi aux quarts proches de l'œil : voir `open_cover.gd::_round_near`.
func _round_near() -> void:
	if not _cover._rounds or _rounded_from.distance_to(_eye) < _cover.ROUND_SLACK:
		return
	_rounded_from = _eye
	for grid in grids:
		if grid == null or not grid.bed.has("rounds"):
			continue
		var now := {}
		if grid.ring.x <= 0.0:
			var part := grid.size / SPLIT
			var wide: float = _cover.ROUNDED[grid.bed.name].y
			var reach: float = _cover.ROUND.y * wide * grid.stretch + _cover.ROUND_SLACK
			var low := Vector2i(((_eye - Vector2.ONE * reach) / grid.size).floor())
			var high := Vector2i(((_eye + Vector2.ONE * reach) / grid.size).floor())
			for y in range(low.y, high.y + 1):
				for x in range(low.x, high.x + 1):
					var place := grid.place_of(Vector2i(x, y))
					if grid.tiles[place] != Vector2i(x, y):
						continue
					for index in range(place * QUARTERS, (place + 1) * QUARTERS):
						var corner := grid.lows[index]
						if (
							grid.dry[index] == 1
							and _eye.distance_to(_eye.clamp(corner, corner + Vector2.ONE * part)) < reach
						):
							now[index] = true
		var before := grid.rounded
		grid.rounded = now
		for index: int in before:
			if not now.has(index) and grid.rungs[index] > 0:
				grid.nodes[index].multimesh = grid.bed.ladder[grid.rungs[index] - 1]
		for index: int in now:
			if not before.has(index) and grid.rungs[index] > 0:
				grid.nodes[index].multimesh = grid.bed.round_ladder[grid.rungs[index] - 1]


## Une ligne quand plus rien n'attend : la mesure peut commencer.
func say_settled() -> void:
	if laid > 0 or not is_settled():
		_calm = 0
		return
	_calm += 1
	if _calm == CALM:
		print("GRASS-SORT: settled (%s), %d ms" % [_told, Time.get_ticks_msec()])
