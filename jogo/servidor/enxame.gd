class_name Enxame
extends RefCounted
## Todos os Ocos de um mundo. Decide tudo no servidor; não conhece rede nem telas.

const TPS := Regras.TPS
const VISAO := { alcance = 9.0, meia_abertura = 1.05, colado = 1.5 }
## Quem acabou de ser visto entrando na moita ou se abaixando continua sendo visto por este tempo.
const ATENTO := 1.5 * TPS
const MEMORIA := 9 * TPS
const CORPO_NO_CHAO := 10 * TPS
const REPOSICAO := 90 * TPS
const ESPACO := 0.6

## O que o enxame precisa saber de um jogador.
class Presa:
	var id := ""
	var x := 0.0
	var z := 0.0
	var y := 0.0
	## Raio em que se ouve, em metros.
	var barulho := 0.0
	## Fração do alcance da visão (ver Regras.VISIVEL).
	var visivel := 1.0
	## Esquivando: a mordida passa no vazio.
	var livre := false
	## Com luz acesa ou embaixo de uma: a noite não esconde.
	var iluminada := false

class Mente:
	var id: String
	var corpo: Estado.Oco
	var def: Dictionary
	var vida: float
	var alvo := ""
	## Vector2.INF quando não há.
	var destino := Vector2.INF
	var passeio := Vector2.INF
	var lembra_ate := 0.0
	var decide_em := 0.0
	var morde_em := 0.0
	var pode_morder := 0.0
	var parado_ate := 0.0
	var pode_gritar := 0.0
	var some_em := 0.0
	var repoe := false
	# Cada Oco enxerga e ouve um pouco diferente.
	var olhos := 1.0
	var ouvidos := 1.0
	var viu_em := -1e9
	var derrubado_ate := 0.0
	var caido_ate := 0.0
	var buscas := 0
	var travessia: Movimento.Travessia = null
	var hesita := 0.0
	var pode_bater := 0.0
	## Empurrado: voa nesta direção até este tique.
	var voo := Vector2.ZERO
	var voo_ate := 0.0

var mentes := {}
# Ligações com o mundo. São funções soltas para o enxame poder ser testado sozinho.
var criar: Callable ## (id) -> Estado.Oco
var remover: Callable ## (id)
var morder: Callable ## (jogador, dano)
var bater: Callable ## (bloco, dano)
var morreu: Callable ## (id, x, z)
var sorte: Callable = randf
# Efeito da noite e da chuva, ajustado pelo mundo.
var velocidade := 1.0
var visao := 1.0
var ouvidos := 1.0
## Chance de um Oco à toa ir na direção de outro.
var bando := 0.4

var _mapa: Mapa
var _tem_andares := false
var _caminhos: Caminhos
var _proximo_id := 0
var _agora := 0
var _reposicoes: Array[float] = []

func _init(mapa: Mapa, quebraveis: Dictionary) -> void:
	_mapa = mapa
	_tem_andares = mapa.fundo > mapa.fundo_andar
	_caminhos = Caminhos.new(mapa, quebraveis)

## Uma porta ou janela mudou: os caminhos precisam ser refeitos.
func terreno_mudou(bloco := -1) -> void:
	_caminhos.limpar(bloco)

## Distância dentro do mesmo andar. De um andar para o outro ela é enorme; para o som, ver Mapa.longe.
static func _dist(c: Estado.Oco, x: float, z: float) -> float:
	return Vector2(c.x - x, c.z - z).length()

## Distância para se tocarem: INF em andares diferentes, a não ser no alto da escada.
func _toque(c: Estado.Oco, x: float, z: float) -> float:
	if _mapa.andar(c.z) == _mapa.andar(z):
		return _dist(c, x, z)
	return _mapa.rumo(c.x, c.z, x, z).length() if _mapa.mesma_altura(c.x, c.z, x, z) else INF

## Nada entre os dois pontos, para um golpe ou uma mordida?
func _sem_nada(x0: float, z0: float, x1: float, z1: float) -> bool:
	var j := _mapa.juntar(x0, z0, x1, z1)
	return not j.is_empty() and _mapa.linha_livre(j[0], j[1], j[2], j[3], 0.05)

## Barulho solto (vidro quebrando, porta batendo): quem ouve vai ver o que foi.
func barulho(x: float, z: float, raio: float) -> void:
	for m: Mente in mentes.values():
		if m.corpo.vivo and m.alvo == "" and _mapa.longe(m.corpo.x, m.corpo.z, x, z) < raio * m.ouvidos * ouvidos:
			_avisar(m, x, z)

## Há algum Oco neste vão?
func ocupa(x: float, z: float, raio: float) -> bool:
	for m: Mente in mentes.values():
		if m.corpo.vivo and _dist(m.corpo, x, z) < raio:
			return true
	return false

## Povoa as zonas "ocos" do mapa.
func povoar() -> void:
	for z in _mapa.zonas:
		if z.tipo == "ocos":
			for i: int in z.quantidade:
				_nascer([])

func por(tipo: int, x: float, z: float, origem := "", repoe := false) -> String:
	var m := Mente.new()
	m.id = "o%d" % _proximo_id
	_proximo_id += 1
	m.corpo = criar.call(m.id)
	m.def = Regras.OCOS[tipo]
	m.corpo.tipo = tipo
	m.corpo.origem = origem
	m.corpo.x = x
	m.corpo.z = z
	m.corpo.direcao = sorte.call() * TAU
	m.vida = m.def.vida
	m.decide_em = _agora + sorte.call() * 5 * TPS
	m.repoe = repoe
	m.olhos = 0.75 + sorte.call() * 0.5
	m.ouvidos = 0.75 + sorte.call() * 0.5
	mentes[m.id] = m
	return m.id

func passo(dt: float, presas: Array[Presa]) -> void:
	_agora += 1
	var n := 0
	for m: Mente in mentes.values():
		if not m.corpo.vivo:
			if _agora >= m.some_em:
				mentes.erase(m.id)
				remover.call(m.id)
			continue
		if (_agora + n) % 4 == 0:
			_perceber(m, presas)
		n += 1
		_agir(m, presas, dt)
	_afastar()
	if not _reposicoes.is_empty() and _agora >= _reposicoes[0] and _nascer(presas):
		_reposicoes.pop_front()

## Golpe em leque à frente do jogador. "g" tem os campos de Regras.SOCO; "alvos" limita quantos pega, do mais perto ao mais longe,
## e "derruba" joga no chão. Devolve quantos foram atingidos.
func golpear(x: float, z: float, direcao: float, g: Dictionary) -> int:
	var atingidos := 0
	var fila := mentes.values()
	fila.sort_custom(func(a: Mente, b: Mente) -> bool: return _toque(a.corpo, x, z) < _toque(b.corpo, x, z))
	for m: Mente in fila:
		if atingidos >= g.get("alvos", 999):
			break
		var c := m.corpo
		var d := _toque(c, x, z)
		if d > g.alcance:
			break
		if not c.vivo or (d > 0.4 and Regras.entre_angulos(_mapa.angulo(x, z, c.x, c.z), direcao) > g.meia_abertura) or not _sem_nada(x, z, c.x, c.z):
			continue
		atingidos += 1
		_atingir(m, x, z, g)
	return atingidos

## Fere um Oco com um golpe ou tiro vindo de (x, z). Caído, leva o dobro.
func _atingir(m: Mente, x: float, z: float, g: Dictionary) -> void:
	var c := m.corpo
	var ao := _mapa.rumo(x, z, c.x, c.z).normalized()
	m.vida -= g.dano * (2 if _agora < m.caido_ate else 1)
	c.feridas = (c.feridas + 1) & 255
	if not m.travessia:
		_empurrar(c, ao.x * g.empurrao, ao.y * g.empurrao)
	m.parado_ate = maxf(m.parado_ate, _agora + 9)
	m.morde_em = 0.0
	_avisar(m, x, z)
	if g.get("derruba", false) and m.vida > 0 and not m.travessia:
		c.direcao = atan2(-ao.x, -ao.y) # cai de costas, de frente para quem empurrou
		m.voo = ao
		m.voo_ate = _agora + Regras.EMPURRAO.voo * TPS
		m.caido_ate = _agora + Regras.EMPURRAO.caido * TPS
		m.derrubado_ate = m.caido_ate
		m.parado_ate = m.caido_ate
	if m.vida <= 0:
		c.vivo = false
		c.acao = Regras.Acao.PARADO
		m.some_em = _agora + CORPO_NO_CHAO
		if morreu.is_valid():
			morreu.call(m.id, c.x, c.z)
		if m.repoe:
			_reposicoes.append(_agora + REPOSICAO)

## Ocos no caminho de um tiro entre "de" e "ate" metros, do mais perto ao mais longe: [{ d, id, centro }].
## Os que estão caídos só são pegos por baixo ou de perto; os de outro andar, só se o tiro passa na altura deles.
func no_caminho(tiro: Tiro.Trajeto, de: float, ate: float) -> Array:
	var r := []
	for m: Mente in mentes.values():
		if not m.corpo.vivo:
			continue
		var d := tiro.acerta(m.corpo.x, m.corpo.z)
		if d <= de or d > ate:
			continue
		var h: float = Tiro.CORPO.caido if _agora < m.caido_ate else Tiro.CORPO.em_pe
		var acima := tiro.altura_em(d) - _mapa.altura(m.corpo.x, m.corpo.z)
		if acima < -0.3 or acima > h + (0.0 if d > 2.5 else Mapa.AO_ALCANCE):
			continue
		r.append({ d = d, id = m.id, centro = tiro.acerta(m.corpo.x, m.corpo.z, Tiro.CORPO.cabeca) != INF })
	r.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d < b.d)
	return r

## Um tiro acertou este Oco. Devolve verdadeiro se ele morreu.
func alvejar(id: String, x: float, z: float, g: Dictionary) -> bool:
	var m: Mente = mentes.get(id)
	if m and m.corpo.vivo:
		_atingir(m, x, z, g)
	return not m or not m.corpo.vivo

## Horda: os Ocos mais próximos, e alguns novos, vão procurar em volta de (x, z).
func horda(quantos: int, x: float, z: float, presas: Array[Presa]) -> int:
	for i in quantos / 2:
		if mentes.size() < Regras.HORDA.populacao:
			_nascer(presas, false)
	var fila := mentes.values().filter(func(m: Mente) -> bool: return m.corpo.vivo and m.alvo == "")
	fila.sort_custom(func(a: Mente, b: Mente) -> bool: return _mapa.longe(a.corpo.x, a.corpo.z, x, z) < _mapa.longe(b.corpo.x, b.corpo.z, x, z))
	fila = fila.slice(0, quantos)
	for m: Mente in fila:
		var para := Vector2(x + sorte.call() * 6 - 3, z + sorte.call() * 6 - 3)
		if _tem_andares and (_mapa.andar(para.y) != _mapa.andar(z) or not _mapa.cabe(para.x, para.y)): # em cima há pouco piso
			para = Vector2(x, z)
		_avisar(m, para.x, para.y)
		m.lembra_ate = _agora + 90 * TPS
	if fila:
		fila[0].corpo.gritos = (fila[0].corpo.gritos + 1) & 255
	return fila.size()

## Tudo o que não está no estado visível, em listas simples. Os prazos vão como tiques que faltam.
func guardar() -> Dictionary:
	var l := []
	for m: Mente in mentes.values():
		l.append({ id = m.id, vida = m.vida, repoe = m.repoe, olhos = m.olhos, ouvidos = m.ouvidos, some = m.some_em - _agora, destino = m.destino, lembra = m.lembra_ate - _agora,
			lugar = Vector2(m.travessia.x1, m.travessia.z1) if m.travessia else Vector2(m.corpo.x, m.corpo.z) })
	return { mentes = l, proximo = _proximo_id, reposicoes = _reposicoes.map(func(t: float) -> float: return t - _agora) }

## "corpos": os Ocos do estado, já lidos.
func restaurar(d: Dictionary, corpos: Dictionary) -> void:
	mentes.clear()
	_agora = 0
	_proximo_id = d.proximo
	_reposicoes.assign(d.reposicoes)
	for f: Dictionary in d.mentes:
		if not corpos.has(f.id):
			continue
		var m := Mente.new()
		m.id = f.id
		m.corpo = corpos[f.id]
		m.def = Regras.OCOS[m.corpo.tipo]
		m.corpo.x = f.lugar.x
		m.corpo.z = f.lugar.y
		m.corpo.acao = Regras.Acao.PARADO
		m.vida = f.vida
		m.repoe = f.repoe
		m.olhos = f.olhos
		m.ouvidos = f.ouvidos
		m.some_em = f.some
		m.destino = f.destino
		m.lembra_ate = f.lembra
		m.decide_em = sorte.call() * 5 * TPS
		mentes[m.id] = m

func _avisar(m: Mente, x: float, z: float) -> void:
	m.destino = _mapa.assentar(x, z)
	m.passeio = Vector2.INF
	m.buscas = 0
	m.lembra_ate = _agora + MEMORIA

func _perceber(m: Mente, presas: Array[Presa]) -> void:
	var c := m.corpo
	var perto := INF
	var achada: Presa = null
	var viu := false
	for p in presas:
		var d := _mapa.rumo(c.x, c.z, p.x, p.z).length()
		var som := d if not _tem_andares else _mapa.longe(c.x, c.z, p.x, p.z)
		if som >= perto:
			continue
		var f := maxf(p.visivel, 0.7) if p.id == m.alvo and _agora - m.viu_em < ATENTO else p.visivel
		var ve: bool = d < VISAO.alcance * m.olhos * f * (1.0 if p.iluminada else visao) and (d < VISAO.colado * minf(1.0, f * 2) or Regras.entre_angulos(_mapa.angulo(c.x, c.z, p.x, p.z), c.direcao) < VISAO.meia_abertura) and _mapa.visao_livre(c.x, c.z, p.x, p.z)
		if ve or som < p.barulho * m.ouvidos * ouvidos:
			perto = som
			achada = p
			viu = ve
	if not achada:
		return
	m.alvo = achada.id
	if viu:
		m.viu_em = _agora
	_avisar(m, achada.x, achada.z)
	if viu and m.def.grita and _agora >= m.pode_gritar:
		c.gritos = (c.gritos + 1) & 255
		m.pode_gritar = _agora + 15 * TPS
		m.parado_ate = _agora + TPS
		for o: Mente in mentes.values():
			if o != m and o.corpo.vivo and _mapa.longe(o.corpo.x, o.corpo.z, c.x, c.z) < Regras.BARULHO.grito:
				_avisar(o, achada.x, achada.z)

func _presa(id: String, presas: Array[Presa]) -> Presa:
	for p in presas:
		if p.id == id:
			return p
	return null

func _agir(m: Mente, presas: Array[Presa], dt: float) -> void:
	var c := m.corpo
	c.cacando = m.destino != Vector2.INF
	if m.travessia:
		c.acao = Regras.Acao.TRANSPOR
		if not Movimento.passo_travessia(c, m.travessia, dt):
			return
		m.travessia = null
		m.morde_em = 0.0
		m.caido_ate = _agora + Movimento.TRANSPOR.caido * TPS # cai do outro lado e demora a levantar
		m.parado_ate = m.caido_ate
	if m.voo != Vector2.ZERO:
		var passo_voo: float = Regras.EMPURRAO.longe / Regras.EMPURRAO.voo * dt
		_empurrar(c, m.voo.x * passo_voo, m.voo.y * passo_voo)
		if _agora >= m.voo_ate:
			m.voo = Vector2.ZERO
	c.acao = Regras.Acao.DERRUBADO if _agora < m.derrubado_ate else Regras.Acao.CAIDO if _agora < m.caido_ate else Regras.Acao.PARADO
	if m.morde_em: # mordida já começou: acerta se a presa não saiu do alcance
		if _agora < m.morde_em:
			return
		m.morde_em = 0.0
		var p := _presa(m.alvo, presas)
		if p and not p.livre and p.y < 0.5 and _toque(c, p.x, p.z) < Regras.MORDIDA.alcance_final:
			morder.call(p.id, m.def.dano)
		return
	if _agora < m.parado_ate:
		return

	if m.destino != Vector2.INF:
		var p := _presa(m.alvo, presas)
		if p and _toque(c, p.x, p.z) < Regras.MORDIDA.alcance and _sem_nada(c.x, c.z, p.x, p.z):
			c.direcao = _mapa.angulo(c.x, c.z, p.x, p.z)
			if _agora >= m.pode_morder:
				c.golpes = (c.golpes + 1) & 255
				m.morde_em = _agora + Regras.MORDIDA.atraso * TPS
				m.pode_morder = _agora + Regras.MORDIDA.intervalo * TPS
			return
		if _agora > m.lembra_ate:
			m.destino = Vector2.INF
			m.alvo = ""
			m.decide_em = _agora + 2 * TPS
			return
		if _dist(c, m.destino.x, m.destino.y) > 0.7:
			_ir_para(m, m.destino, m.def.velocidade * (0.7 if m.buscas else 1.0), dt, Regras.Acao.CORRER)
			return
		# Chegou e não achou ninguém: procura em volta por alguns segundos.
		var alvo := _em_volta(c, sorte.call() * TAU, 1.5 + sorte.call() * 2.5)
		if _mapa.linha_livre(c.x, c.z, alvo.x, alvo.y):
			m.destino = alvo
			m.buscas += 1
			m.parado_ate = _agora + TPS * (0.4 + sorte.call())
		return

	# À toa: anda um pouco, para, escolhe outro rumo.
	if m.passeio != Vector2.INF:
		if _dist(c, m.passeio.x, m.passeio.y) > 0.4 and _agora < m.decide_em:
			_ir_para(m, m.passeio, m.def.velocidade * 0.5, dt, Regras.Acao.ANDAR)
			return
		m.passeio = Vector2.INF
		m.decide_em = _agora + (2 + sorte.call() * 6) * TPS
		return
	if _agora < m.decide_em:
		return
	# Quase metade das vezes anda na direção de outro Oco: com o tempo, formam bandos.
	var par: Mente = null
	if sorte.call() < bando:
		for o: Mente in mentes.values():
			if o != m and o.corpo.vivo and absf(_mapa.longe(o.corpo.x, o.corpo.z, c.x, c.z) - 7) < 5:
				par = o
				break
	var rumo: float = _mapa.angulo(c.x, c.z, par.corpo.x, par.corpo.z) if par else sorte.call() * TAU
	var ate := _em_volta(c, rumo, 2 + sorte.call() * 4)
	m.decide_em = _agora + 12 * TPS
	if _mapa.linha_livre(c.x, c.z, ate.x, ate.y):
		m.passeio = ate
	else:
		m.decide_em = _agora + TPS

func _em_volta(c: Estado.Oco, angulo: float, d: float) -> Vector2:
	return _mapa.assentar(c.x + sin(angulo) * d, c.z + cos(angulo) * d)

func _ir_para(m: Mente, destino: Vector2, vel: float, dt: float, acao: int) -> void:
	var c := m.corpo
	if _mapa.bloco_solido(floori(c.x), floori(c.z)) and not _mapa.cabe(c.x, c.z):
		_desentalar(c, vel * velocidade * dt, acao)
		return
	var alvo := destino
	var obstaculo := -1
	if not _mapa.linha_livre(c.x, c.z, destino.x, destino.y):
		var rumo := _caminhos.proximo(c.x, c.z, destino.x, destino.y)
		if not rumo:
			return
		alvo = Vector2(rumo.x, rumo.z)
		obstaculo = rumo.obstaculo
	var dx := alvo.x - c.x
	var dz := alvo.y - c.z
	var d := Vector2(dx, dz).length()
	if d < 0.01:
		return
	if obstaculo >= 0 and d < (0.72 if _mapa.fina[obstaculo] else 0.95):
		_vencer(m, obstaculo, dx, dz)
		return
	m.hesita = 0.0
	if _mapa.na_escada(c.x, c.z):
		vel *= Regras.NA_ESCADA
	if Movimento.mover(_mapa, c, dx / d, dz / d, vel * velocidade * dt):
		c.acao = acao
	elif not _mapa.cabe(c.x, c.z):
		_desentalar(c, vel * velocidade * dt, acao)

## Ficou dentro de uma cerca ou de um móvel, onde nenhum passo cabe: sai para o bloco livre mais perto, nunca pela parede.
func _desentalar(c: Estado.Oco, passo_dele: float, acao: int) -> void:
	var aqui := Vector2(c.x, c.z)
	var saida := Vector2.INF
	for i in 25: # só em volta: procurar no mapa todo custaria um passo inteiro
		var p := Vector2(floori(c.x) + i % 5 - 1.5, floori(c.z) + i / 5 - 1.5)
		if aqui.distance_to(p) < aqui.distance_to(saida) and _mapa.andar(p.y) == _mapa.andar(c.z) and _mapa.cabe(p.x, p.y) and not _mapa.na_escada(p.x, p.y) and _mapa.visao_livre(c.x, c.z, p.x, p.y):
			saida = p
	if saida == Vector2.INF:
		return
	c.direcao = atan2(saida.x - c.x, saida.y - c.z)
	aqui = aqui.move_toward(saida, passo_dele)
	c.x = aqui.x
	c.z = aqui.y
	c.acao = acao

## Diante de um obstáculo: passa por cima de cerca e janela aberta; bate no que está fechado.
func _vencer(m: Mente, bloco: int, dx: float, dz: float) -> void:
	var c := m.corpo
	c.direcao = atan2(dx, dz)
	if _mapa.pulavel[bloco]:
		if not m.hesita:
			m.hesita = _agora + (0.5 + sorte.call() * 0.8) * TPS
		if _agora < m.hesita:
			return
		m.hesita = 0.0
		var em_x := absf(dx) > absf(dz)
		m.travessia = Movimento.achar_travessia(_mapa, c.x, c.z, dx if em_x else 0.0, 0.0 if em_x else dz, Movimento.TRANSPOR.duracao_oco)
		if m.travessia:
			c.travessias = (c.travessias + 1) & 255
	elif _agora >= m.pode_bater:
		m.pode_bater = _agora + Regras.BATIDA.intervalo * TPS * (0.8 + sorte.call() * 0.4)
		c.golpes = (c.golpes + 1) & 255
		bater.call(bloco, Regras.BATIDA.dano)

## Abre espaço entre Ocos encostados, sem empurrar ninguém para dentro da parede.
func _afastar() -> void:
	var l: Array[Estado.Oco] = []
	var pisos := PackedInt32Array() # quanto tirar do z de cada um, para se comparar visto de cima
	for m: Mente in mentes.values():
		if m.corpo.vivo and not m.travessia:
			l.append(m.corpo)
			pisos.append(_mapa.andar(m.corpo.z) * _mapa.fundo_andar)
	for i in l.size():
		var a := l[i]
		for j in range(i + 1, l.size()):
			var b := l[j]
			var dx := b.x - a.x
			if absf(dx) > ESPACO:
				continue
			var dz := (b.z - pisos[j]) - (a.z - pisos[i])
			if absf(dz) > ESPACO or (pisos[i] != pisos[j] and not _mapa.mesma_altura(a.x, a.z, b.x, b.z)):
				continue
			var d := Vector2(dx, dz).length()
			if d >= ESPACO:
				continue
			var f := (ESPACO - d) * 0.15
			var ux := dx / d if d else 1.0
			var uz := dz / d if d else 0.0
			_empurrar(a, -ux * f, -uz * f)
			_empurrar(b, ux * f, uz * f)

func _empurrar(c: Estado.Oco, dx: float, dz: float) -> void:
	# Um golpe forte leva mais de 1 m de uma vez: aos poucos, para não saltar o vão nem o lado da escada.
	var n := maxi(1, ceili(maxf(absf(dx), absf(dz)) / 0.3)) if _tem_andares else 1
	for i in n:
		Movimento.levar(_mapa, c, c.x + dx / n, c.z)
		Movimento.levar(_mapa, c, c.x, c.z + dz / n)

## Cria um Oco em alguma zona, longe dos jogadores.
func _nascer(presas: Array[Presa], repoe := true) -> bool:
	var zonas := _mapa.zonas.filter(func(o: Dictionary) -> bool: return o.tipo == "ocos" and o.quantidade > 0)
	if zonas.is_empty():
		return false
	var total := 0
	for z: Dictionary in zonas:
		total += z.quantidade
	for t in 40:
		var r: float = sorte.call() * total
		var o: Dictionary = zonas[0]
		for k: Dictionary in zonas:
			r -= k.quantidade
			if r < 0:
				o = k
				break
		var x: float = o.x + sorte.call() * o.largura
		var z: float = o.z + sorte.call() * o.fundo
		if not _mapa.cabe(x, z) or _mapa.na_escada(x, z) or presas.any(func(p: Presa) -> bool: return _mapa.rumo(x, z, p.x, p.z).length() < 18):
			continue
		var s: float = sorte.call()
		var nome: String = o.nome.to_lower()
		var agua := "açude" in nome or "rio" in nome or "represa" in nome
		por(Regras.Oco.GRITADOR if s < 0.12 else Regras.Oco.ENCHARCADO if s < (0.7 if agua else 0.25) else Regras.Oco.COMUM, x, z, "", repoe)
		return true
	return false
