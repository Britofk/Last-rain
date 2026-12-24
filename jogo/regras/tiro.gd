class_name Tiro
## Arco, besta e armas de fogo. As mesmas contas servem ao servidor, que decide, e à mira pontilhada, que só mostra.
## "forca" vai de 0 a 1: no arco é o quanto a corda foi puxada; nas outras, o quanto a mira firmou.

## Altura de onde sai o tiro e a do corpo de um Oco em pé e caído, em metros.
const SAIDA := 0.95
const CORPO := { raio = 0.42, cabeca = 0.13, em_pe = 1.6, caido = 0.6 }
## Quanto se anda por segundo com a arma apontada.
const VELOCIDADE := 0.9
## Força mínima para a flecha sair; abaixo dela a corda volta sem atirar.
const MINIMO := 0.12
const NA_CABECA := 1.6
const PASSO := 0.12

## Os pares valem para força 0 e força 1.
## puxar: segundos até a força toda. cheio: fração do alcance com o dano inteiro; no fim dele sobra "resto".
## abre: desvio máximo, em radianos. pente: tiros na arma. uma_a_uma: recarrega um cartucho por vez. fura: quantos corpos atravessa.
const ARMAS := {
	arco = { municao = "flecha", puxar = 1.1, alcance = [5.0, 26.0], velocidade = [13.0, 34.0], dano = [14.0, 75.0], cheio = 0.45, resto = 0.35, abre = [0.07, 0.008], intervalo = 0.35, barulho = 4.0, empurrao = 0.35 },
	besta = { municao = "virote", puxar = 0.7, alcance = [30.0, 30.0], velocidade = [40.0, 40.0], dano = [95.0, 95.0], cheio = 0.6, resto = 0.5, abre = [0.12, 0.005], intervalo = 0.4, barulho = 6.0, empurrao = 0.6, pente = 1, recarga = 2.4 },
	pistola = { municao = "municao_pistola", bala = true, puxar = 0.55, alcance = [18.0, 18.0], velocidade = [110.0, 110.0], dano = [45.0, 45.0], cheio = 0.5, resto = 0.45, abre = [0.2, 0.02], intervalo = 0.3, barulho = 40.0, empurrao = 0.3, pente = 12, recarga = 1.8 },
	espingarda = { municao = "cartucho", bala = true, puxar = 0.6, alcance = [12.0, 12.0], velocidade = [100.0, 100.0], dano = [22.0, 22.0], cheio = 0.35, resto = 0.2, abre = [0.12, 0.03], espalha = 0.13, chumbos = 6, intervalo = 0.95, barulho = 60.0, empurrao = 0.5, pente = 5, recarga = 0.7, uma_a_uma = true },
	rifle = { municao = "municao_rifle", bala = true, puxar = 0.8, alcance = [34.0, 34.0], velocidade = [140.0, 140.0], dano = [105.0, 105.0], cheio = 0.7, resto = 0.6, abre = [0.16, 0.006], intervalo = 0.6, barulho = 60.0, empurrao = 0.6, pente = 10, recarga = 2.3, fura = 2 },
}

## Altura do que fica no caminho. O que não está aqui e bloqueia é alto: para tudo.
const ALTURAS := { agua = 0.0, fogueira = 0.4, cama = 0.6, centro = 0.45, banheira = 0.6, criado = 0.6, tora = 0.6, pedra = 0.7, banco = 0.7, bau = 0.7, caixa = 0.7, caixote = 0.75, mesa = 0.78, vaso = 0.8, hidrante = 0.8, cerca = 0.85, barril = 0.85, sofa = 0.85, poltrona = 0.85, tv = 0.9, resto = 0.85, fogao = 0.92, balcao = 0.92, lavadora = 0.92, secadora = 0.92, bancada = 0.92, pia = 0.92, lavatorio = 0.92, lenha = 0.9 }
## Peças finas no meio do bloco: raio em metros.
const FINAS := { arvore = 0.34, poste = 0.14, placa = 0.2, hidrante = 0.25, abajur = 0.2, planta = 0.28 }

static func arma(tipo: String) -> Dictionary:
	return ARMAS.get(tipo, {})

static func entre(par: Array, forca: float) -> float:
	return lerpf(par[0], par[1], forca)

static func alcance(a: Dictionary, forca: float) -> float:
	return entre(a.alcance, forca)

static func velocidade(a: Dictionary, forca: float) -> float:
	return entre(a.velocidade, forca)

## Quanto do dano ainda resta depois de "d" metros, de 1 a "resto".
static func sobra(a: Dictionary, forca: float, d: float) -> float:
	var u := clampf(d / alcance(a, forca), 0, 1)
	return 1.0 if u <= a.cheio else lerpf(1.0, a.resto, (u - a.cheio) / (1.0 - a.cheio))

static func dano(a: Dictionary, forca: float, d: float) -> float:
	return entre(a.dano, forca) * sobra(a, forca, d)

## Altura do projétil a "d" metros. A flecha sobe um pouco e cai no fim; a bala quase não desce.
static func altura(a: Dictionary, forca: float, d: float) -> float:
	var u := clampf(d / alcance(a, forca), 0, 1)
	if a.has("bala"):
		return SAIDA * (1.0 - 0.9 * pow(u, 6))
	return SAIDA * (1.0 - u * u) + 1.3 * u * (1.0 - u) * alcance(a, forca) / 26.0

## Desvio máximo, em radianos. Andando, a mira não firma toda.
static func desvio(a: Dictionary, forca: float, andando := false) -> float:
	return entre(a.abre, minf(forca, 0.6) if andando else forca)

## Segundos segurando a corda ou a mira -> força. Sem fôlego, não passa da metade.
static func forca(a: Dictionary, segundos: float, cansado := false) -> float:
	var u := clampf(segundos / a.puxar, 0, 1)
	return minf(1.0 - pow(1.0 - u, 1.5), 0.5 if cansado else 1.0) # começa fácil e endurece no fim

enum Bate { NADA, FIRME, VIDRO }

## O que há neste ponto, nesta altura.
static func bate(m: Mapa, x: float, z: float, h: float) -> int:
	var bx := floori(x)
	var bz := floori(z)
	if bx < 0 or bz < 0 or bx >= m.largura or bz >= m.fundo:
		return Bate.FIRME
	var i := bz * m.largura + bx
	if not m.solido[i] or (m.fina[i] and not m._toca_fina(bx, bz, x, z, 0.0)):
		return Bate.NADA
	if m.vidro[i]:
		return Bate.VIDRO
	if m.opaco[i] == 1:
		return Bate.FIRME
	if m.opaco[i] == 2: # janela aberta ou com tábuas
		return Bate.NADA if m.pulavel[i] and h > 0.7 else Bate.FIRME
	var tipo := m.tipo("moveis", bx, bz)
	if not tipo:
		tipo = m.tipo("natureza", bx, bz)
	if not tipo:
		tipo = m.tipo("paredes", bx, bz)
	if not tipo:
		tipo = m.tipo("chao", bx, bz)
	if FINAS.has(tipo) and Vector2(x - bx - 0.5, z - bz - 0.5).length() > FINAS[tipo]:
		return Bate.NADA
	return Bate.FIRME if h < ALTURAS.get(tipo, 9.0) else Bate.NADA

## Um tiro, do cano até onde parar. Visto de cima vai sempre reto; o que muda é o chão que ele acompanha:
## entrando de frente numa escada, sobe ou desce com ela; por cima do vão, passa reto; no lado dela, bate.
class Trajeto:
	var m: Mapa
	var a: Dictionary
	var forca: float
	var direcao: float
	## Até onde já foi, em metros.
	var d := 0.0
	## Blocos de vidro que a bala atravessou no último trecho.
	var vidros := []
	# De onde saiu, visto de cima, como em Mapa.no_mundo.
	var _x: float
	var _z: float
	## [distância, altura do chão que acompanha, andar], a cada mudança.
	var _marcos := []
	var _na_rampa: bool

	func _init(mapa: Mapa, arma_: Dictionary, forca_: float, x: float, z: float, direcao_: float) -> void:
		m = mapa
		a = arma_
		forca = forca_
		direcao = direcao_
		_x = x
		_z = z - m.andar(z) * m.fundo_andar
		_marcos.append([0.0, m.altura(x, z), m.andar(z)])
		_na_rampa = m.na_escada(x, z)

	func _marco(onde: float) -> Array:
		var i := _marcos.size() - 1
		while i > 0 and _marcos[i][0] > onde:
			i -= 1
		return _marcos[i]

	## Altura do projétil a "onde" metros, contada do térreo.
	func altura_em(onde: float) -> float:
		return _marco(onde)[1] + Tiro.altura(a, forca, onde)

	## Ponto do mapa, já no andar certo.
	func ponto(onde: float) -> Vector2:
		return Vector2(_x + sin(direcao) * onde, _z + cos(direcao) * onde + _marco(onde)[2] * m.fundo_andar)

	## Ponto da cena.
	func no_mundo(onde: float) -> Vector3:
		return Vector3(_x + sin(direcao) * onde, altura_em(onde), _z + cos(direcao) * onde)

	## Distância em que acerta um corpo neste ponto do mapa (INF se passa longe), sem olhar a altura.
	func acerta(cx: float, cz: float, raio: float = CORPO.raio) -> float:
		return Tiro.acerta(_x, _z, direcao, cx, cz - m.andar(cz) * m.fundo_andar, raio)

	## Avança até "ate" metros e devolve no que bateu; "d" fica onde parou. "fantasma": só acompanha o chão, sem bater em nada.
	func avancar(ate: float, fantasma := false) -> int:
		vidros = []
		var de := d
		var n := maxi(1, ceili((ate - de) / PASSO))
		var ao := Vector2(sin(direcao), cos(direcao))
		for i in range(1, n + 1):
			var antes := d
			d = lerpf(de, ate, i / float(n))
			if m._escadas and not _acompanhar(antes) and not fantasma:
				return Bate.FIRME
			if fantasma:
				continue
			var piso: int = _marcos[-1][2]
			var p := Vector2(_x, _z + piso * m.fundo_andar) + ao * d
			if m.andar(p.y) != piso: # saiu pela borda do mapa
				return Bate.FIRME
			var b := Tiro.bate(m, p.x, p.y, _marcos[-1][1] + Tiro.altura(a, forca, d) - piso * Regras.ALTURA_ANDAR)
			if b == Bate.VIDRO and a.has("bala"):
				var bloco := floori(p.y) * m.largura + floori(p.x)
				if not bloco in vidros:
					vidros.append(bloco)
			elif b:
				return b
		d = ate
		return Bate.NADA

	## Do ponto "antes" até "d": muda de andar pela escada. Falso se bateu no lado dela ou no piso.
	func _acompanhar(antes: float) -> bool:
		var chao: float = _marcos[-1][1]
		var piso: int = _marcos[-1][2]
		var de := ponto(antes)
		var para := ponto(d)
		var estava := m.na_escada(de.x, de.y)
		var esta := m.na_escada(para.x, para.y)
		var h := chao + Tiro.altura(a, forca, d)
		var livre := true
		if esta and not estava and m.de_ponta(para.x, para.y, de.x, de.y):
			_na_rampa = true
			para.y -= piso * m.fundo_andar
			piso = 0
		elif estava and not esta and piso == 0:
			var k := m.ao_longo(de.x, de.y, para.x, para.y)
			if _na_rampa and k <= 0:
				chao = 0.0
			elif _na_rampa and k >= 1:
				chao = Regras.ALTURA_ANDAR
				piso = 1
			elif h >= Regras.ALTURA_ANDAR: # por cima do lado, já na altura do andar de cima
				piso = 1
			else:
				livre = k < 1
			_na_rampa = false
		if esta and piso == 0:
			if _na_rampa:
				chao = m.altura(para.x, para.y)
			elif m.altura(para.x, para.y) > h:
				livre = false
		if piso == 1 and not esta and h < Regras.ALTURA_ANDAR and chao < Regras.ALTURA_ANDAR:
			livre = false
		if chao != _marcos[-1][1] or piso != _marcos[-1][2]:
			_marcos.append([d, chao, piso])
		return livre

## Caminho de "de" até "ate" metros. Devolve [distância em que para, o que bateu]. "vidros" recebe os blocos de vidro que a bala atravessou.
static func trecho(m: Mapa, a: Dictionary, forca: float, x: float, z: float, direcao: float, de: float, ate: float, vidros := []) -> Array:
	var t := Trajeto.new(m, a, forca, x, z, direcao)
	if de > 0.0:
		t.avancar(de, true)
	var b := t.avancar(ate)
	vidros.append_array(t.vidros)
	return [t.d, b]

## Até onde o tiro vai, sem contar os corpos no caminho.
static func ate_onde(m: Mapa, a: Dictionary, forca: float, x: float, z: float, direcao: float) -> float:
	return trecho(m, a, forca, x, z, direcao, 0.0, alcance(a, forca))[0]

## Distância, ao longo do tiro, em que ele acerta um corpo em (cx, cz); INF se passa longe. "raio": metade da largura.
static func acerta(x: float, z: float, direcao: float, cx: float, cz: float, raio: float = CORPO.raio) -> float:
	var ao := Vector2(sin(direcao), cos(direcao))
	var v := Vector2(cx - x, cz - z)
	var d := v.dot(ao)
	if d <= 0.0 or absf(v.cross(ao)) > raio:
		return INF
	return d
