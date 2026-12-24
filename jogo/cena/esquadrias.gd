class_name Esquadrias
extends Node3D
## Portas e janelas: a parte que se mexe. O batente fica na parede (ver casas.gd). As do andar de cima ficam no nó dele.

const VIDRO := Color("#a9cdd2")
const BAIXO := 0.8
const ALTO := 2.0
const MEIO := 0.44

class Peca:
	var o: Movel
	var no: Node3D
	var folha: MeshInstance3D
	var tabuas: MeshInstance3D
	var pregadas := 0
	var estado := -1
	var alvo := 0.0
	var tremor := 0.0
	var caindo := false

## Bloco -> Peca.
var pecas := {}
var _mapa: Mapa
## Só as que ainda se mexem precisam de conta a cada quadro.
var _mexendo := {}

func montar(mapa: Mapa, objetos: Dictionary[String, ArrayMesh], casas: Casas) -> void:
	_mapa = mapa
	var madeira := Materiais.obter({ alta = true, casa = true, folha = true })
	var vidro := Materiais.obter({ alta = true, casa = true, opacidade = 0.42 })
	var folha := Geo.de_malha(objetos.porta_folha)
	for o in Movel.listar(mapa):
		var p := Peca.new()
		p.o = o
		p.no = Node3D.new()
		p.no.position = Vector3(o.x + 0.5, 0, o.z + 0.5)
		p.no.rotation.y = 0.0 if o.em_x else -PI / 2
		p.folha = MeshInstance3D.new()
		p.no.add_child(p.folha)
		p.tabuas = MeshInstance3D.new()
		p.tabuas.material_override = Materiais.obter({ textura = "madeira", por_metro = 0.9, alta = true, casa = true })
		p.no.add_child(p.tabuas)
		var em_cima := casas.andar_em(o.x, o.z)
		(em_cima if em_cima else self).add_child(p.no)
		if o.tipo == "porta":
			var g := Geo.new().juntar(folha)
			for casa in mapa.zonas:
				if casa.tipo == "interior" and Mapa.dentro_da_zona(casa, o.x, o.z) and (o.x == casa.x or o.z == casa.z or o.x == casa.x + casa.largura - 1 or o.z == casa.z + casa.fundo - 1):
					_tingir(g, Color(str(casa.props.get("porta", "#8e3b32"))))
			p.folha.mesh = _marcada(g, o)
			p.folha.material_override = madeira
			p.folha.position.x = -0.46
		else:
			p.folha.material_override = vidro
			p.folha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pecas[o.bloco] = p
		mudar(o.bloco, 0, true)

func _marcada(g: Geo, o: Movel) -> ArrayMesh:
	return g.marcar(o.x + 0.5, _mapa.no_mundo(o.x, o.z + 0.5).z, 0 if o.em_x else 1).malha()

func obter(bloco: int) -> Movel:
	return pecas[bloco].o if pecas.has(bloco) else null

func mudar(bloco: int, estado: int, ja := false) -> void:
	var p: Peca = pecas.get(bloco)
	if not p or p.estado == estado:
		return
	p.estado = estado
	if p.o.tipo == "janela":
		p.folha.mesh = _marcada(_vidraca(estado, bloco), p.o)
		return
	p.alvo = -1.75 if estado == Regras.PORTA.aberta else 0.0
	p.caindo = estado == Regras.PORTA.arrombada
	if ja:
		p.folha.rotation.y = p.alvo
	else:
		_mexendo[bloco] = p
	if not p.caindo:
		p.folha.rotation.x = 0
		p.folha.position = Vector3(-0.46, 0, 0)

## Mostra "n" tábuas atravessadas, dos dois lados do vão.
func pregar(bloco: int, n: int) -> void:
	var p: Peca = pecas.get(bloco)
	if not p or p.pregadas == n:
		return
	p.pregadas = n
	var g := Geo.new()
	var alturas: Array = [1.12, 1.68, 1.4, 1.93] if p.o.tipo == "janela" else [1.05, 1.6, 0.5, 1.95]
	for i in n:
		var torto := sin(bloco * 1.7 + i * 2.9) * 0.09
		var tom := Color("#c39a68").darkened(0.12 * fposmod(sin(bloco * 3.1 + i) * 43.7, 1.0))
		for lado: float in [-1, 1]:
			var giro := Basis(Vector3.BACK, torto * lado)
			g.bloco(1.16, 0.19, 0.045, 0, alturas[i], lado * 0.14, tom, giro)
			for ponta: float in [-0.5, 0.5]: # cabeças dos pregos
				var onde := giro * Vector3(ponta, 0, 0)
				g.bloco(0.035, 0.035, 0.02, onde.x, alturas[i] + onde.y, lado * 0.17, Color("#4b4f52"))
	p.tabuas.mesh = _marcada(g, p.o) if n else null

## Pancada: treme por um instante.
func bater(bloco: int) -> void:
	if pecas.has(bloco):
		pecas[bloco].tremor = 1.0
		_mexendo[bloco] = pecas[bloco]

func animar(dt: float) -> void:
	for bloco: int in _mexendo.keys():
		var p: Peca = _mexendo[bloco]
		if p.o.tipo == "porta":
			p.folha.rotation.y += (p.alvo - p.folha.rotation.y) * (1 - exp(-11 * dt))
			if p.caindo and p.folha.rotation.x < 1.52:
				p.folha.rotation.x = minf(1.52, p.folha.rotation.x + dt * 5)
				p.folha.position.y = 0.06
		if p.tremor > 0:
			p.tremor = maxf(0, p.tremor - dt * 4)
			var s := sin(p.tremor * 34) * 0.035 * p.tremor
			p.no.position = Vector3(p.o.x + 0.5 + (0.0 if p.o.em_x else s), 0, p.o.z + 0.5 + (s if p.o.em_x else 0.0))
		if p.tremor <= 0 and absf(p.alvo - p.folha.rotation.y) < 0.001 and (not p.caindo or p.folha.rotation.x >= 1.52):
			_mexendo.erase(bloco)

## Troca a cor da madeira pela da casa, sem mexer no metal da maçaneta.
static func _tingir(g: Geo, cor: Color) -> void:
	var c := cor.srgb_to_linear()
	for i in g.c.size():
		var a := g.c[i].srgb_to_linear()
		if a.r > a.b * 1.3:
			var luz := 0.75 + a.r * 0.5
			g.c[i] = Color(c.r * luz, c.g * luz, c.b * luz).linear_to_srgb()

static func _vidraca(estado: int, semente: int) -> Geo:
	var g := Geo.new()
	if estado == Regras.JANELA.fechada:
		return g.bloco(2 * MEIO, ALTO - BAIXO, 0.02, 0, (ALTO + BAIXO) / 2, 0, VIDRO)
	if estado == Regras.JANELA.aberta: # a folha de baixo sobe e fica atrás da de cima
		return g.bloco(2 * MEIO, 0.5, 0.02, 0, ALTO - 0.25, -0.02, VIDRO).bloco(2 * MEIO, 0.5, 0.02, 0, ALTO - 0.25, 0.03, VIDRO)
	if estado == Regras.JANELA.quebrada: # cacos presos em volta da moldura
		var sorte := func(n: int) -> float: return fposmod(sin(semente * 12.9 + n * 78.2) * 43758.5, 1.0)
		var volta := 2 * (2 * MEIO + ALTO - BAIXO)
		for i in 15:
			if sorte.call(i) < 0.15:
				continue
			var a := _borda(i * volta / 15)
			var b := _borda(fposmod((i + 1) * volta / 15, volta))
			var alto: float = 0.12 + sorte.call(i + 40) * 0.26
			g.tri([a[0], b[0], (a[0] + b[0]) / 2 + a[1] * alto], [0, 1, 2], Color("#d3e8ea"))
	return g

## Ponto da moldura a "s" metros do canto e a direção para dentro.
static func _borda(s: float) -> Array[Vector3]:
	var l := ALTO - BAIXO
	if s < 2 * MEIO: return [Vector3(-MEIO + s, BAIXO, 0), Vector3.UP]
	s -= 2 * MEIO
	if s < l: return [Vector3(MEIO, BAIXO + s, 0), Vector3.LEFT]
	s -= l
	if s < 2 * MEIO: return [Vector3(MEIO - s, ALTO, 0), Vector3.DOWN]
	return [Vector3(-MEIO, ALTO - (s - 2 * MEIO), 0), Vector3.RIGHT]
