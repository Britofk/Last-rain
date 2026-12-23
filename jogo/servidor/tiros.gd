class_name Tiros
extends RefCounted
## Flechas, virotes e balas no ar. Decide no que batem; o dano nos Ocos é do Enxame.

const TPS := Regras.TPS
## Tempo que um tiro parado continua no estado, para todos verem onde bateu.
const RASTRO := TPS
## Chance de a flecha quebrar, por onde bate. No chão ela quase sempre serve de novo.
const QUEBRA := { chao = 0.05, firme = 0.3, vidro = 0.3, oco = 0.2 }

class Voo:
	var d := 0.0
	var parou_em := 0
	var furou := 0

var derrubar: Callable ## (item, x, z)
var vidro: Callable ## (bloco): quebra o vidro
var bater: Callable ## (bloco, x, z): a flecha bateu em algo firme
## Flechas cravadas em cada Oco, que caem quando ele morre: id -> [tipo]
var cravadas := {}
var _estado: Estado
var _terreno: Mapa
var _enxame: Enxame
var _voos := {}
var _proximo := 0

func _init(estado: Estado, terreno: Mapa, enxame: Enxame) -> void:
	_estado = estado
	_terreno = terreno
	_enxame = enxame

func atirar(tipo: String, x: float, z: float, direcao: float, forca: float) -> void:
	var a := Tiro.arma(tipo)
	for i: int in a.get("chumbos", 1):
		var t := Estado.Disparo.new()
		t.arma = tipo
		t.x = x
		t.z = z
		t.direcao = wrapf(direcao + randf_range(-1, 1) * a.get("espalha", 0.0), -PI, PI)
		t.forca = forca
		t.em = _estado.tick
		_proximo += 1
		_estado.tiros[_proximo] = t
		_voos[_proximo] = Voo.new()

func passo(dt: float) -> void:
	for id: int in _estado.tiros.keys():
		var t: Estado.Disparo = _estado.tiros[id]
		var v: Voo = _voos[id]
		if t.ate >= 0:
			if _estado.tick - v.parou_em >= RASTRO:
				_estado.tiros.erase(id)
				_voos.erase(id)
			continue
		_avancar(t, v, dt)

func _avancar(t: Estado.Disparo, v: Voo, dt: float) -> void:
	var a := Tiro.arma(t.arma)
	var longe := Tiro.alcance(a, t.forca)
	var ate := minf(longe, v.d + Tiro.velocidade(a, t.forca) * dt)
	var vidros := []
	var fim := Tiro.trecho(_terreno, a, t.forca, t.x, t.z, t.direcao, v.d, ate, vidros)
	for o: Dictionary in _enxame.no_caminho(t.x, t.z, t.direcao, v.d, fim[0], func(d: float) -> float: return Tiro.altura(a, t.forca, d)):
		if _acertar(t, v, a, o):
			return
	for bloco: int in vidros:
		vidro.call(bloco)
	v.d = fim[0]
	if fim[1]:
		var p := _ponto(t, v.d)
		if fim[1] == Tiro.Bate.VIDRO:
			vidro.call(floori(p.y) * _terreno.largura + floori(p.x))
		else:
			bater.call(p.x, p.y)
		_parar(t, v, "vidro" if fim[1] == Tiro.Bate.VIDRO else "firme")
	elif v.d >= longe - 0.001:
		_parar(t, v, "chao")

static func _ponto(t: Estado.Disparo, d: float) -> Vector2:
	return Vector2(t.x + sin(t.direcao) * d, t.z + cos(t.direcao) * d)

## Fere o Oco. Verdadeiro se o tiro ficou nele.
func _acertar(t: Estado.Disparo, v: Voo, a: Dictionary, o: Dictionary) -> bool:
	var dano := Tiro.dano(a, t.forca, o.d)
	if o.centro and t.forca >= 0.9 and not a.has("chumbos"):
		dano *= Tiro.NA_CABECA
	var corpo: Estado.Oco = _estado.ocos.get(o.id)
	if not a.has("bala") and randf() >= QUEBRA.oco: # antes do dano: se ele morrer agora, a flecha cai junto
		cravadas.get_or_add(o.id, []).append(a.municao)
		corpo.flechas = cravadas[o.id].size()
	_enxame.alvejar(o.id, t.x, t.z, { dano = dano, empurrao = a.empurrao, derruba = a.has("chumbos") and o.d < 3.5 })
	v.furou += 1
	if v.furou <= a.get("fura", 0):
		return false
	v.d = o.d
	_parar(t, v, "oco")
	return true

func _parar(t: Estado.Disparo, v: Voo, em: String) -> void:
	t.ate = v.d
	t.bateu = em
	v.parou_em = _estado.tick
	var a := Tiro.arma(t.arma)
	if a.has("bala") or em == "oco" or randf() < QUEBRA[em]:
		return
	var p := _ponto(t, maxf(0.0, v.d - (0.0 if em == "chao" else 0.35)))
	derrubar.call(Estado.novo_item(a.municao), p.x, p.y)

## O Oco morreu: devolve o que estava cravado nele.
func soltar(id: String) -> Array:
	var l: Array = cravadas.get(id, [])
	cravadas.erase(id)
	return l.map(func(tipo: String) -> Estado.Item: return Estado.novo_item(tipo))
