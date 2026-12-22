extends RefCounted
## Couches de détail selon la TAILLE de la créature. Une couche hors de sa plage n'est plus créée ni
## dessinée ni calculée ; dans les bords de la plage, elle s'éclaircit au lieu de disparaître d'un coup.
##
## Échelle 0 = 6 cm de long, 0,47 = 72 cm, 1 = 12 m (progression géométrique).

const SMALL := 0.06
const GIANT := 12.0
const REFERENCE := 0.72
const EDGE := 0.08

## Plage d'existence de chaque couche sur l'échelle.
const RANGES := {
	"grain": Vector2(-1.0, 0.54),
	"micro": Vector2(-1.0, 0.36),
	"near": Vector2(-1.0, 0.76),
	"carpet": Vector2(-1.0, 0.72),
	"shade": Vector2(-1.0, 0.72),
	"mid": Vector2(-1.0, 0.96),
	"prints": Vector2(-1.0, 0.98),
	"litter": Vector2(-1.0, 0.70),
	"twigs": Vector2(-1.0, 0.74),
	"pebbles": Vector2(-1.0, 0.82),
	"drift": Vector2(-1.0, 0.72),
	"fauna": Vector2(-1.0, 0.56),
	"sweep": Vector2(0.18, 2.0),
	"canopy": Vector2(0.35, 2.0),
	"relief": Vector2(0.22, 2.0),
}

var scale := 0.47
## Longueur de la créature, en mètres.
var length := REFERENCE
## Rapport à la doublure de référence (72 cm).
var ratio := 1.0
## Facteur appliqué aux distances de relais de la végétation.
var stretch := 1.0


func set_scale(value: float) -> void:
	scale = clampf(value, 0.0, 1.0)
	length = SMALL * pow(GIANT / SMALL, scale)
	ratio = length / REFERENCE
	stretch = clampf(pow(ratio, 0.45), 0.55, 1.9)


func has(layer: String) -> bool:
	return RANGES.has(layer)


## 0 : la couche n'existe pas ; 1 : pleine ; entre les deux : fondu.
func weight(layer: String) -> float:
	var span: Vector2 = RANGES[layer]
	return smoothstep(span.x, span.x + EDGE, scale) * (1.0 - smoothstep(span.y - EDGE, span.y, scale))


func alive(layer: String) -> bool:
	return weight(layer) > 0.0


func names() -> PackedStringArray:
	var out := PackedStringArray()
	for layer: String in RANGES:
		if alive(layer):
			out.append(layer)
	return out
