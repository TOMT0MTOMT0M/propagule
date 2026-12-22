extends Control
## Planche de comparaison des polices : `-- --fonts=<paire>` pour une paire, `-- --sheet`
## pour toutes ensemble. Capturer avec `scripts/shot.gd`.

const Fonts := preload("res://ui/fonts.gd")
const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const BACKDROP := "../out/essaim/jeu/1-debut.png"
const SHADE := Color(0.02, 0.05, 0.06, 0.62)
const ACCENTS := "Éè Êê Ëë Àà Ââ Çç Îî Ïï Ôô Ùù Ûû Üü Œœ Ææ"
const SENTENCE := "« L’œuf brûlé, là-bas, renaît – ôtée l’âme, où êtes-vous ? »"
const PARAGRAPH := (
	"Ta lignée continue : elle reprend le dernier palier transmis.\n"
	+ "Énergie basse, panse pleine ; 1 111 bouchées et 8 080 µm."
)
const GUIDE := "Mange, grandis, évite plus large que toi"


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	_backdrop()
	if "--sheet" not in OS.get_cmdline_user_args():
		_veil()
	if "--sheet" in OS.get_cmdline_user_args():
		_sheet()
	else:
		_single(Fonts.pair())


## La moitié droite en nuit : posé avant tout verre, pour entrer dans sa copie d'écran.
func _veil() -> void:
	var veil := ColorRect.new()
	veil.color = Color(SHADE, 0.82)
	veil.position = Vector2(960.0, 0.0)
	veil.size = Vector2(960.0, 1080.0)
	add_child(veil)


func _backdrop() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(BACKDROP)
	if not FileAccess.file_exists(path):
		var flat := ColorRect.new()
		flat.color = Color(0.45, 0.52, 0.46)
		flat.set_anchors_preset(PRESET_FULL_RECT)
		add_child(flat)
		return
	var picture := TextureRect.new()
	picture.texture = ImageTexture.create_from_image(Image.load_from_file(path))
	add_child(picture)


func _single(of: StringName) -> void:
	for night in [false, true]:
		var left := 40.0 + (940.0 if night else 0.0)
		var ink := Membrane.INK
		var panel := _glass(Rect2(left, 40.0, 900.0, 1000.0))
		var names: Dictionary = Fonts.PAIRS[of]
		var head := (
			"%s  +  %s"
			% [names["title"].get_file().get_basename(), names["body"].get_file().get_basename()]
		)
		_word(panel, head, of, &"Small", 19, ink, Vector2(0, 30))
		_word(panel, "PROPAGULE", of, &"ScreenTitle", 92, ink, Vector2(0, 70))
		_word(panel, "Absorbée", of, &"ScreenTitle", 60, ink, Vector2(0, 200))
		_word(panel, "Palier VI   I II III IV V", of, &"CardTitle", 36, ink, Vector2(0, 300))
		_word(panel, "Battants", of, &"CardTitle", 34, ink, Vector2(0, 385))
		_word(panel, "Poussée +43 %", of, &"Value", 25, ink, Vector2(0, 438))
		_word(panel, "Masse +11 %, entretien +6 %", of, &"Detail", 20, ink, Vector2(0, 478))
		_word(panel, GUIDE, of, &"Body", 22, ink, Vector2(0, 545))
		_word(panel, "Répit de naissance  7 s   Série  27", of, &"Body", 21, ink, Vector2(0, 590))
		_word(panel, PARAGRAPH, of, &"Body", 18, ink, Vector2(0, 650))
		_word(panel, PARAGRAPH, of, &"Small", 16, ink, Vector2(0, 720))
		_word(panel, ACCENTS, of, &"Body", 24, ink, Vector2(0, 800))
		_word(panel, SENTENCE, of, &"Body", 22, ink, Vector2(0, 845))
		_word(panel, "Élève, Œil, Âge : Ça reprend !", of, &"CardTitle", 34, ink, Vector2(0, 900))


func _sheet() -> void:
	var keys: Array = Fonts.PAIRS.keys()
	for i in keys.size():
		var of: StringName = keys[i]
		var tall := 1040.0 / ceilf(keys.size() / 2.0)
		var area := Rect2(30.0 + 940.0 * (i % 2), 20.0 + tall * (i / 2), 920.0, tall - 14.0)
		var panel := _glass(area)
		var ink := Membrane.INK
		_word(panel, "PROPAGULE · VI", of, &"ScreenTitle", 58, ink, Vector2(0, 18))
		_word(panel, "%s : Battants, Poussée +43 %%" % of, of, &"Value", 24, ink, Vector2(0, 112))
		_word(panel, "Masse +11 %, entretien +6 %", of, &"Detail", 20, ink, Vector2(0, 152))
		_word(panel, GUIDE, of, &"Body", 21, ink, Vector2(0, 192))
		_word(panel, SENTENCE, of, &"Body", 18, ink, Vector2(0, 232))
		_word(panel, "Absorbée, Élève, Œil", of, &"CardTitle", 30, ink, Vector2(0, 270))


func _glass(area: Rect2) -> Control:
	var panel := Control.new()
	panel.position = area.position
	panel.size = area.size
	var body := GlassBody.new()
	add_child(body)
	body.tune({"milk": 0.62})
	add_child(panel)
	body.follow(panel, 40.0, 7.0)
	var ink := Membrane.make_material(Membrane.INK_SHADER)
	body.share_ink(ink)
	panel.set_meta(&"ink", ink)
	return panel


func _word(
	on: Control, words: String, of: StringName, role: StringName, tall: int, ink: Color, at: Vector2
) -> void:
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font", Fonts.make(of, role))
	label.add_theme_font_size_override("font_size", tall)
	label.add_theme_color_override("font_color", ink)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.material = on.get_meta(&"ink")
	label.position = at
	label.size = Vector2(on.size.x, 0.0)
	on.add_child(label)
