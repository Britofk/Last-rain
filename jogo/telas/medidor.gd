class_name Medidor
extends Control
## Arco em volta do ponteiro com a força da corda, ou a firmeza da mira, e até onde o tiro chega.

const RAIO := 34.0
const DE := deg_to_rad(130)
const ATE := deg_to_rad(410)

var _forca := 0.0
var _cor := Color.WHITE
var _puxa := true
var _treme := 0.0
var _nome := Estilo.sombra(Estilo.texto("", 17, Estilo.PAPEL, "600"))
var _metros := Estilo.sombra(Estilo.texto("", 14, Estilo.PAPEL, "600"))

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for l: Label in [_nome, _metros]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = 160
		add_child(l)
	_nome.position = Vector2(-80, RAIO + 4)
	_metros.position = Vector2(-80, RAIO + 26)
	hide()

## "cansado": o braço treme e a corda não passa da metade.
func mostrar(ponto: Vector2, arco: bool, forca: float, metros: float, cansado: bool) -> void:
	position = ponto
	_forca = forca
	_puxa = arco
	_cor = Color("#8fb7c9").lerp(Color("#f0c64a"), forca * 2) if forca < 0.5 else Color("#f0c64a").lerp(Color("#a6e07a"), forca * 2 - 1)
	_treme = 1.5 if cansado else 0.0
	_nome.text = "%s %d%%" % ["Força" if arco else "Firmeza", roundi(forca * 100)]
	_metros.text = "sem fôlego · %d m" % roundi(metros) if cansado else "%d m" % roundi(metros)
	show()
	queue_redraw()

func _draw() -> void:
	var c := Vector2(randf_range(-_treme, _treme), randf_range(-_treme, _treme))
	draw_arc(c, RAIO, DE, ATE, 48, Color(Estilo.NOITE, 0.75), 11, true)
	if _forca > 0.01:
		draw_arc(c, RAIO, DE, lerpf(DE, ATE, _forca), 48, _cor, 7, true)
	for i in range(1, 4): # um quarto, metade, três quartos
		var ao := Vector2.from_angle(lerpf(DE, ATE, i / 4.0))
		draw_line(c + ao * (RAIO - 5), c + ao * (RAIO + 5), Color(Estilo.NOITE, 0.8), 2, true)
	if _puxa: # força mínima para a flecha sair
		var ao := Vector2.from_angle(lerpf(DE, ATE, Tiro.MINIMO))
		draw_line(c + ao * (RAIO + 6), c + ao * (RAIO + 11), Estilo.PAPEL, 2, true)
	draw_circle(c, 2.5, _cor)
	if _forca >= 0.995:
		draw_arc(c, RAIO + 8, DE, ATE, 48, Color(_cor, 0.6), 2, true)
