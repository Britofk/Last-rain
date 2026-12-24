class_name Gerador
extends RefCounted
## O mundo sem fim: de uma semente e um lugar sai sempre o mesmo Pedaco, em qualquer ordem e em qualquer thread.
## Nada aqui conhece a cena. O que é maior que um pedaço (estrada, povoado, sítio) é decidido inteiro, por região,
## e cada pedaço recorta a sua parte. O que já foi decidido fica guardado só para não repetir a conta.
##
## Estradas: uma malha de cruzamentos a cada MALHA blocos, meio fora do lugar. As de linha ou coluna par são de asfalto e
## nunca faltam; as outras são de terra. A Vila do Calado é o cruzamento (0, 0).

const L := Pedaco.LADO
const BIOMAS: Array[String] = ["campo", "mata", "brejo", "sertao", "serra"]
enum { CAMPO, MATA, BREJO, SERTAO, SERRA }

## Acima desta altura, na serra, o chão tem neve.
const NEVE := 24.0
## Profundidade até a qual se atravessa a pé.
const VAU := 0.55
## Maior encosta de uma estrada (altura por metro).
const ENCOSTA_ESTRADA := 0.35

const VILA := Rect2i(0, 0, 192, 192)
const MALHA := 512
const CENTRO := Vector2i(94, 102)
const TORTO := 40
## Cada estrada sai reta do cruzamento por esta distância: é onde cabe o povoado.
const RETA := 110
const CURVA := 30.0
## Distâncias do meio da rua, em blocos: asfalto, calçada e onde começam os lotes.
const RUA := 2
const LOTE := 5
const SITIO := 160
## Acima deste valor do ruído há lago.
const LAGO := 0.62
## Em volta do pedaço, até onde alguma coisa ainda muda a altura dele.
const FOLGA := 32

## Chance de povoado num cruzamento e de sítio numa quadra, por bioma.
const POVOADOS := [0.75, 0.5, 0.35, 0.65, 0.4]
const SITIOS := [0.9, 0.6, 0.4, 0.8, 0.45]
## Plantas por bioma: chance por bloco de árvore (até 0.11), arbusto e pedra, e quanto mato alto.
const ARVORES := [0.012, 0.09, 0.03, 0.006, 0.035]
const ARBUSTOS := [0.018, 0.05, 0.05, 0.035, 0.012]
const PEDRAS := [0.004, 0.006, 0.002, 0.018, 0.045]
const MOITAS := [0.52, 0.42, 0.3, 0.75, 0.7]
const OCOS := [0.35, 0.45, 0.55, 0.25, 0.2]

## Lotes inteiros da Vila, com quintal, cerca e carro: canto x, z e tamanho. "lado" é o da rua. Nunca são girados:
## cada um só entra do lado da rua para o qual já olha.
const LOTES := [
	["Casa 1", "S", 47, 33, 13, 17], ["Casa 2", "S", 62, 33, 13, 17], ["Casa 3", "S", 77, 33, 13, 17], ["Casa 4", "S", 100, 33, 13, 17], ["Casa 5", "S", 115, 33, 13, 17], ["Casa 6", "S", 130, 33, 13, 17],
	["Casa 7", "N", 47, 155, 13, 17], ["Casa 8", "N", 62, 155, 13, 17], ["Casa 9", "N", 77, 155, 13, 17], ["Casa 10", "N", 100, 155, 13, 17], ["Casa 11", "N", 115, 155, 13, 17], ["Casa 12", "N", 130, 155, 13, 17],
	["Casa 13", "L", 21, 62, 17, 13], ["Casa 14", "L", 21, 80, 17, 13], ["Casa 15", "L", 21, 112, 17, 13], ["Casa 16", "L", 21, 130, 17, 13],
	["Casa 17", "O", 153, 62, 17, 13], ["Casa 18", "O", 153, 80, 17, 13], ["Casa 19", "O", 153, 112, 17, 13], ["Casa 20", "O", 153, 130, 17, 13],
	["Farmácia", "S", 100, 109, 20, 11], ["Mercado", "S", 48, 119, 36, 25], ["Igreja", "S", 58, 60, 20, 20], ["Escola", "S", 99, 59, 44, 27], ["Prefeitura", "S", 171, 77, 21, 17],
	["Feira", "S", 102, 129, 24, 14], ["Caixa-d'água", "S", 132, 114, 9, 9],
	["Posto", "N", 0, 107, 20, 21],
]
## Ocos em cada prédio da cidade; nas casas são de 0 a 2.
const OCOS_NO_PREDIO := { "Farmácia": 4, "Mercado": 7, "Igreja": 5, "Escola": 8, "Prefeitura": 5, "Feira": 4, "Caixa-d'água": 0, "Posto": 3 }

# Da Vila, iguais para todos os geradores e só para ler: camadas dos dois andares, zonas, peças, plantas e pinturas de casa.
static var _trava_da_vila := Mutex.new()
static var _camadas := {}
static var _zonas: Array[Dictionary] = []
static var _pecas := {}
static var _numero := {}
static var _plantas: Array[Dictionary] = []
static var _pinturas: Array[Dictionary] = []

var semente: int
var _base: FastNoiseLite
var _serra: FastNoiseLite
var _umido: FastNoiseLite
var _quente: FastNoiseLite
var _relevo: FastNoiseLite
var _rio: FastNoiseLite
var _lago: FastNoiseLite
var _largura: FastNoiseLite
var _mato: FastNoiseLite
var _curva: FastNoiseLite
var _ceu: FastNoiseLite
var _trava := Mutex.new()
var _guardado := {}

func _init(s := 1) -> void:
	semente = s
	_ler_vila()
	_base = _ruido(1, 1500)
	_serra = _ruido(2, 1500, 2)
	_umido = _ruido(3, 1200, 2)
	_quente = _ruido(4, 1400, 2)
	_relevo = _ruido(5, 170, 3)
	_rio = _ruido(6, 1100, 3, 0.4)
	_lago = _ruido(7, 330, 3, 0.35)
	_largura = _ruido(8, 500)
	_mato = _ruido(9, 11)
	_curva = _ruido(10, 260)
	_ceu = _ruido(11, 1)

func _ruido(qual: int, tamanho: float, oitavas := 1, ganho := 0.5) -> FastNoiseLite:
	var r := FastNoiseLite.new()
	r.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	r.seed = hash([semente, qual]) & 0x7fffffff
	r.frequency = 1.0 / tamanho
	r.fractal_type = FastNoiseLite.FRACTAL_FBM if oitavas > 1 else FastNoiseLite.FRACTAL_NONE
	r.fractal_octaves = oitavas
	r.fractal_gain = ganho
	return r

static func _ler_vila() -> void:
	_trava_da_vila.lock()
	if _camadas.is_empty():
		var m := Mapa.abrir("vila")
		for id: int in m.pecas:
			_pecas[id] = m.pecas[id]
			_numero[m.pecas[id].tipo] = id
		var natureza: PackedInt32Array = m.camadas.natureza.duplicate()
		for i in natureza.size():
			if natureza[i] == _numero.ipe:
				natureza[i] = _numero.arvore
		for o in m.zonas:
			var z := o.duplicate(true)
			z.andar = m.andar(o.z)
			z.z -= z.andar * m.fundo_andar
			_zonas.append(z)
			if z.tipo == "interior" and not z.andar and z.nome.begins_with("Casa") and z.props.fora == "reboco":
				_pinturas.append({ cor = z.cor, porta = z.props.porta, barra = z.props.barra })
		for l: Array in LOTES:
			var de := Rect2i(l[2], l[3], l[4], l[5])
			_plantas.append({ nome = l[0], lado = l[1], de = de, casa = l[0].begins_with("Casa"),
				zonas = _zonas.filter(func(z: Dictionary) -> bool: return z.tipo in ["interior", "predio", "enfeite"] and Rect2(de).has_point(Vector2(z.x, z.z))) })
		_camadas = { chao = m.camadas.chao, paredes = m.camadas.paredes, moveis = m.camadas.moveis, natureza = natureza }
	_trava_da_vila.unlock()

## Número da peça de um tipo, e o contrário ("" se não existe).
static func peca(tipo: String) -> int:
	_ler_vila()
	return _numero[tipo]

static func tipo_da_peca(id: int) -> String:
	return _pecas[id].tipo if _pecas.has(id) else ""

static func bloqueia(id: int) -> bool:
	return id > 0 and _pecas[id].bloqueia

# ---------- consultas por coordenada global ----------

func bioma_em(x: float, z: float) -> String:
	return BIOMAS[_qual_bioma(_ares(x, z))]

func altura_em(x: float, z: float) -> float:
	var x0 := floorf(x)
	var z0 := floorf(z)
	var perto := _por_perto(Pedaco.que_tem(x0, z0))
	var a := _altura(x0, z0, perto)
	if x == x0 and z == z0:
		return a
	return lerpf(lerpf(a, _altura(x0 + 1, z0, perto), x - x0), lerpf(_altura(x0, z0 + 1, perto), _altura(x0 + 1, z0 + 1, perto), x - x0), z - z0)

## O tempo num lugar, de 0 a 1 cada. "hora": horas do jogo desde a meia-noite do primeiro dia, sem voltar a zero.
func clima_em(x: float, z: float, hora: float) -> Dictionary:
	var ar := _ares(x, z)
	var serra := smoothstep(0.12, 0.4, ar.x)
	var brejo := _peso_do_brejo(ar)
	var seco := smoothstep(0.0, 0.3, -ar.y) * smoothstep(-0.1, 0.15, ar.z)
	# As nuvens passam: mudam em horas e em quilômetros.
	var nuvem := _ceu.get_noise_3d(x / 2500, z / 2500, hora / 9)
	var bruma := _ceu.get_noise_3d(x / 1800, z / 1800, hora / 7 + 500)
	var chuva := smoothstep(0.0, 0.35, nuvem - 0.25 - seco * 0.3 + maxf(ar.y, 0) * 0.35)
	var frio := serra * smoothstep(NEVE * 0.4, NEVE, altura_em(x, z)) if serra > 0.3 else 0.0
	var cedo := 1 - smoothstep(1.0, 4.0, absf(fposmod(hora, 24) - 6))
	return {
		chuva = chuva * (1 - frio), neve = chuva * frio,
		neblina = clampf((0.25 * cedo + 0.5 * brejo + 0.45 * serra) * (1 - seco) * smoothstep(-0.35, 0.4, bruma + cedo * 0.3), 0, 1),
		sol = (1 - chuva) * (1 - 0.6 * smoothstep(-0.1, 0.3, nuvem)),
	}

## Bloco do meio da estrada que sai da Vila para "lado", a tantos blocos do cruzamento dela.
func meio_da_estrada(lado: Vector2i, longe: int) -> Vector2i:
	var eixo := 0 if lado.x else 1
	var alvo := CENTRO[eixo] + lado[eixo] * longe
	var n := floori(float(alvo - CENTRO[eixo]) / MALHA)
	for k in range(n - 1, n + 2):
		var no := Vector2i.ZERO
		no[eixo] = k
		var e := _estrada(no, eixo)
		if alvo >= e.de and alvo <= e.de + e.n:
			var b := Vector2i.ZERO
			b[eixo] = alvo
			b[1 - eixo] = roundi(e.curva[alvo - e.de])
			return b
	return Vector2i.ZERO

# ---------- terreno ----------

## Número de 0 a 1 que só depende da semente, do lugar e de "para".
func _sorte(x: int, z: int, para: int) -> float:
	var h := (x * 374761393 + z * 668265263 + para * 1274126177 + semente * 2147483629) & 0xffffffff
	h = ((h ^ (h >> 15)) * 2246822519) & 0xffffffff
	h = ((h ^ (h >> 13)) * 3266489917) & 0xffffffff
	return ((h ^ (h >> 16)) & 0xffffff) / 16777216.0

static func _ate(r: Rect2i, x: float, z: float) -> float:
	var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0)
	var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0)
	return sqrt(dx * dx + dz * dz)

## Serra, umidade e calor, de -1 a 1. Perto da Vila é tudo campo.
func _ares(x: float, z: float) -> Vector3:
	var a := Vector3(_serra.get_noise_2d(x, z), _umido.get_noise_2d(x, z), _quente.get_noise_2d(x, z))
	var d := _ate(VILA, x, z)
	return a if d >= 260 else a * smoothstep(20, 260, d)

static func _qual_bioma(ar: Vector3) -> int:
	if ar.x > 0.25:
		return SERRA
	if ar.y > 0.12:
		return BREJO if ar.z > 0.1 else MATA
	return SERTAO if ar.y < -0.1 and ar.z > 0.0 else CAMPO

static func _peso_do_brejo(ar: Vector3) -> float:
	return smoothstep(0.04, 0.18, ar.y) * smoothstep(0.02, 0.16, ar.z)

## x: distância até o rio; y: meia largura dele; z: distância até o lago, em blocos, negativa dentro da água.
## w: quanto o terreno já pode subir, de 0 na beira da água a 1 longe dela.
## O rio é a linha em que o ruído troca de sinal; dividir pela inclinação dá a distância. Em volta da Vila o ruído sobe, e o rio desvia.
func _aguas(x: float, z: float) -> Vector4:
	var d := _ate(VILA, x, z)
	var r := _rio.get_noise_2d(x, z)
	var rx := _rio.get_noise_2d(x + 2, z) - r
	var rz := _rio.get_noise_2d(x, z + 2) - r
	var l := _lago.get_noise_2d(x, z)
	var lx := _lago.get_noise_2d(x + 2, z) - l
	var lz := _lago.get_noise_2d(x, z + 2) - l
	if d < 230:
		var sobe := _desvio(d)
		r += sobe
		rx += _desvio(_ate(VILA, x + 2, z)) - sobe
		rz += _desvio(_ate(VILA, x, z + 2)) - sobe
		l -= sobe
	var meia := 4.6 + 3.4 * _largura.get_noise_2d(x, z)
	return Vector4(absf(r) * 2 / maxf(sqrt(rx * rx + rz * rz), 0.0008) - meia, meia, (LAGO - l) * 2 / maxf(sqrt(lx * lx + lz * lz), 0.003),
		smoothstep(0.01, 0.2, absf(r)) * smoothstep(0.0, 0.3, LAGO - l))

static func _desvio(d: float) -> float:
	return 2 * (1 - smoothstep(10, 230, d))

func _nivel(x: float, z: float) -> float:
	return 7 * _base.get_noise_2d(x, z) * smoothstep(0, 400, _ate(VILA, x, z))

## Perto da água o bastante para o terreno estar na altura da margem?
func _na_beira(x: float, z: float) -> bool:
	var a := _aguas(x, z)
	return minf(a.x, a.z) < 18

## Altura da beira da água e a do terreno sem nada construído.
func _natural(x: float, z: float, ar: Vector3, a: Vector4) -> Vector2:
	var nivel := _nivel(x, z)
	var alto := lerpf(lerpf(5, 0.7, _peso_do_brejo(ar)), 46, smoothstep(0.1, 0.5, ar.x))
	return Vector2(nivel, nivel + alto * a.w * smoothstep(2.5, 16, minf(a.x, a.z)) * clampf(_relevo.get_noise_2d(x, z) * 0.6 + 0.5, 0, 1))

func _natural_em(x: float, z: float) -> float:
	return _natural(x, z, _ares(x, z), _aguas(x, z)).y

func _altura(x: float, z: float, perto: Dictionary) -> float:
	var a := _aguas(x, z)
	return _assentar(x, z, _natural(x, z, _ares(x, z), a), minf(a.x, a.z), perto)

## O terreno depois das construções: plano embaixo delas e das ruas, e na altura da margem onde há água.
func _assentar(x: float, z: float, natural: Vector2, ate_a_agua: float, perto: Dictionary) -> float:
	var h := natural.y
	for s: Dictionary in perto.sitios:
		h = lerpf(s.altura, h, smoothstep(2, 20, _ate(s.caixa, x, z)))
	for e: Dictionary in perto.estradas:
		var ao_longo: float = (x if e.eixo == 0 else z) - e.de
		var k := clampi(int(ao_longo), 0, e.n)
		var d: float = absf((z if e.eixo == 0 else x) - e.curva[k] - 0.5) * e.cosseno[k]
		if ao_longo != k:
			d = sqrt(d * d + (ao_longo - k) * (ao_longo - k))
		if d < 28:
			h = lerpf(e.alto[k], h, smoothstep(4, 28, d))
	for p: Dictionary in perto.povoados:
		h = lerpf(p.altura, h, smoothstep(3, 30, _ate(p.caixa, x, z)))
	if ate_a_agua < 16:
		h = lerpf(natural.x, h, smoothstep(2.5, 16, ate_a_agua))
	var vila := _ate(VILA, x, z)
	return h if vila >= 60 else h * smoothstep(0, 60, vila)

# ---------- estradas, povoados e sítios ----------

## Conta que se faz uma vez por região. Fora da trava: dois podem fazer a mesma, e dá no mesmo.
func _lembrar(chave: Vector4i, conta: Callable) -> Variant:
	_trava.lock()
	var v: Variant = _guardado.get(chave)
	_trava.unlock()
	if v == null:
		v = conta.call()
		_trava.lock()
		if _guardado.size() > 600:
			_guardado.clear()
		_guardado[chave] = v
		_trava.unlock()
	return v

func _cruzamento(no: Vector2i) -> Vector2i:
	if no == Vector2i.ZERO:
		return CENTRO
	return CENTRO + no * MALHA + Vector2i(int((_sorte(no.x, no.y, 1) * 2 - 1) * TORTO), int((_sorte(no.x, no.y, 2) * 2 - 1) * TORTO))

## Há estrada deste cruzamento para o vizinho a leste (eixo 0) ou ao sul (eixo 1)?
func _tem_estrada(no: Vector2i, eixo: int) -> bool:
	return posmod(no[1 - eixo], 2) == 0 or _sorte(no.x, no.y, 3 + eixo) < 0.7

func _altura_do_cruzamento(no: Vector2i) -> float:
	if no == Vector2i.ZERO:
		return 0.0
	return _lembrar(Vector4i(no.x, no.y, 0, 3), func() -> float:
		var c := _cruzamento(no)
		var soma := 0.0
		for j in 3:
			for i in 3:
				soma += _natural_em(c.x + (i - 1) * 45, c.y + (j - 1) * 45)
		# Com um rio por perto, só tão alto que as ruas ainda desçam até a ponte.
		var h := soma / 9
		for longe in range(0, 208, 8):
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var x := float(c.x + d.x * longe)
				var z := float(c.y + d.y * longe)
				if _na_beira(x, z):
					var pode := 1.5 + 0.12 * maxf(longe - 125, 0)
					h = clampf(h, _nivel(x, z) - pode, _nivel(x, z) + pode)
		return h)

## { eixo, de, n, curva, cosseno, alto, asfalto }: começa em "de" no próprio eixo e tem n + 1 passos; "curva" é o bloco do meio no outro eixo.
func _estrada(no: Vector2i, eixo: int) -> Dictionary:
	return _lembrar(Vector4i(no.x, no.y, eixo, 1), _fazer_estrada.bind(no, eixo))

func _fazer_estrada(no: Vector2i, eixo: int) -> Dictionary:
	var fim := no + (Vector2i(1, 0) if eixo == 0 else Vector2i(0, 1))
	var a := _cruzamento(no)
	var b := _cruzamento(fim)
	var n := b[eixo] - a[eixo]
	var curva := PackedFloat32Array()
	for k in n + 1:
		var t := clampf(float(k - RETA) / (n - 2 * RETA), 0, 1)
		var solta := sin(PI * t)
		curva.append(lerpf(a[1 - eixo], b[1 - eixo], smoothstep(0, 1, t)) + CURVA * solta * solta * _curva.get_noise_2d(a[eixo] + k, no[1 - eixo] * 977 + eixo * 499))
	# A altura segue o terreno de longe, sem passar da encosta permitida, e é plana junto dos cruzamentos.
	const PASSO := 12
	const SOBE := 0.16 * PASSO
	var m := ceili(float(n) / PASSO)
	var pontas := [_altura_do_cruzamento(no), _altura_do_cruzamento(fim)]
	var planas := [0, 0]
	for i in 2:
		var c: Vector2i = [no, fim][i]
		planas[i] = 9 if c == Vector2i.ZERO or povoado(c) else 1
	var teto := PackedFloat32Array()
	var presos: Array[int] = [] # trechos de altura certa: as pontas e a beira da água
	for k in m + 1:
		if k <= planas[0] or k >= m - planas[1]:
			teto.append(pontas[0 if k <= planas[0] else 1])
			presos.append(k)
			continue
		var p := Vector2.ZERO
		p[eixo] = a[eixo] + k * PASSO
		p[1 - eixo] = curva[mini(k * PASSO, n)]
		if _na_beira(p.x, p.y):
			teto.append(_nivel(p.x, p.y))
			presos.append(k)
		else:
			teto.append(_natural_em(p.x, p.y))
	for q in presos.size() - 1: # entre dois deles, nem tão alto nem tão baixo que não dê para voltar
		for k in range(presos[q] + 1, presos[q + 1]):
			var ida := (k - presos[q]) * SOBE
			var volta := (presos[q + 1] - k) * SOBE
			teto[k] = clampf(teto[k], maxf(teto[presos[q]] - ida, teto[presos[q + 1]] - volta), minf(teto[presos[q]] + ida, teto[presos[q + 1]] + volta))
	var piso := teto.duplicate()
	for k in range(1, m + 1):
		teto[k] = minf(teto[k], teto[k - 1] + SOBE)
		piso[k] = maxf(piso[k], piso[k - 1] - SOBE)
	for k in range(m - 1, -1, -1):
		teto[k] = minf(teto[k], teto[k + 1] + SOBE)
		piso[k] = maxf(piso[k], piso[k + 1] - SOBE)
	var alto := PackedFloat32Array()
	var cosseno := PackedFloat32Array()
	for k in n + 1:
		var q := float(k) / PASSO
		var i := mini(int(q), m - 1)
		alto.append(lerpf(teto[i] + piso[i], teto[i + 1] + piso[i + 1], q - i) / 2 if k < n else pontas[1])
		var vira := curva[mini(k + 1, n)] - curva[maxi(k - 1, 0)]
		cosseno.append(1 / sqrt(1 + vira * vira / 4))
	return { eixo = eixo, de = a[eixo], n = n, curva = curva, cosseno = cosseno, alto = alto, asfalto = posmod(no[1 - eixo], 2) == 0 }

## O povoado de um cruzamento, ou {}: { centro, altura, caixa, bracos, lotes, soltos, rocas, ocos }.
## bracos: calçadas, em Rect2i com a rua no meio. lotes: { planta, em, pintura }. soltos: [tipo, Rect2i]. ocos: [Rect2i, quantos, nome].
func povoado(no: Vector2i) -> Dictionary:
	return _lembrar(Vector4i(no.x, no.y, 0, 2), _fazer_povoado.bind(no))

func _fazer_povoado(no: Vector2i) -> Dictionary:
	var c := _cruzamento(no)
	var saidas := { "L": _tem_estrada(no, 0), "O": _tem_estrada(no - Vector2i(1, 0), 0), "S": _tem_estrada(no, 1), "N": _tem_estrada(no - Vector2i(0, 1), 1) }
	if no == Vector2i.ZERO or saidas.values().count(true) < 2 or _sorte(no.x, no.y, 5) >= POVOADOS[_qual_bioma(_ares(c.x, c.y))]:
		return {}
	var sorte := RandomNumberGenerator.new()
	sorte.seed = hash([semente, no, "povoado"])
	var tamanho := sorte.randi_range(45, 100)
	var v := { centro = c, altura = _altura_do_cruzamento(no), caixa = Rect2i(c - Vector2i(5, 5), Vector2i(11, 11)), bracos = [], lotes = [], soltos = [], rocas = [], ocos = [] }
	var monte := {}
	var predios := {}
	for p in _plantas:
		(monte if p.casa else predios).get_or_add(p.lado, []).append(p)
	for lado: String in monte:
		_embaralhar(monte[lado], sorte)
	_embaralhar(predios.S, sorte)
	var restam := 1 + tamanho / 25
	# Fundo que os lotes da rua leste-oeste ocupam em cada quarto do povoado: os da outra rua começam depois.
	var ocupa := {}
	for braco: String in ["L", "O", "S", "N"]:
		if not saidas[braco]:
			continue
		var deitado := braco in ["L", "O"]
		var sentido := 1 if braco in ["L", "S"] else -1
		for lado: String in (["S", "N"] if deitado else ["L", "O"]):
			var quarto := (braco if deitado else "L" if lado == "O" else "O") + (("N" if lado == "S" else "S") if deitado else braco)
			var u: int = LOTE if deitado else LOTE + ocupa.get(quarto, 0)
			while u < tamanho:
				var planta: Dictionary = {}
				if deitado and restam > 0 and sorte.randf() < 0.6:
					for p: Dictionary in predios[lado]:
						if u + p.de.size.x <= tamanho + 8:
							planta = p
							break
				var predio := not planta.is_empty()
				if not predio:
					planta = monte[lado][0]
				var t: Vector2i = planta.de.size
				var ao_longo := t.x if deitado else t.y
				if u + ao_longo > tamanho + 8:
					break
				var canto := Vector2i.ZERO
				var eixo := 0 if deitado else 1
				canto[eixo] = c[eixo] + u if sentido > 0 else c[eixo] - u - ao_longo + 1
				canto[1 - eixo] = c[1 - eixo] + LOTE if lado in ["N", "O"] else c[1 - eixo] - LOTE + 1 - t[1 - eixo]
				var r := Rect2i(canto, t)
				if not _seco(r):
					u += 6
					continue
				if predio:
					predios[lado].erase(planta)
					restam -= 1
				else:
					monte[lado].append(monte[lado].pop_front())
				v.lotes.append({ planta = planta, em = canto, pintura = _pinturas[sorte.randi() % _pinturas.size()] })
				v.caixa = v.caixa.merge(r)
				if deitado:
					ocupa[quarto] = maxi(ocupa.get(quarto, 0), t.y + 1)
				var ocos: int = OCOS_NO_PREDIO.get(planta.nome, sorte.randi_range(0, 2))
				if ocos:
					v.ocos.append([r, ocos, planta.nome])
				# Poste ou lixeira na calçada, no vão entre dois lotes, para nunca tapar um portão.
				var vao := canto
				vao[eixo] = c[eixo] + (u + ao_longo) * sentido
				vao[1 - eixo] = c[1 - eixo] + (LOTE - 1 if lado in ["N", "O"] else 1 - LOTE)
				if sorte.randf() < 0.75:
					v.soltos.append(["lixeira" if sorte.randf() < 0.35 else "poste", Rect2i(vao, Vector2i.ONE)])
				u += ao_longo + sorte.randi_range(1, 5)
		var rua := Rect2i(c.x + 3 if sentido > 0 else c.x - 2 - tamanho, c.y - LOTE + 1, tamanho, 2 * LOTE - 1) if deitado else Rect2i(c.x - LOTE + 1, c.y + 3 if sentido > 0 else c.y - 2 - tamanho, 2 * LOTE - 1, tamanho)
		v.bracos.append(rua)
		v.caixa = v.caixa.merge(rua)
		v.ocos.append([rua, 1 + tamanho / 30, "Rua"])
		for k in sorte.randi_range(0, 2): # carros largados numa das mãos
			var onde := sorte.randi_range(8, tamanho - 8) * sentido
			var mao: int = [-2, 1][sorte.randi() % 2]
			var carro := Rect2i(c + (Vector2i(onde, mao) if deitado else Vector2i(mao, onde)), Vector2i(4, 2) if deitado else Vector2i(2, 4))
			if v.soltos.all(func(s: Array) -> bool: return not s[1].grow(3).intersects(carro)):
				v.soltos.append(["carro", carro])
	return {} if v.lotes.size() < 3 else v

func _embaralhar(l: Array, sorte: RandomNumberGenerator) -> void:
	for i in range(l.size() - 1, 0, -1):
		var j := sorte.randi_range(0, i)
		var troca: Variant = l[i]
		l[i] = l[j]
		l[j] = troca

## Longe da água o bastante para o terreno poder ser plano?
func _seco(r: Rect2i) -> bool:
	for z in range(r.position.y, r.end.y + 6, 7):
		for x in range(r.position.x, r.end.x + 6, 7):
			var a := _aguas(x, z)
			if minf(a.x, a.z) < 24:
				return false
	return true

## Uma casa sozinha com a roça ao lado, na quadra (i, j) de SITIO blocos, ou {}. Mesmos campos do povoado.
func _sitio(quadra: Vector2i) -> Dictionary:
	return _lembrar(Vector4i(quadra.x, quadra.y, 0, 4), _fazer_sitio.bind(quadra))

func _fazer_sitio(quadra: Vector2i) -> Dictionary:
	var sorte := RandomNumberGenerator.new()
	sorte.seed = hash([semente, quadra, "sitio"])
	var planta: Dictionary = _plantas[sorte.randi() % 20]
	var t: Vector2i = planta.de.size
	var em := quadra * SITIO + Vector2i(sorte.randi_range(24, SITIO - 60), sorte.randi_range(24, SITIO - 48))
	var caixa := Rect2i(em, Vector2i(t.x + 14, t.y))
	var meio := caixa.get_center()
	if sorte.randf() >= SITIOS[_qual_bioma(_ares(meio.x, meio.y))] or _ate(VILA, meio.x, meio.y) < 90 or not _seco(caixa):
		return {}
	var perto := caixa.grow(34)
	if _estradas_em(perto) or _povoados_em(perto):
		return {}
	return { centro = meio, altura = _natural_em(meio.x, meio.y), caixa = caixa, bracos = [], soltos = [], lotes = [{ planta = planta, em = em, pintura = _pinturas[sorte.randi() % _pinturas.size()] }],
		rocas = [Rect2i(em.x + t.x + 2, em.y + 1, 11, t.y - 2)], ocos = [[caixa, sorte.randi_range(1, 3), "Sítio"]] }

func _nos_perto(r: Rect2i) -> Array[Vector2i]:
	var l: Array[Vector2i] = []
	var a := Vector2i(((Vector2(r.position - CENTRO)) / MALHA).floor())
	var b := Vector2i(((Vector2(r.end - CENTRO)) / MALHA).floor())
	for j in range(a.y - 1, b.y + 2):
		for i in range(a.x - 1, b.x + 2):
			l.append(Vector2i(i, j))
	return l

func _estradas_em(r: Rect2i) -> Array[Dictionary]:
	var l: Array[Dictionary] = []
	for eixo in 2: # sempre na mesma ordem: a altura depende dela
		for no in _nos_perto(r):
			if not _tem_estrada(no, eixo):
				continue
			var a := _cruzamento(no)
			var b := _cruzamento(no + (Vector2i(1, 0) if eixo == 0 else Vector2i(0, 1)))
			var de := a.min(b)
			var ate := a.max(b)
			var folga := Vector2i(4, int(CURVA)) if eixo == 0 else Vector2i(int(CURVA), 4)
			if Rect2i(de - folga, ate - de + 2 * folga).intersects(r):
				l.append(_estrada(no, eixo))
	return l

func _povoados_em(r: Rect2i) -> Array[Dictionary]:
	var l: Array[Dictionary] = []
	for no in _nos_perto(r):
		if Rect2i(_cruzamento(no), Vector2i.ONE).grow(RETA + 4).intersects(r):
			var p := povoado(no)
			if p and p.caixa.intersects(r):
				l.append(p)
	return l

## Tudo o que pode mudar este pedaço.
func _por_perto(lugar: Vector2i) -> Dictionary:
	var r := Rect2i(lugar * L, Vector2i(L, L)).grow(FOLGA)
	var sitios: Array[Dictionary] = []
	for j in range(floori(float(r.position.y) / SITIO), floori(float(r.end.y) / SITIO) + 1):
		for i in range(floori(float(r.position.x) / SITIO), floori(float(r.end.x) / SITIO) + 1):
			var s := _sitio(Vector2i(i, j))
			if s and s.caixa.intersects(r):
				sitios.append(s)
	return { estradas = _estradas_em(r), povoados = _povoados_em(r), sitios = sitios }

# ---------- o pedaço ----------

func gerar(lugar: Vector2i) -> Pedaco:
	var p := Pedaco.new()
	p.lugar = lugar
	p.biomas.resize(L * L)
	p.alturas.resize((L + 1) * (L + 1))
	p.agua.resize(L * L)
	p.correnteza.resize(L * L)
	p.ponte.resize(L * L)
	if VILA.has_point(lugar * L):
		_vila(p)
	else:
		_campo(p)
	return p

func _vila(p: Pedaco) -> void:
	p.bioma = BIOMAS[CAMPO]
	var x0 := p.lugar.x * L
	var z0 := p.lugar.y * L
	for andar in 2:
		var fatia := {}
		var tem := false
		for nome: String in Mapa.CAMADAS:
			var de: PackedInt32Array = _camadas[nome]
			var c := PackedInt32Array()
			for z in L:
				var i := (z0 + z + andar * VILA.size.y) * VILA.size.x + x0
				c.append_array(de.slice(i, i + L))
			fatia[nome] = c
			tem = tem or c.count(0) < L * L
		if andar == 0: p.camadas = fatia
		elif tem: p.cima = fatia
	for i in L * L:
		if p.camadas.chao[i] == _numero.agua:
			p.agua[i] = 0.9
	for o in _zonas:
		_por_zona(p, o, Vector2(o.x, o.z))

## Põe a zona no pedaço se o canto dela, em coordenadas globais, cai nele.
func _por_zona(p: Pedaco, o: Dictionary, em: Vector2, lote := {}) -> void:
	if Pedaco.que_tem(em.x, em.y) != p.lugar:
		return
	var z := o.duplicate(true)
	z.x = em.x - p.lugar.x * L
	z.z = em.y - p.lugar.y * L
	if lote and z.props.has("grupo"):
		z.props.grupo = "%s@%d,%d" % [z.props.grupo, lote.em.x, lote.em.y] # dois povoados podem ter a mesma casa
		if lote.planta.casa and not lote.planta.nome in ["Casa 7", "Casa 16", "Casa 17", "Casa 19"]: # laje, taipa e madeira não são pintadas
			z.cor = lote.pintura.cor
			z.props.cor = lote.pintura.cor
			if z.tipo == "interior":
				z.props.porta = lote.pintura.porta
				z.props.barra = lote.pintura.barra
	p.zonas.append(z)

func _nova_zona_de_ocos(p: Pedaco, r: Rect2i, quantidade: int, nome: String) -> void:
	_por_zona(p, { nome = nome, tipo = "ocos", x = 0.0, z = 0.0, largura = float(r.size.x), fundo = float(r.size.y), quantidade = quantidade, cor = "#cdbb97", props = { quantidade = quantidade }, andar = 0 }, r.position)

func _campo(p: Pedaco) -> void:
	var x0 := p.lugar.x * L
	var z0 := p.lugar.y * L
	var perto := _por_perto(p.lugar)
	var aqui := Rect2i(x0, z0, L, L)
	var ares := PackedVector3Array()
	var aguas := PackedVector4Array()
	ares.resize(L * L)
	aguas.resize(L * L)
	for z in L + 1:
		for x in L + 1:
			var gx := float(x0 + x)
			var gz := float(z0 + z)
			var ar := _ares(gx, gz)
			var a := _aguas(gx, gz)
			p.alturas[z * (L + 1) + x] = _assentar(gx, gz, _natural(gx, gz, ar, a), minf(a.x, a.z), perto)
			if x < L and z < L:
				ares[z * L + x] = ar
				aguas[z * L + x] = a
	# Distância até o meio da estrada, e se ela é de asfalto.
	var pista := PackedFloat32Array()
	var asfalto := PackedByteArray()
	pista.resize(L * L)
	pista.fill(99)
	asfalto.resize(L * L)
	for e: Dictionary in perto.estradas:
		var u0 := x0 if e.eixo == 0 else z0
		var v0 := z0 if e.eixo == 0 else x0
		for u in L:
			var ao_longo: int = u0 + u - e.de
			if ao_longo < -RUA or ao_longo > e.n + RUA:
				continue
			var k := clampi(ao_longo, 0, e.n)
			var meio: float = e.curva[k] - v0
			for v in range(maxi(0, floori(meio) - 12), mini(L, ceili(meio) + 13)):
				var i := v * L + u if e.eixo == 0 else u * L + v
				var d: float = absf(v - meio) * e.cosseno[k]
				pista[i] = minf(pista[i], d)
				if d <= RUA + 0.5 and e.asfalto:
					asfalto[i] = 1
	var chao := PackedInt32Array()
	var natureza := PackedInt32Array()
	chao.resize(L * L)
	natureza.resize(L * L)
	## Onde pode nascer planta.
	var livre := PackedByteArray()
	livre.resize(L * L)
	var lugares: Array = perto.povoados + perto.sitios
	var caixas := lugares.map(func(o: Dictionary) -> Rect2i: return o.caixa.grow(2)).filter(func(r: Rect2i) -> bool: return r.intersects(aqui))
	var grama: int = _numero.grama
	var terra: int = _numero.terra
	for z in L:
		for x in L:
			var i := z * L + x
			var gx := x0 + x
			var gz := z0 + z
			# Na divisa, um bloco de cada bioma ao acaso.
			var mexe := (_sorte(gx, gz, 6) - 0.5) * 0.07
			var bioma := _qual_bioma(ares[i] + Vector3(mexe, mexe, mexe))
			p.biomas[i] = bioma
			var mato := _mato.get_noise_2d(gx, gz)
			var a := aguas[i]
			var onde := grama
			match bioma:
				MATA: if mato < -0.72: onde = terra
				SERTAO: if mato < 0.35: onde = terra
				SERRA: if mato < -0.25: onde = terra
			var na_rua := pista[i] <= RUA + 0.5
			var rio := a.x < 0
			var lago := a.z < 0 and pista[i] > 6 # a estrada passa por um aterro
			if not rio and not lago and bioma == BREJO and mato > 0.68 and pista[i] > 6 and not caixas.any(func(r: Rect2i) -> bool: return r.has_point(Vector2i(gx, gz))):
				p.agua[i] = 0.35 # poça
				onde = _numero.agua
			elif rio or lago:
				if rio:
					var beira := -a.x / a.y
					p.agua[i] = 0.15 + maxf(a.y - 1.4, 0.3) * 0.3 * minf(beira * 1.6, 1)
					p.correnteza[i] = _corrente(gx, gz) * (0.4 + 0.9 * beira)
				if lago:
					p.agua[i] = maxf(p.agua[i], 0.2 + minf(-a.z * 0.15, 2.2))
				onde = _numero.agua
			elif minf(a.x, a.z) < 1.5:
				onde = terra
			else:
				livre[i] = int(pista[i] > 4)
			if pista[i] <= 4 and onde == terra: # a beira de capim destaca a estrada no sertão
				onde = grama
			if na_rua:
				onde = _numero.asfalto if asfalto[i] else terra
				if rio and (asfalto[i] or a.y >= 2.7): # estrada de terra passa o riacho a vau
					p.ponte[i] = 1
					if not asfalto[i]:
						onde = _numero.piso
			chao[i] = onde
	p.camadas = { chao = chao, paredes = PackedInt32Array(), moveis = PackedInt32Array(), natureza = natureza }
	p.camadas.paredes.resize(L * L)
	p.camadas.moveis.resize(L * L)
	p.bioma = BIOMAS[p.biomas[L * L / 2 + L / 2]]
	for o: Dictionary in lugares:
		_construir(p, o, aqui, pista, livre)
	_plantar(p, livre)
	if caixas.is_empty() and _sorte(p.lugar.x, p.lugar.y, 7) < OCOS[BIOMAS.find(p.bioma)]:
		_nova_zona_de_ocos(p, aqui, 1 + int(_sorte(p.lugar.x, p.lugar.y, 8) * 2.5), p.bioma.capitalize())

## Para onde o rio corre: ao longo da linha dele, sempre com o mesmo lado à esquerda.
func _corrente(x: float, z: float) -> Vector2:
	var r := _rio.get_noise_2d(x, z) + _desvio(_ate(VILA, x, z))
	return Vector2(-(_rio.get_noise_2d(x, z + 2) + _desvio(_ate(VILA, x, z + 2)) - r), _rio.get_noise_2d(x + 2, z) + _desvio(_ate(VILA, x + 2, z)) - r).normalized()

func _construir(p: Pedaco, o: Dictionary, aqui: Rect2i, pista: PackedFloat32Array, livre: PackedByteArray) -> void:
	var canto := aqui.position
	for rua: Rect2i in o.bracos:
		var r := rua.intersection(aqui)
		for z in range(r.position.y - canto.y, r.end.y - canto.y):
			for x in range(r.position.x - canto.x, r.end.x - canto.x):
				var i := z * L + x
				livre[i] = 0
				if pista[i] > RUA + 0.5:
					p.camadas.chao[i] = _numero.calcada
					p.ponte[i] = int(p.agua[i] > 0)
	for lote: Dictionary in o.lotes:
		var de: Rect2i = lote.planta.de
		var r := Rect2i(lote.em, de.size).intersection(aqui)
		if not r.has_area():
			continue
		for andar in 2:
			for nome: String in Mapa.CAMADAS:
				var fonte: PackedInt32Array = _camadas[nome]
				var alvo: PackedInt32Array
				if andar == 0:
					alvo = p.camadas[nome]
				elif p.cima.has(nome):
					alvo = p.cima[nome]
				else:
					alvo.resize(L * L)
				var usou := andar == 0
				for z in range(r.position.y, r.end.y):
					var s: int = (z - lote.em.y + de.position.y + andar * VILA.size.y) * VILA.size.x + de.position.x - lote.em.x
					var i := (z - canto.y) * L - canto.x
					for x in range(r.position.x, r.end.x):
						var id := fonte[s + x]
						if andar == 0:
							livre[i + x] = 0
							if nome == "chao" and id == _numero.grama: # o quintal é do chão do lugar
								continue
						elif id:
							usou = true
						alvo[i + x] = id
				if andar == 0: p.camadas[nome] = alvo
				elif usou or p.cima: p.cima[nome] = alvo
		for z: Dictionary in lote.planta.zonas:
			_por_zona(p, z, Vector2(z.x, z.z) - Vector2(de.position) + Vector2(lote.em), lote)
	for roca: Rect2i in o.rocas:
		var r := roca.intersection(aqui)
		for z in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var i := (z - canto.y) * L + x - canto.x
				livre[i] = 0
				p.camadas.chao[i] = _numero.terra
				p.camadas.natureza[i] = _numero.arbusto if (z - roca.position.y) % 2 and _sorte(x, z, 9) < 0.85 else 0
	for s: Array in o.soltos:
		var r: Rect2i = s[1].intersection(aqui)
		for z in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				p.camadas.moveis[(z - canto.y) * L + x - canto.x] = _numero[s[0]] if Vector2i(x, z) == s[1].position else _numero.resto
	for z: Array in o.ocos:
		_nova_zona_de_ocos(p, z[0], z[1], z[2])

func _plantar(p: Pedaco, livre: PackedByteArray) -> void:
	var x0 := p.lugar.x * L
	var z0 := p.lugar.y * L
	var natureza: PackedInt32Array = p.camadas.natureza
	# Uma árvore no máximo a cada 3 x 3 blocos, nunca encostada noutra: a mata mais fechada ainda deixa passar.
	for j in range(floori(z0 / 3.0), floori((z0 + L - 1) / 3.0) + 1):
		for i in range(floori(x0 / 3.0), floori((x0 + L - 1) / 3.0) + 1):
			var r := _sorte(i, j, 10)
			var x := i * 3 - x0 + int(r * 997) % 2
			var z := j * 3 - z0 + int(r * 1994) % 2
			if x < 0 or z < 0 or x >= L or z >= L:
				continue
			var b := z * L + x
			if livre[b] and _sorte(i, j, 11) < (ARVORES[p.biomas[b]] + 0.07 * (1 - smoothstep(0, 60, _ate(VILA, x0 + x, z0 + z)))) * 9: # a mata em volta da Vila
				natureza[b] = _numero.arvore
	for z in L:
		for x in L:
			var b := z * L + x
			if not livre[b] or natureza[b]:
				continue
			var bioma := p.biomas[b]
			var r := _sorte(x0 + x, z0 + z, 12)
			if r < ARBUSTOS[bioma]:
				natureza[b] = _numero.arbusto
			elif r < ARBUSTOS[bioma] + PEDRAS[bioma]:
				natureza[b] = _numero.pedra
			elif _mato.get_noise_2d(x0 + x + 5000, z0 + z) > MOITAS[bioma]:
				natureza[b] = _numero.moita
	p.camadas.natureza = natureza
