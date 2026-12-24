class_name Tiros
extends RefCounted
## Flechas, virotes e balas no ar. Decide no que batem; o dano nos Ocos é do Enxame.

const TPS := Regras.TPS
## Tempo que um tiro parado continua no estado, para todos verem onde bateu.
const RASTRO := TPS
## Chance de a flecha quebrar, por onde bate. No chão ela quase sempre serve de novo.
const QUEBRA := { chao = 0.05, firme = 0.3, vidro = 0.3, oco = 0.2 }

class Voo:
	var caminho: Tiro.Trajeto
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
		var v := Voo.new()
		v.caminho = Tiro.Trajeto.new(_terreno, a, forca, x, z, t.direcao)
		_voos[_proximo] = v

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
	var c := v.caminho
	var longe := Tiro.alcance(a, t.forca)
	var de := c.d
	var bateu := c.avancar(minf(longe, de + Tiro.velocidade(a, t.forca) * dt))
	for o: Dictionary in _enxame.no_caminho(c, de, c.d):
		if _acertar(t, v, a, o):
			return
	for bloco: int in c.vidros:
		vidro.call(bloco)
	if bateu:
		var p := c.ponto(c.d)
		if bateu == Tiro.Bate.VIDRO:
			vidro.call(floori(p.y) * _terreno.largura + floori(p.x))
		else:
			bater.call(p.x, p.y)
		_parar(t, v, "vidro" if bateu == Tiro.Bate.VIDRO else "firme")
	elif c.d >= longe - 0.001:
		_parar(t, v, "chao")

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
	v.caminho.d = o.d
	_parar(t, v, "oco")
	return true

func _parar(t: Estado.Disparo, v: Voo, em: String) -> void:
	var d := v.caminho.d
	t.ate = d
	t.bateu = em
	v.parou_em = _estado.tick
	var a := Tiro.arma(t.arma)
	if a.has("bala") or em == "oco" or randf() < QUEBRA[em]:
		return
	d = maxf(0.0, d - (0.0 if em == "chao" else 0.35))
	var p := v.caminho.ponto(d)
	while d > 0 and _terreno.andar(p.y) and _terreno.bloco_solido(floori(p.x), floori(p.y)): # em cima, não cai fora da casa
		d = maxf(0.0, d - 0.1)
		p = v.caminho.ponto(d)
	derrubar.call(Estado.novo_item(a.municao), p.x, p.y)

## O Oco morreu: devolve o que estava cravado nele.
func soltar(id: String) -> Array:
	var l: Array = cravadas.get(id, [])
	cravadas.erase(id)
	return l.map(func(tipo: String) -> Estado.Item: return Estado.novo_item(tipo))
