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
## Cercas e janelas abertas: só se cruzam de frente e com lugar dos dois lados. CERCA, mais EM_X e EM_Z conforme por onde dá.
var _cruza := PackedByteArray()
const CERCA := 4
const EM_X := 1
const EM_Z := 2
## Quanto se pode estar fora do meio da cerca ao passar por cima dela.
const FOLGA_CERCA := 0.12
## Escadas só ligam o que está nas pontas delas: bloco -> blocos vizinhos por ela. "_tem_liga" evita procurar em todos.
var _ligas := {}
var _tem_liga := PackedByteArray()

func _init(t: Mapa, quebraveis: Dictionary) -> void:
	_t = t
	_quebraveis = quebraveis
	_calcular_custos() # ao abrir o mundo, e não no meio de um passo

## Chamar quando uma porta, janela ou construção muda. Sem o bloco, refaz o mapa inteiro.
func limpar(bloco := -1) -> void:
	_guardados.clear()
	if bloco < 0:
		_custos.clear()
	elif not _custos.is_empty():
		_custos[_na_borda(bloco)] = _custo_do_bloco(bloco)
		for z in range(maxi(0, bloco / _t.largura - 1), mini(_t.fundo, bloco / _t.largura + 2)): # muda o lugar ao lado das cercas vizinhas
			for x in range(maxi(0, bloco % _t.largura - 1), mini(_t.largura, bloco % _t.largura + 2)):
				_cruza[_na_borda(z * _t.largura + x)] = _como_cruza(x, z)

func _como_cruza(x: int, z: int) -> int:
	var i := z * _t.largura + x
	if not _t.pulavel[i] or not _t.solido[i]:
		return 0
	var r := CERCA
	var d: float = Movimento.TRANSPOR.distancia / 2.0 if _t.fina[i] else 0.9
	for v: Array in [[EM_X, 1, 0], [EM_Z, 0, 1]]:
		if [-1, 1].all(func(s: int) -> bool:
				return not _t.bloco_solido(x + v[1] * s, z + v[2] * s) and not _t.degrau[i + s * (v[1] + v[2] * _t.largura)] and _t.cabe(x + 0.5 + v[1] * s * d, z + 0.5 + v[2] * s * d)):
			r |= v[0]
	return r

func _custo_do_bloco(i: int) -> int:
	return 0 if _t.degrau[i] else 1 if not _t.solido[i] else PESO_CERCA if _t.pulavel[i] else PESO_FECHADO + PESO_TABUA * _quebraveis[i].tabuas if _quebraveis.has(i) else 0

func _calcular_custos() -> void:
	var l := _t.largura + 2
	_custos.resize(l * (_t.fundo + 2))
	_custos.fill(0)
	_cruza.resize(_custos.size())
	_cruza.fill(0)
	for z in _t.fundo:
		for x in _t.largura:
			_custos[(z + 1) * l + x + 1] = _custo_do_bloco(z * _t.largura + x)
			if _t.pulavel[z * _t.largura + x]:
				_cruza[(z + 1) * l + x + 1] = _como_cruza(x, z)
	if _tem_liga.size() == _custos.size():
		return
	_tem_liga.resize(_custos.size())
	for i in _t.fundo_andar * _t.largura:
		if not _t.degrau[i]:
			continue
		var passo := _t._para(_t.degrau[i])
		var lado := 1 if absi(passo) > 1 else _t.largura
		_ligar(i, i - passo)
		if _t.degrau[i + passo] != _t.degrau[i]:
			_ligar(i, i + passo + _t.fundo_andar * _t.largura)
		if _t.degrau[i + lado] == _t.degrau[i]:
			_ligar(i, i + lado)

func _na_borda(i: int) -> int:
	return (i / _t.largura + 1) * (_t.largura + 2) + i % _t.largura + 1

func _ligar(a: int, b: int) -> void:
	for par: Array in [[a, b], [b, a]]:
		_ligas.get_or_add(_na_borda(par[0]), []).append(par[1])
		_tem_liga[_na_borda(par[0])] = 1

func _custo(x: int, z: int) -> int:
	return 0 if x < 0 or z < 0 or x >= _t.largura or z >= _t.fundo else _custos[(z + 1) * (_t.largura + 2) + x + 1]

## Centro do próximo bloco no caminho, ou null se não há passagem.
func proximo(x: float, z: float, destino_x: float, destino_z: float) -> Rumo:
	if _custos.is_empty():
		_calcular_custos()
	var l := _t.largura + 2
	var fim := _t.bloco_livre(destino_x, destino_z)
	var campo := _campo(fim)
	var b := _t.bloco_livre(x, z)
	var melhor := campo[(b.y + 1) * l + b.x + 1]
	var r: Rumo = null
	var aqui := (b.y + 1) * l + b.x + 1
	if _tem_liga[aqui]:
		for n: int in _ligas[aqui]:
			if campo[_na_borda(n)] >= melhor:
				continue
			melhor = campo[_na_borda(n)]
			r = Rumo.new()
			r.x = n % _t.largura + 0.5
			r.z = n / _t.largura + 0.5 + (_t.andar(b.y) - _t.andar(n / _t.largura)) * _t.fundo_andar
			# Antes de entrar, fica de frente para ela.
			if not _t.degrau[b.y * _t.largura + b.x]:
				if b.x + 0.5 == r.x and absf(x - r.x) > 0.15: r.z = z
				elif b.y + 0.5 == r.z and absf(z - r.z) > 0.15: r.x = x
		if _t.degrau[b.y * _t.largura + b.x]:
			return r
	for j in range(-1, 2):
		for i in range(-1, 2):
			var c := b.x + i
			var d := b.y + j
			if (not i and not j) or not _custo(c, d):
				continue
			var solido := _t.bloco_solido(c, d)
			if i and j and (solido or not _custo(c, b.y) or not _custo(b.x, d) or _t.bloco_solido(c, b.y) or _t.bloco_solido(b.x, d)):
				continue
			var n := (d + 1) * l + c + 1
			var cerca := _cruza[n]
			var v := campo[n]
			if cerca: # vale o que há do outro lado
				if not cerca & (EM_X if i else EM_Z):
					continue
				v = campo[n + j * l + i] + PESO_CERCA
			if v < melhor:
				melhor = v
				r = Rumo.new()
				r.x = c + 0.5
				r.z = d + 0.5
				r.obstaculo = d * _t.largura + c if solido else -1
				# Antes de passar por cima, fica diante do meio dela.
				if cerca and absf(z - r.z if i else x - r.x) > FOLGA_CERCA:
					r.obstaculo = -1
					if i: r.x = x if _t.cabe(x, r.z) else b.x + 0.5
					else: r.z = z if _t.cabe(r.x, z) else b.y + 0.5
	if not r and b == fim: # já está no bloco, mas uma quina atrapalha a linha reta: vai para o meio dele
		r = Rumo.new()
		r.x = b.x + 0.5
		r.z = b.y + 0.5
	return r

## Tudo a que se chega a partir de um bloco, passando por portas, cercas e escadas: 1 por bloco, com a borda (ver "_na_borda").
func alcancaveis(de: Vector2i) -> PackedByteArray:
	if _custos.is_empty():
		_calcular_custos()
	var l := _t.largura + 2
	var visto := PackedByteArray()
	visto.resize(_custos.size())
	var fila := PackedInt32Array([_na_borda(de.y * _t.largura + de.x)])
	visto[fila[0]] = 1
	while fila:
		var i := fila[-1]
		fila.resize(fila.size() - 1)
		for s: int in ([1, -1, l, -l] if _custos[i] else []):
			var n := i + s
			if _cruza[n]:
				if not _cruza[n] & (EM_X if absi(s) == 1 else EM_Z):
					continue
				n += s
			if _custos[n] and not visto[n]:
				visto[n] = 1
				fila.append(n)
		if _tem_liga[i]:
			for b: int in _ligas[i]:
				if not visto[_na_borda(b)]:
					visto[_na_borda(b)] = 1
					fila.append(_na_borda(b))
	return visto

func _campo(fim: Vector2i) -> PackedInt32Array:
	var l := _t.largura + 2
	var chave := (fim.y + 1) * l + fim.x + 1
	if _guardados.has(chave):
		return _guardados[chave]
	var d := PackedInt32Array()
	d.resize(_custos.size())
	d.fill(LONGE)
	var filas: Array[PackedInt32Array] = []
	filas.resize(ALCANCE + PESO_MAXIMO + PESO_CERCA + 1)
	d[chave] = 0
	filas[0].append(chave)
	var vizinhos: Array[int] = [1, -1, l, -l]
	var custos := _custos # variável local: bem mais rápida neste laço
	var tem_liga := _tem_liga
	var cruza := _cruza
	for k in ALCANCE:
		for i in filas[k]:
			if d[i] != k:
				continue
			var liga := tem_liga[i]
			var c := custos[i]
			var v := k + maxi(1, c)
			if c or not liga: # da escada só se sai pelas pontas
				for s in vizinhos:
					var n := i + s
					if not custos[n] or v >= d[n]:
						continue
					if cruza[n]: # a cerca liga os dois blocos que ela separa
						if not cruza[n] & (EM_X if absi(s) == 1 else EM_Z):
							continue
						n += s
						if v + PESO_CERCA < d[n]:
							d[n] = v + PESO_CERCA
							filas[v + PESO_CERCA].append(n)
						continue
					d[n] = v
					filas[v].append(n)
			if liga:
				for b: int in _ligas[i]:
					var n := _na_borda(b)
					if v < d[n]:
						d[n] = v
						filas[v].append(n)
	_guardados[chave] = d
	if _guardados.size() > GUARDADOS:
		_guardados.erase(_guardados.keys()[0])
	return d
