class_name Mapa
extends RefCounted
## Mapa do Tiled e as contas de colisão e visão. Cada mundo usa uma cópia (ver "terreno"), porque portas e janelas mudam.

const CAMADAS := ["chao", "paredes", "moveis", "natureza"]
## O Tiled guarda giro e espelhamento nos bits altos do número da peça.
const SEM_GIRO := 0x0fffffff
## Meia espessura das paredes finas, em metros.
const MEIA_PAREDE := 0.1

## Mapas do jogo. O de teste continua para os testes e para os mundos guardados antes da Vila.
const NOMES := ["vila", "teste"]

var nome := ""
var largura := 0
var fundo := 0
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
	return m

static func _props(o: Dictionary) -> Dictionary:
	var r := {}
	for p: Dictionary in o.get("properties", []):
		r[p.name] = p.value
	return r

func dimensionar(l: int, f: int) -> void:
	largura = l
	fundo = f
	solido.resize(l * f); pulavel.resize(l * f); opaco.resize(l * f); fina.resize(l * f); moita.resize(l * f); vidro.resize(l * f)

## Cópia em que portas e janelas podem mudar, todas fechadas.
func terreno() -> Mapa:
	var t := Mapa.new()
	t.nome = nome; t.largura = largura; t.fundo = fundo; t.pecas = pecas; t.camadas = camadas; t.zonas = zonas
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

## O corpo (um quadrado de lado 2 × raio) cabe nesta posição?
func cabe(x: float, z: float, raio := Regras.RAIO_CORPO) -> bool:
	for bz in range(floori(z - raio), floori(z + raio) + 1):
		for bx in range(floori(x - raio), floori(x + raio) + 1):
			if bx < 0 or bz < 0 or bx >= largura or bz >= fundo:
				return false
			var i := bz * largura + bx
			if solido[i] and not (fina[i] and not _toca_fina(bx, bz, x, z, raio)):
				return false
	return true

## Um corpo deste raio consegue ir em linha reta de um ponto ao outro?
func linha_livre(x0: float, z0: float, x1: float, z1: float, raio := Regras.RAIO_CORPO) -> bool:
	var n := ceili(Vector2(x1 - x0, z1 - z0).length() / 0.25)
	for i in range(1, n + 1):
		if not cabe(x0 + (x1 - x0) * i / n, z0 + (z1 - z0) * i / n, raio):
			return false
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
