extends RefCounted
## İstaka kaplamaları. Kimlikler kalıcı tercihtir; renk/malzeme hiçbir oyun hesabına girmez.
const DEFAULT := "maple"
const IDS := ["maple", "carbon", "pearl"]
const LABELS := {"maple": "Akçaağaç", "carbon": "Karbon", "pearl": "Sedef"}
const PARTS := {"Shaft": "shaft", "Butt": "butt", "Wrap": "wrap", "JointCollar": "joint",
	"RingA": "ring", "RingB": "ring", "RingC": "ring", "Inlay": "inlay"}
const PALETTES := {
	"maple": {"shaft": Color("dcc395"), "butt": Color("512b1c"), "wrap": Color("302727"),
		"joint": Color("b6b2a9"), "ring": Color("d4ad65"), "inlay": Color("eee3c9")},
	"carbon": {"shaft": Color("546074"), "butt": Color("263143"), "wrap": Color("294b58"),
		"joint": Color("b0c4d2"), "ring": Color("62d9e1"), "inlay": Color("a8eff2")},
	"pearl": {"shaft": Color("f2eadc"), "butt": Color("33538a"), "wrap": Color("bdc5da"),
		"joint": Color("ae6948"), "ring": Color("efad75"), "inlay": Color("faf0e4")}
}


static func normalize(value: Variant) -> String:
	return str(value) if (value is String or value is StringName) and str(value) in IDS else DEFAULT


static func next_id(current: String) -> String:
	return IDS[(IDS.find(normalize(current)) + 1) % IDS.size()]


## Neşter inceliğinde tebeşir, açık yüksük, uzun şaft ve belirgin iki sap halkası.
## Önizleme/fallback parçaları aynı paletten; modelin uzunluğu ve temas noktası aynıdır.
static func profile(id: String) -> Array:
	var p: Dictionary = PALETTES[normalize(id)]
	return [[0.0, 0.008, Color("5684bd")], [0.008, 0.03, Color("eae1d7")],
		[0.03, 0.50, p["shaft"]], [0.50, 0.511, p["joint"]], [0.511, 0.58, p["butt"]],
		[0.58, 0.593, p["ring"]], [0.593, 0.753, p["wrap"]], [0.753, 0.768, p["ring"]],
		[0.768, 0.965, p["butt"]], [0.965, 0.985, p["ring"]], [0.985, 1.0, Color("292930")]]


static func draw_sample(o: Node2D, r: Rect2, id: String) -> void:
	var c := r.get_center().y
	var w := r.size.x
	for seg in profile(id):
		var a: float = seg[0]
		var b: float = seg[1]
		var h0 := lerpf(1.35, 3.65, a)
		var h1 := lerpf(1.35, 3.65, b)
		var x0 := r.position.x + a * w
		var x1 := r.position.x + b * w
		o.draw_colored_polygon(PackedVector2Array([Vector2(x0, c - h0), Vector2(x1, c - h1),
			Vector2(x1, c + h1), Vector2(x0, c + h0)]), seg[2])
	o.draw_line(Vector2(r.position.x + 3, c - 0.6), Vector2(r.end.x - 4, c - 1.8), Color(1, 1, 1, 0.35), 0.8, true)
