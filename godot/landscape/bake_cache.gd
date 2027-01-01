extends RefCounted
## Produits déterministes du paysage gardés sur disque (`DiskCache`) : terrain et niveaux de détail
## des rochers. `--cache-check` recalcule aussi, compare octet à octet et écrit `CACHE: SAME/DIFF`.

## À augmenter quand le calcul change sans que la clé le voie.
const VERSION := 1


static func checking() -> bool:
	return OS.get_cmdline_user_args().has("--cache-check")


## `compute` rend une valeur sans objets (tableaux) ; elle est rendue telle quelle, calculée ou relue.
static func value(
	subject: String, parts: Array, site: String, label: String, compute: Callable
) -> Variant:
	var engine: String = Engine.get_version_info().hash
	var path := DiskCache.key(subject, parts + [engine], VERSION, site)
	var start := Time.get_ticks_usec()
	var kept: Variant = DiskCache.load_var(path)
	var read := (Time.get_ticks_usec() - start) / 1000.0
	if typeof(kept) != TYPE_NIL and not checking():
		print("CACHE: HIT %s, read in %.1f ms" % [label, read])
		return kept
	start = Time.get_ticks_usec()
	var fresh: Variant = compute.call()
	var spent := (Time.get_ticks_usec() - start) / 1000.0
	if not checking():
		print("CACHE: MISS %s, computed in %.1f ms" % [label, spent])
		DiskCache.store_var(path, fresh)
		return fresh
	if typeof(kept) == TYPE_NIL:
		# Rien à relire d'un passage précédent : seul l'aller-retour du disque est éprouvé.
		DiskCache.store_var(path, fresh)
		kept = DiskCache.load_var(path)
		label += " (round trip)"
	var same := typeof(kept) != TYPE_NIL and var_to_bytes(kept) == var_to_bytes(fresh)
	print(
		(
			"CACHE: %s %s, read %.1f ms, computed %.1f ms"
			% ["SAME" if same else "DIFF", label, read, spent]
		)
	)
	return fresh


static func digest(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA1)
	if not bytes.is_empty():
		context.update(bytes)
	return context.finish().hex_encode()
