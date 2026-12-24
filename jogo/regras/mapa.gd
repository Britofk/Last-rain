class_name Mapa
extends RefCounted
## Mapa do Tiled e as contas de colisão e visão. Cada mundo usa uma cópia (ver "terreno"), porque portas e janelas mudam.

const CAMADAS := ["chao", "paredes", "moveis", "natureza"]
## O Tiled guarda giro e espelhamento nos bits altos do número da peça.
const SEM_GIRO := 0x0fffffff
## Meia espessura das paredes finas, em metros.
const MEIA_PAREDE := 0.1
## Para onde cada escada sobe. O número guardado em "degrau" é a posição aqui; 0 é bloco comum.
const ESCADAS := ["", "escada_l", "escada_o", "escada_s", "escada_n"]
const SOBE := [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
## Diferença de altura em que dois corpos em andares diferentes ainda se alcançam, no alto da escada.
const AO_ALCANCE := 1.3

## Mapas do jogo. O de teste continua para os testes e para os mundos guardados antes da Vila.
const NOMES := ["vila", "teste"]

var nome := ""
var largura := 0
var fundo := 0
## O andar de cima fica na mesma grade, mais abaixo no desenho: o bloco (x, z) dele é (x, z + fundo_andar).
## Assim parede, porta, móvel, visão e caminho funcionam igual nos dois. Num mapa sem andares é igual a "fundo".
var fundo_andar := 0
## Número da peça -> { tipo, bloqueia, fina, esconde, pulavel, bloqueia_visao, interacao, tabela_de_saque }.
var pecas := {}
var camadas := {}
## { nome, tipo, x, z, largura, fundo, quantidade, cor, props }, em blocos.
var zonas: Array[Dictionary] = []
## Um valor por bloco, no índice z * largura + x.
var solido := PackedByteArray()
var pulavel := PackedByteArray()
var opaco := PackedByteArray()
var fina := PackedByteArray()
var moita := PackedByteArray()
## Janela fechada só com vidro: quebra com um tiro (ver Movel.aplicar).
var vidro := PackedByteArray()
## Blocos de escada: para onde ela sobe (ver SOBE). No andar de cima, os mesmos blocos são o vão.
var degrau := PackedByteArray()
## Bloco de escada -> [ponto baixo da escada no andar de baixo, comprimento].
var _escadas := {}
## Blocos por onde se entra nas escadas: o do pé, embaixo, e o do patamar, em cima. Precisam ficar livres.
var _acessos := {}
## Baús e fogueiras feitos pelos jogadores: bloco -> tipo.
var construidos := {}

static func abrir(qual: String) -> Mapa:
	return carregar("res://mapas/%s.tmj" % qual)

static func carregar(caminho := "res://mapas/teste.tmj") -> Mapa:
	var tiled: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(caminho))
	var conjunto: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(caminho.get_base_dir().path_join(tiled.tilesets[0].source)))
	var m := ler(tiled, conjunto)
	m.nome = caminho.get_file().get_basename()
	return m

static func ler(tiled: Dictionary, conjunto: Dictionary) -> Mapa:
	var m := Mapa.new()
	m.dimensionar(int(tiled.width), int(tiled.height))
	m.fundo_andar = int(_props(tiled).get("andar", m.fundo))
	var primeiro := int(tiled.tilesets[0].get("firstgid", 1))
	for t: Dictionary in conjunto.get("tiles", []):
		var p := _props(t)
		m.pecas[int(t.id) + primeiro] = {
			tipo = t.get("type", t.get("class", "")), bloqueia = p.get("bloqueia", false), fina = p.get("fina", false), esconde = p.get("esconde", false),
			pulavel = p.get("pulavel", false), bloqueia_visao = p.get("bloqueia_visao", false), interacao = p.get("interacao", ""), tabela_de_saque = p.get("tabela_de_saque", ""),
		}
	for camada: Dictionary in tiled.layers:
		if camada.name == "zonas":
			for o: Dictionary in camada.objects:
				var p := _props(o)
				var px := float(tiled.tilewidth)
				m.zonas.append({ nome = o.name, tipo = o.get("type", o.get("class", "")), x = o.x / px, z = o.y / px, largura = o.width / px, fundo = o.height / px,
					quantidade = int(p.get("quantidade", 0)), cor = str(p.get("cor", "#cdbb97")), props = p })
		elif camada.name in CAMADAS:
			assert(camada.data is Array and camada.data.size() == m.largura * m.fundo, "Camada \"%s\" inválida: no Tiled, use o formato CSV e mapa de tamanho fixo." % camada.name)
			var ids := PackedInt32Array()
			for gid: float in camada.data:
				ids.append(int(gid) & SEM_GIRO)
			m.camadas[camada.name] = ids
	for nome: String in CAMADAS:
		assert(m.camadas.has(nome), "O mapa não tem a camada \"%s\"." % nome)
		for i in m.largura * m.fundo:
			var id: int = m.camadas[nome][i]
			if not id:
				continue
			assert(m.pecas.has(id), "Peça %d desconhecida na camada \"%s\"." % [id, nome])
			var p: Dictionary = m.pecas[id]
			if p.bloqueia:
				# Duas peças no mesmo bloco: só dá para pular se todas deixarem.
				m.pulavel[i] = 1 if p.pulavel and (not m.solido[i] or m.pulavel[i]) else 0
				m.solido[i] = 1
			if p.bloqueia_visao: m.opaco[i] = 1
			if p.fina: m.fina[i] = 1
			if p.esconde: m.moita[i] = 1
			if p.tipo.begins_with("escada_"): m.degrau[i] = ESCADAS.find(p.tipo)
	m._subir_andares()
	return m

## Onde não há piso no andar de cima não se pisa, nem na primeira fileira dele, que na grade encosta no fim do térreo.
## As escadas são medidas uma vez.
func _subir_andares() -> void:
	for i in range(fundo_andar * largura, fundo * largura):
		if (not camadas.chao[i] and not degrau[i]) or i < (fundo_andar + 1) * largura:
			solido[i] = 1
	for i in degrau.size():
		if degrau[i] and not _escadas.has(i):
			var passo := _para(degrau[i])
			if degrau[i - passo] == degrau[i]:
				continue
			var blocos := [i]
			while degrau[blocos[-1] + passo] == degrau[i]:
				blocos.append(blocos[-1] + passo)
			var d := Vector2(SOBE[degrau[i]])
			var pe := Vector2(i % largura + 0.5, i / largura % fundo_andar + 0.5) - d / 2
			for b: int in blocos:
				_escadas[b] = [pe, float(blocos.size())]
			_acessos[blocos[-1] + passo if i >= fundo_andar * largura else i - passo] = true

## Quanto muda o número do bloco a cada passo escada acima.
func _para(sentido: int) -> int:
	return SOBE[sentido].x + SOBE[sentido].y * largura

static func _props(o: Dictionary) -> Dictionary:
	var r := {}
	for p: Dictionary in o.get("properties", []):
		r[p.name] = p.value
	return r

func dimensionar(l: int, f: int) -> void:
	largura = l
	fundo = f
	fundo_andar = f
	degrau.resize(l * f)
	solido.resize(l * f); pulavel.resize(l * f); opaco.resize(l * f); fina.resize(l * f); moita.resize(l * f); vidro.resize(l * f)

## Cópia em que portas e janelas podem mudar, todas fechadas.
func terreno() -> Mapa:
	var t := Mapa.new()
	t.nome = nome; t.largura = largura; t.fundo = fundo; t.fundo_andar = fundo_andar; t.degrau = degrau; t._escadas = _escadas; t._acessos = _acessos; t.pecas = pecas; t.camadas = camadas; t.zonas = zonas
	t.solido = solido.duplicate(); t.pulavel = pulavel.duplicate(); t.opaco = opaco.duplicate(); t.fina = fina; t.moita = moita; t.vidro = vidro.duplicate()
	for o in Movel.listar(self):
		o.aplicar(t, 0)
	return t

func construir(bloco: int, o_que: String) -> void:
	construidos[bloco] = o_que
	solido[bloco] = 1

func demolir(bloco: int) -> void:
	if construidos.erase(bloco):
		solido[bloco] = 0

## Tipo da peça de uma camada, ou "" fora do mapa.
func tipo(camada: String, x: int, z: int) -> String:
	if x < 0 or z < 0 or x >= largura or z >= fundo:
		return ""
	if camada == "moveis" and construidos.has(z * largura + x):
		return construidos[z * largura + x]
	var id: int = camadas[camada][z * largura + x]
	return pecas[id].tipo if id else ""

func bloco_solido(bx: int, bz: int) -> bool:
	return bx < 0 or bz < 0 or bx >= largura or bz >= fundo or solido[bz * largura + bx] == 1

func _e_fina(bx: int, bz: int) -> bool:
	return bx >= 0 and bz >= 0 and bx < largura and bz < fundo and fina[bz * largura + bx] == 1

## O quadrado de meio lado r em (x, z) encosta na parede fina deste bloco?
func _toca_fina(bx: int, bz: int, x: float, z: float, r: float) -> bool:
	var dx := x - bx - 0.5
	var dz := z - bz - 0.5
	var e := MEIA_PAREDE + r
	var perto_x := absf(dx) < e
	var perto_z := absf(dz) < e
	if perto_x and perto_z:
		return true
	# Braços da parede até os blocos vizinhos que também são parede.
	if perto_z and _e_fina(bx + 1 if dx > 0 else bx - 1, bz):
		return true
	return perto_x and _e_fina(bx, bz + 1 if dz > 0 else bz - 1)

# ---------- andares e escadas ----------

## 0 no térreo, 1 no andar de cima.
func andar(z: float) -> int:
	return 1 if z >= fundo_andar and fundo > fundo_andar else 0

func _sentido(x: float, z: float) -> int:
	return degrau[floori(z) * largura + floori(x)] if x >= 0 and z >= 0 and x < largura and z < fundo else 0

func na_escada(x: float, z: float) -> bool:
	return _sentido(x, z) > 0

## Quanto da escada já foi subido neste ponto, de 0 a 1; -1 fora dela.
func subida(x: float, z: float) -> float:
	if not _sentido(x, z):
		return -1.0
	var i := floori(z) * largura + floori(x)
	var e: Array = _escadas[i]
	return clampf((Vector2(x, z - andar(z) * fundo_andar) - e[0]).dot(Vector2(SOBE[degrau[i]])) / e[1], 0, 1)

## Está na escada ou no bloco por onde se entra nela? Ali não se pula, não se passa por cima de nada e não se constrói.
func junto_da_escada(x: float, z: float) -> bool:
	return not _escadas.is_empty() and (na_escada(x, z) or _acessos.has(floori(z) * largura + floori(x)))

## Para que lado fica um ponto, visto de cima, no ângulo de "direcao".
func angulo(x0: float, z0: float, x1: float, z1: float) -> float:
	return atan2(x1 - x0, z1 - z0 + (andar(z0) - andar(z1)) * fundo_andar)

## Quanto o ponto (fx, fz) avançou ao longo da escada em que está (x, z): até 0, antes do pé; de 1 em diante, além do alto.
func ao_longo(x: float, z: float, fx: float, fz: float) -> float:
	var i := floori(z) * largura + floori(x)
	var e: Array = _escadas[i]
	return (Vector2(fx, fz - andar(z) * fundo_andar) - e[0]).dot(Vector2(SOBE[degrau[i]])) / e[1]

## De (x, z), na escada, para (fx, fz), fora dela: é pela ponta por onde se passa naquele andar?
func de_ponta(x: float, z: float, fx: float, fz: float) -> bool:
	var k := ao_longo(x, z, fx, fz)
	return k >= 1 if andar(z) else k <= 0

## Altura do chão neste ponto, em metros.
func altura(x: float, z: float) -> float:
	var k := subida(x, z)
	return (andar(z) if k < 0 else k) * Regras.ALTURA_ANDAR

## Onde este ponto aparece na tela: o andar de cima volta para cima da casa dele.
func no_mundo(x: float, z: float) -> Vector3:
	return Vector3(x, altura(x, z), z - andar(z) * fundo_andar)

## Direção e distância de um ponto a outro, como se vê de cima, mesmo em andares diferentes.
func rumo(x0: float, z0: float, x1: float, z1: float) -> Vector2:
	return Vector2(x1 - x0, z1 - z0 + (andar(z0) - andar(z1)) * fundo_andar)

## Distância para o som e para o que se faz à toa: vista de cima, mais o que o piso abafa.
func longe(x0: float, z0: float, x1: float, z1: float) -> float:
	if fundo == fundo_andar:
		return Vector2(x1 - x0, z1 - z0).length()
	return rumo(x0, z0, x1, z1).length() + Regras.PISO_ABAFA * absf(altura(x0, z0) - altura(x1, z1)) / Regras.ALTURA_ANDAR

## Os dois pontos estão quase na mesma altura?
func mesma_altura(x0: float, z0: float, x1: float, z1: float) -> bool:
	return fundo == fundo_andar or absf(altura(x0, z0) - altura(x1, z1)) <= AO_ALCANCE

## O que está sobre o vão, no andar de cima, na verdade está na escada.
func assentar(x: float, z: float) -> Vector2:
	return Vector2(x, z - fundo_andar if andar(z) and na_escada(x, z) else z)

## Meio do bloco mais próximo, no mesmo andar, que "serve" (recebe x e z do bloco); Vector2.INF se não há.
func lugar_perto(x: float, z: float, serve: Callable) -> Vector2:
	var melhor := Vector2.INF
	var menor := INF
	var b := Vector2i(floori(x), floori(z))
	for r in maxi(largura, fundo_andar):
		if r - 1 > menor:
			break
		for j in range(-r, r + 1):
			for i in (range(-r, r + 1) if absi(j) == r else [-r, r]):
				var p := Vector2(b.x + i + 0.5, b.y + j + 0.5)
				var d := p.distance_to(Vector2(x, z))
				if d < menor and p.x > 0 and p.y > 0 and p.x < largura and p.y < fundo and andar(p.y) == andar(z) and serve.call(b.x + i, b.y + j):
					menor = d
					melhor = p
	return melhor

## Dois pontos nas contas do mesmo andar: [x0, z0, x1, z1]. Vazio se um está bem acima do outro.
func juntar(x0: float, z0: float, x1: float, z1: float) -> PackedFloat64Array:
	var a := andar(z0)
	var b := andar(z1)
	if a == b:
		return [x0, z0, x1, z1]
	if absf(altura(x0, z0) - altura(x1, z1)) > AO_ALCANCE:
		return []
	return [x0, z0 + (maxi(a, b) - a) * fundo_andar, x1, z1 + (maxi(a, b) - b) * fundo_andar]

## Quem sai pelo alto da escada passa para o andar de cima; quem entra por ali, para o de baixo. Devolve quanto somar a z.
func troca_de_andar(x0: float, z0: float, x1: float, z1: float) -> float:
	if not _escadas:
		return 0.0
	var de := _sentido(x0, z0)
	var para := _sentido(x1, z1)
	if de and not para and andar(z0) == 0 and Vector2(SOBE[de]).dot(Vector2(x1 - x0, z1 - z0)) > 0:
		return fundo_andar
	if para and not de and andar(z0) == 1:
		return -fundo_andar
	return 0.0

func _barra(bx: int, bz: int, x: float, z: float, raio: float) -> bool:
	if bx < 0 or bz < 0 or bx >= largura or bz >= fundo:
		return true
	var i := bz * largura + bx
	return solido[i] == 1 and not (fina[i] and not _toca_fina(bx, bz, x, z, raio))

## Com o centro na escada: os lados barram; as pontas dão para o pé, embaixo, e para o patamar, em cima.
func _cabe_na_escada(x: float, z: float, raio: float) -> bool:
	var s := _sentido(x, z)
	var d := Vector2(SOBE[s])
	var lado := Vector2(-d.y, d.x) * raio
	for k: float in [-1, 1]:
		if _sentido(x + lado.x * k, z + lado.y * k) != s:
			return false
	var ponta := d * raio * (1 if andar(z) else -1)
	for k: float in [-1, 1]:
		var p := Vector2(x, z) + ponta + lado * k
		if _sentido(p.x, p.y) != s and _barra(floori(p.x), floori(p.y), x, z, raio):
			return false
	return true

## Com o centro fora: só se entra de frente, pelo pé no térreo ou pelo patamar no andar de cima.
func _de_frente(bx: int, bz: int, x: float, z: float, raio: float) -> bool:
	var s := degrau[bz * largura + bx]
	var d := Vector2(SOBE[s])
	if (Vector2(x - bx - 0.5, z - bz - 0.5).dot(d) > 0) != (andar(bz) == 1):
		return false
	for k: float in [-raio, raio]:
		if (_sentido(bx + 0.5, z + k) if d.x else _sentido(x + k, bz + 0.5)) != s:
			return false
	return true

## O corpo (um quadrado de lado 2 × raio) cabe nesta posição?
func cabe(x: float, z: float, raio := Regras.RAIO_CORPO) -> bool:
	var tem_escada := not _escadas.is_empty()
	if tem_escada and _sentido(x, z):
		return _cabe_na_escada(x, z, raio)
	for bz in range(floori(z - raio), floori(z + raio) + 1):
		for bx in range(floori(x - raio), floori(x + raio) + 1):
			if bx < 0 or bz < 0 or bx >= largura or bz >= fundo:
				return false
			var i := bz * largura + bx
			if tem_escada and degrau[i] and not _de_frente(bx, bz, x, z, raio):
				return false
			if solido[i] and not (fina[i] and not _toca_fina(bx, bz, x, z, raio)):
				return false
	return not solido[floori(z) * largura + floori(x)] or raio < Regras.RAIO_CORPO or not _numa_fresta(x, z)

## Entre uma parede e a cerca vizinha sobra uma fresta de 20 cm sem nenhum bloco livre ao lado: nenhum caminho chega ali,
## então ninguém pode pular para lá e ficar a salvo. Só para pontos num bloco ocupado.
func _numa_fresta(x: float, z: float) -> bool:
	var bx := floori(x)
	var bz := floori(z)
	if not bloco_solido(bx + (1 if x > bx + 0.5 else -1), bz) or not bloco_solido(bx, bz + (1 if z > bz + 0.5 else -1)):
		return false
	var b := bloco_livre(x, z)
	return bloco_solido(b.x, b.y)

## Um corpo deste raio consegue ir em linha reta de um ponto ao outro?
func linha_livre(x0: float, z0: float, x1: float, z1: float, raio := Regras.RAIO_CORPO) -> bool:
	if andar(z0) != andar(z1):
		return false
	var n := ceili(Vector2(x1 - x0, z1 - z0).length() / 0.25)
	for i in range(1, n + 1):
		if not cabe(x0 + (x1 - x0) * i / n, z0 + (z1 - z0) * i / n, raio):
			return false
	if _escadas and raio < 0.15: # fino demais para "cabe" notar o lado da escada entre um ponto e outro
		var a := Vector2(x0, z0)
		for i in range(1, n + 1):
			var b := Vector2(x0 + (x1 - x0) * i / n, z0 + (z1 - z0) * i / n)
			if na_escada(a.x, a.y) != na_escada(b.x, b.y) and not (de_ponta(a.x, a.y, b.x, b.y) if na_escada(a.x, a.y) else de_ponta(b.x, b.y, a.x, a.y)):
				return false
			a = b
	return true

## Bloco livre que representa uma posição. Quem está encostado numa parede fina está dentro do bloco dela;
## aqui vale o bloco vizinho do lado certo da parede.
func bloco_livre(x: float, z: float) -> Vector2i:
	var b := Vector2i(floori(x), floori(z))
	if not bloco_solido(b.x, b.y):
		return b
	var melhor := b
	var d := INF
	for j in range(-1, 2):
		for i in range(-1, 2):
			var k := Vector2(b.x + i + 0.5 - x, b.y + j + 0.5 - z).length()
			if k < d and not bloco_solido(b.x + i, b.y + j) and linha_livre(x, z, b.x + i + 0.5, b.y + j + 0.5, 0.05):
				d = k
				melhor = Vector2i(b.x + i, b.y + j)
	return melhor

## Dá para enxergar de um ponto ao outro? Só parede e porta fechada tapam.
func visao_livre(x0: float, z0: float, x1: float, z1: float) -> bool:
	if andar(z0) != andar(z1): # só pela escada, com um quase na altura do outro
		var j := juntar(x0, z0, x1, z1)
		if j.is_empty():
			return false
		z0 = j[1]
		z1 = j[3]
	var n := ceili(Vector2(x1 - x0, z1 - z0).length() / 0.1)
	for i in range(1, n):
		var x := x0 + (x1 - x0) * i / n
		var z := z0 + (z1 - z0) * i / n
		var bx := floori(x)
		var bz := floori(z)
		if bx < 0 or bz < 0 or bx >= largura or bz >= fundo:
			continue
		var b := bz * largura + bx
		if opaco[b] == 1 and not (fina[b] and not _toca_fina(bx, bz, x, z, 0.0)):
			return false
	return true

func na_moita(x: float, z: float) -> bool:
	var bx := floori(x)
	var bz := floori(z)
	return bx >= 0 and bz >= 0 and bx < largura and bz < fundo and moita[bz * largura + bx] == 1

static func dentro_da_zona(o: Dictionary, x: float, z: float) -> bool:
	return x >= o.x and x < o.x + o.largura and z >= o.z and z < o.z + o.fundo
