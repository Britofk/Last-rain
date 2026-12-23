class_name Caminhos
extends RefCounted
## Mapas de distância até um bloco. Todos os Ocos que vão ao mesmo lugar usam o mesmo mapa,
## então 30 perseguidores custam uma única busca.

const LONGE := 0xffff
const ALCANCE := 70
const GUARDADOS := 24
## Peso de passar por cima de uma cerca e de arrombar uma porta: só vale quando a volta é longa.
const PESO_CERCA := 7
const PESO_FECHADO := 12
## Cada tábua pesa a mais: o bando procura a entrada mais fraca.
const PESO_TABUA := 4
const PESO_MAXIMO := PESO_FECHADO + PESO_TABUA * 4

class Rumo:
	var x: float
	var z: float
	## Bloco a transpor ou derrubar, ou -1.
	var obstaculo := -1

var _t: Mapa
## Blocos de portas e janelas, que se pode derrubar.
var _quebraveis: Dictionary
var _guardados := {}
## Custo de entrar em cada bloco; 0 é intransponível. Tem uma borda de um bloco em volta do mapa.
var _custos := PackedByteArray()

func _init(t: Mapa, quebraveis: Dictionary) -> void:
	_t = t
	_quebraveis = quebraveis

## Chamar quando uma porta, janela ou construção muda. Sem o bloco, refaz o mapa inteiro.
func limpar(bloco := -1) -> void:
	_guardados.clear()
	if bloco < 0:
		_custos.clear()
	elif not _custos.is_empty():
		_custos[(bloco / _t.largura + 1) * (_t.largura + 2) + bloco % _t.largura + 1] = _custo_do_bloco(bloco)

func _custo_do_bloco(i: int) -> int:
	return 1 if not _t.solido[i] else PESO_CERCA if _t.pulavel[i] else PESO_FECHADO + PESO_TABUA * _quebraveis[i].tabuas if _quebraveis.has(i) else 0

func _calcular_custos() -> void:
	var l := _t.largura + 2
	_custos.resize(l * (_t.fundo + 2))
	_custos.fill(0)
	for z in _t.fundo:
		for x in _t.largura:
			_custos[(z + 1) * l + x + 1] = _custo_do_bloco(z * _t.largura + x)

func _custo(x: int, z: int) -> int:
	return 0 if x < 0 or z < 0 or x >= _t.largura or z >= _t.fundo else _custos[(z + 1) * (_t.largura + 2) + x + 1]

## Centro do próximo bloco no caminho, ou null se não há passagem.
func proximo(x: float, z: float, destino_x: float, destino_z: float) -> Rumo:
	if _custos.is_empty():
		_calcular_custos()
	var l := _t.largura + 2
	var campo := _campo(_t.bloco_livre(destino_x, destino_z))
	var b := _t.bloco_livre(x, z)
	var melhor := campo[(b.y + 1) * l + b.x + 1]
	var r: Rumo = null
	for j in range(-1, 2):
		for i in range(-1, 2):
			var c := b.x + i
			var d := b.y + j
			if (not i and not j) or not _custo(c, d):
				continue
			var solido := _t.bloco_solido(c, d)
			if i and j and (solido or _t.bloco_solido(c, b.y) or _t.bloco_solido(b.x, d)):
				continue
			var v := campo[(d + 1) * l + c + 1]
			if v < melhor:
				melhor = v
				r = Rumo.new()
				r.x = c + 0.5
				r.z = d + 0.5
				r.obstaculo = d * _t.largura + c if solido else -1
	return r

func _campo(fim: Vector2i) -> PackedInt32Array:
	var l := _t.largura + 2
	var chave := (fim.y + 1) * l + fim.x + 1
	if _guardados.has(chave):
		return _guardados[chave]
	var d := PackedInt32Array()
	d.resize(_custos.size())
	d.fill(LONGE)
	var filas: Array[PackedInt32Array] = []
	filas.resize(ALCANCE + PESO_MAXIMO + 1)
	d[chave] = 0
	filas[0].append(chave)
	var vizinhos: Array[int] = [1, -1, l, -l]
	for k in ALCANCE:
		for i in filas[k]:
			if d[i] != k:
				continue
			var v := k + maxi(1, _custos[i])
			for s in vizinhos:
				var n := i + s
				if _custos[n] and v < d[n]:
					d[n] = v
					filas[v].append(n)
	_guardados[chave] = d
	if _guardados.size() > GUARDADOS:
		_guardados.erase(_guardados.keys()[0])
	return d
