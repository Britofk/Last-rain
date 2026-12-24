class_name Cenario
extends Node3D
## O mundo parado: chão, água, casas, móveis e plantas. Carrega só os pedaços do mapa perto da tela.

## Alcance de carregamento em chunks, para cada lado do centro da tela.
const ALCANCE := 2
const TC := Regras.TAMANHO_CHUNK
## Vizinhos na ordem de preferência para encostar um móvel, com o giro que o deixa de costas para a parede.
const COSTAS := [[0, -1, 0.0], [-1, 0, PI / 2], [0, 1, PI], [1, 0, -PI / 2]]
## Móveis que não procuram parede para encostar.
const SOLTOS := ["hidrante", "caixa", "barraca", "fogueira", "barril", "caixote", "tora", "lenha", "placa", "abajur", "mesa", "centro", "balcao_loja", "guarda_sol", "jardineira"]
## Móveis virados para outro: quem senta na sala olha a televisão.
const OLHA := { sofa = "tv", poltrona = "tv", banco_igreja = "altar", carteira = "lousa", mesinha = "lousa" }
## Árvores: modelo e escala. Pinheiros dominam a mata; perto das casas, árvores de copa larga.
const MATA := [["Pine_1", 0.95], ["Pine_2", 0.95], ["Pine_3", 0.85], ["Pine_4", 0.95], ["CommonTree_1", 0.78], ["CommonTree_3", 0.72], ["CommonTree_4", 0.8]]
## Na Vila, mata de copa larga e um ipê aqui e ali: pinheiro e árvore de outono não são daqui.
const BRASIL := [["CommonTree_1", 0.85], ["CommonTree_2", 0.88], ["CommonTree_3", 0.8], ["CommonTree_4", 0.88], ["CommonTree_5", 0.85]]
const QUINTAL := [["CommonTree_1", 0.8], ["CommonTree_2", 0.85], ["CommonTree_3", 0.72], ["CommonTree_5", 0.8], ["TwistedTree_1", 0.4], ["TwistedTree_3", 0.38]]

## Partes de móveis e de prédios que só barram a passagem: o desenho vem de outra peça.
const INVISIVEIS := ["resto", "estorvo", "mureta", "predio"]
const LADOS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var mapa: Mapa
## Paredes, portas e janelas como estão agora.
var terreno: Mapa
var esquadrias := Esquadrias.new()
var _casas := Casas.new()
var _chao: Chao
var _pecas: Dictionary
var _plantas: Dictionary
var _chunks := {}
var _construidos := {}
## Luzes do pedaço em montagem.
var _lote_luzes: Array[Node3D] = []
## Tapetes, quadros e outros objetos soltos do mapa, por bloco.
var _enfeites := {}
var _agua := PackedVector2Array()
## Lotes do pedaço em montagem: tipo -> lista de [Transform3D, Color].
var _lote_pecas := {}
var _lote_plantas := {}

func montar(m: Mapa, objetos: Dictionary[String, ArrayMesh], para_sol: Vector3, para_camera: Vector3) -> void:
	mapa = m
	terreno = m.terreno()
	_pecas = Pecas.montar(objetos)
	_plantas = Pecas.plantas()
	for e in m.zonas:
		if e.tipo == "enfeite" and _pecas.has(str(e.props.get("modelo"))):
			_enfeites.get_or_add(Vector2i(floori(e.x + e.largura / 2), floori(e.z + e.fundo / 2)), []).append(e)
	_chao = Chao.new(m)
	_casas.montar(m, objetos)
	esquadrias.montar(m, objetos, _casas)
	for z in m.zonas:
		if z.tipo == "interior" and m.andar(z.z):
			_mobiliar_andar(z)
	for i in m.fundo_andar * m.largura: # um bloco em cada nove basta
		var b := Vector2i(i % m.largura, i / m.largura)
		if b.x % 3 == 0 and b.y % 3 == 0 and m.tipo("chao", b.x, b.y) == "agua":
			_agua.append(Vector2(b) + Vector2(0.5, 0.5))
	add_child(_casas)
	add_child(esquadrias)
	var agua := _chao.superficie(para_sol, para_camera)
	if agua:
		add_child(agua)

## Baú ou fogueira feito por alguém; "" tira.
func mudar_construcao(bloco: int, tipo: String) -> void:
	if _construidos.has(bloco):
		_construidos[bloco].queue_free()
		_construidos.erase(bloco)
		terreno.demolir(bloco)
	if not tipo:
		return
	terreno.construir(bloco, tipo)
	var no := Node3D.new()
	var onde := Vector2(bloco % mapa.largura + 0.5, bloco / mapa.largura + 0.5)
	no.position = Vector3(onde.x, 0, onde.y)
	for p: Pecas.Parte in _pecas[tipo]:
		var m := MeshInstance3D.new()
		m.mesh = p.malha
		m.material_override = p.material
		no.add_child(m)
	if tipo == "fogueira":
		no.add_child(Tempo.fogo(Vector3.ZERO))
	var em_cima := _casas.andar_em(onde.x, onde.y)
	(em_cima if em_cima else self).add_child(no)
	_construidos[bloco] = no

## Tudo como no começo, para o próximo mundo.
func limpar() -> void:
	for bloco: int in esquadrias.pecas:
		mudar_objeto(bloco, 0)
	for bloco: int in _construidos.keys():
		mudar_construcao(bloco, "")

func mudar_objeto(bloco: int, estado: int, tabuas := 0) -> void:
	var o := esquadrias.obter(bloco)
	if o:
		o.aplicar(terreno, estado, tabuas)
		esquadrias.mudar(bloco, estado)
		esquadrias.pregar(bloco, tabuas)

## O que está neste ponto do mapa pode aparecer? No andar de cima, só enquanto ele está à vista. O térreo a própria casa encobre.
func a_vista(x: float, z: float) -> bool:
	return not mapa.andar(z) or mapa.na_escada(x, z) or _casas.a_vista(x, z)

## Metros até a água mais próxima, para o som dela.
func ate_a_agua(p: Vector2) -> float:
	var d := 99.0
	for a in _agua:
		d = minf(d, p.distance_to(a))
	return d

## Nome do chão num ponto, para o som dos passos.
func solo(x: float, z: float) -> String:
	return "moita" if mapa.na_moita(x, z) else "piso" if mapa.na_escada(x, z) else mapa.tipo("chao", floori(x), floori(z))

## Mantém só os pedaços em volta do centro da tela e atualiza telhados e recortes pelo jogador. "jogador" é um ponto do mapa; "centro", da cena.
## Devolve se ele está debaixo de um teto.
func atualizar(jogador: Vector2, centro: Vector2) -> bool:
	var c := Vector2i((centro / TC).floor())
	for k: Vector2i in _chunks.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > ALCANCE + 1:
			_chunks[k].queue_free()
			_chunks.erase(k)
	for b in range(c.y - ALCANCE, c.y + ALCANCE + 1):
		for a in range(c.x - ALCANCE, c.x + ALCANCE + 1):
			var k := Vector2i(a, b)
			if not _chunks.has(k):
				_chunks[k] = _pedaco(a, b)
				add_child(_chunks[k])
	var vista := _casas.atualizar(jogador.x, jogador.y)
	var casa: Dictionary = vista.casa
	RenderingServer.global_shader_parameter_set("piso", vista.piso)
	RenderingServer.global_shader_parameter_set("dentro", 1.0 if casa else 0.3 if vista.onde else 0.0) # 0,3: numa laje, sem paredes nem teto
	if vista.onde:
		var o: Dictionary = vista.onde
		RenderingServer.global_shader_parameter_set("interior", Vector4(o.x, o.z, o.x + o.largura, o.z + o.fundo))
	return not casa.is_empty()

## Sorteio fixo por bloco: todos os jogadores veem o mesmo cenário.
static func _acaso(x: int, z: int, s := 0) -> float:
	return fposmod(sin(x * 127.1 + z * 311.7 + s * 74.7) * 43758.5453, 1.0)

func _por(tipo: String, x: float, z: float, giro := 0.0, y := 0.0) -> void:
	if not _pecas.has(tipo):
		push_warning("Peça sem modelo 3D: " + tipo)
		return
	_lote_pecas.get_or_add(tipo, []).append([Geo.posta(x, y, z, giro), Color.WHITE])

## Planta com giro, tamanho e tom sorteados para o bloco.
func _plantar(tipo: String, x: int, z: int, escala: float, s: int, tom := "#d8dcc4", solta := 0.0, luz := 1.0) -> void:
	var claro := pow(luz * (0.82 + _acaso(x, z, s + 3) * 0.3), 1 / 2.2)
	var cor := Color(tom)
	var t := Geo.posta(x + 0.5 + (_acaso(x, z, s) - 0.5) * solta, 0, z + 0.5 + (_acaso(x, z, s + 1) - 0.5) * solta, _acaso(x, z, s + 2) * TAU)
	t.basis = t.basis.scaled(Vector3.ONE * escala * (0.85 + _acaso(x, z, s + 4) * 0.35))
	_lote_plantas.get_or_add(tipo, []).append([t, Color(cor.r * claro, cor.g * claro, cor.b * claro)])

func _pedaco(a: int, b: int) -> Node3D:
	_lote_pecas = {}
	_lote_plantas = {}
	_lote_luzes = []
	for z in range(b * TC, (b + 1) * TC):
		for x in range(a * TC, (a + 1) * TC):
			_bloco(x, z)
	var no := Node3D.new()
	no.add_child(_chao.pedaco(a * TC, b * TC, TC))
	_descarregar(no)
	return no

## O andar de cima de uma casa: piso, móveis e a grade em volta do vão. Fica pronto desde o começo, escondido.
func _mobiliar_andar(zona: Dictionary) -> void:
	_lote_pecas = {}
	_lote_plantas = {}
	_lote_luzes = []
	var vao := func(x: int, z: int) -> bool: return mapa.na_escada(x, z) or (Mapa.dentro_da_zona(zona, x, z) and not zona.props.has("aberto") and mapa.tipo("chao", x, z) == "")
	for z in range(int(zona.z), int(zona.z + zona.fundo)):
		for x in range(int(zona.x), int(zona.x + zona.largura)):
			_conteudo(x, z)
			if vao.call(x, z) or mapa.tipo("chao", x, z) == "" or mapa.tipo("paredes", x, z) in ["parede", "janela"]:
				continue
			for d: Vector2i in LADOS:
				if vao.call(x + d.x, z + d.y) and not (mapa.na_escada(x + d.x, z + d.y) and mapa.de_ponta(x + d.x + 0.5, z + d.y + 0.5, x + 0.5, z + 0.5)):
					_por("guarda_corpo", x + 0.5 + d.x * 0.45, z + 0.5 + d.y * 0.45, PI / 2 if d.x else 0.0)
	var no := _casas.andar_em(zona.x, zona.z)
	if not zona.props.has("aberto"): # a laje já vem com o piso
		no.add_child(_chao.piso(zona))
	_descarregar(no)

## Põe no nó o que o lote juntou.
func _descarregar(no: Node3D) -> void:
	for l in _lote_luzes:
		no.add_child(l)
	for par: Array in [[_lote_pecas, _pecas], [_lote_plantas, _plantas]]:
		for tipo: String in par[0]:
			var itens: Array = par[0][tipo]
			for p: Pecas.Parte in par[1][tipo]:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = p.malha
				mm.instance_count = itens.size()
				for i in itens.size():
					mm.set_instance_transform(i, itens[i][0])
					mm.set_instance_color(i, itens[i][1])
				var malha := MultiMeshInstance3D.new()
				malha.multimesh = mm
				malha.material_override = p.material
				if not p.sombra:
					malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				no.add_child(malha)

## Além da borda o mapa continua em mata fechada, só para os olhos: ninguém chega lá.
func _alem(x: int, z: int) -> void:
	var solo_perto := mapa.tipo("chao", clampi(x, 0, mapa.largura - 1), clampi(z, 0, mapa.fundo_andar - 1))
	if solo_perto != "grama":
		return
	if posmod(x, 2) == posmod(z, 2) and _acaso(x, z, 12) < 0.2:
		var t: Array = (BRASIL if mapa.nome == "vila" else MATA)[floori(_acaso(x, z, 13) * 5)]
		_plantar(t[0], x, z, t[1], 10, "#cfd0b6", 0.6, 1.9 if t[0].begins_with("Pine") else 1.0)
	elif _acaso(x, z, 14) < 0.5:
		_plantar("Grass_Common_Short", x, z, 0.3, 40, "#aebb83", 1)

func _bloco(x: int, z: int) -> void:
	if x < 0 or z < 0 or x >= mapa.largura or z >= mapa.fundo_andar:
		_alem(x, z)
	else:
		_conteudo(x, z)

func _conteudo(x: int, z: int) -> void:
	var chao := mapa.tipo("chao", x, z)
	var parede := mapa.tipo("paredes", x, z)
	var movel := mapa.tipo("moveis", x, z)
	var nat := mapa.tipo("natureza", x, z)
	var r := _acaso(x, z, 9)
	if chao == "asfalto": # tracejado no meio da rua, no sentido dela
		var rua := func(i: int, j: int) -> bool: return mapa.tipo("chao", x + i, z + j) == "asfalto"
		if x % 4 < 2 and rua.call(0, 2) and rua.call(0, -2) and not rua.call(0, 3) and not rua.call(0, -3):
			_por("faixa", x + 0.5, z + 0.5)
		elif z % 4 < 2 and rua.call(1, 0) and rua.call(-2, 0) and not rua.call(2, 0) and not rua.call(-3, 0):
			_por("faixa", x, z + 0.5, PI / 2)
	for e: Dictionary in _enfeites.get(Vector2i(x, z), []):
		_por(str(e.props.modelo), e.x + e.largura / 2, e.z + e.fundo / 2, deg_to_rad(float(e.props.get("giro", 0))), float(e.props.get("altura", 0)))
	if parede == "cerca" or parede == "muro":
		_por(parede, x + 0.5, z + 0.5)
		var n := 0
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1)]:
			if mapa.tipo("paredes", x + d.x, z + d.y) in ["cerca", "muro", "parede"]:
				_por("trilho" if parede == "cerca" else "muro_lado", x + 0.5, z + 0.5, n * PI / 2)
			n += 1
	if movel.begins_with("escada_"):
		_por_escada(x, z)
	elif movel and not movel in INVISIVEIS:
		_mobiliar(movel, x, z)
	match nat:
		"ipe", "arvore_praca", "jardineira":
			_por(nat, x + 0.5, z + 0.5, r * 20 if nat != "jardineira" else 0.0)
		"arvore":
			var borda := mini(mini(x, z), mini(mapa.largura - 1 - x, mapa.fundo_andar - 1 - z))
			var lista: Array = BRASIL if mapa.nome == "vila" else MATA if borda < 9 else QUINTAL
			if mapa.nome == "vila" and r > 0.94:
				_por("ipe", x + 0.5, z + 0.5, r * 400)
			elif r < (0.02 if mapa.nome == "vila" else 0.05):
				_plantar("DeadTree_5", x, z, 0.36, 10, "#e8ddd0", 0, 2.4)
			else:
				var t: Array = lista[floori(_acaso(x, z, 12) * lista.size())]
				var pinho: bool = t[0].begins_with("Pine")
				_plantar(t[0], x, z, t[1], 10, "#d8d8c4" if pinho else "#e6dccb" if t[0].begins_with("Twisted") else "#dcdcc0", 0, 1.9 if pinho else 1.0)
			if _acaso(x, z, 20) < 0.4:
				_plantar("Fern_1", x, z, 0.13, 21, "#dbe3bd", 1.2)
			if borda < 12 and _acaso(x, z, 24) < 0.16:
				_por("cogumelo", x + 0.5 + (0.55 if _acaso(x, z, 25) < 0.5 else -0.55), z + 1, r * 40)
		"moita":
			for i in 2:
				_plantar("Moita", x, z, 1.05, 80 + i * 7, "#c9d3a8" if i else "#d9dcb4", 0.7)
		"arbusto":
			if chao == "terra":
				_por("abobora" if z % 4 else "milho", x + 0.5, z + 0.5, r * TAU)
			else:
				_plantar("Bush_Common_Flowers" if r < 0.3 else "Plant_7_Big" if r < 0.6 else "Bush_Common", x, z, 0.52, 10, "#d6d8ba")
		"pedra":
			if r < 0.3:
				_por("toco", x + 0.5, z + 0.5, r * 20)
			else:
				_plantar("Rock_Medium_%d" % (1 + floori(r * 3)), x, z, 0.32, 10, "#d6d3c8", 0, 1.7)
	if chao != "grama" or parede or movel:
		return
	# Capim em tufos: mais denso onde o sorteio "grande" manda, ralo no resto.
	var mancha := _acaso(x / 4, z / 4, 7)
	for i in (1 if nat == "pedra" or mancha < 0.35 else 2 if mancha < 0.7 else 3):
		_plantar("Grass_Common_Short" if _acaso(x, z, 30 + i) < 0.75 else "Grass_Wispy_Short", x, z, 0.3, 40 + i * 5, "#aebb83" if mancha > 0.5 else "#c3c08a", 1)
	if not nat and _acaso(x, z, 60) < 0.025:
		_plantar("Flower_3_Group", x, z, 0.24, 61, "#e2dcc4", 0.8)
	if not nat and _acaso(x, z, 70) < 0.02:
		_plantar("Plant_1", x, z, 0.4, 71, "#dde3bd", 0.8)

## Um lance por fileira, posto quando se chega ao bloco do pé. No andar de cima, os mesmos blocos são o vão.
func _por_escada(x: int, z: int) -> void:
	var sobe: Vector2i = Mapa.SOBE[mapa.degrau[z * mapa.largura + x]]
	if not mapa.andar(z) and not mapa.na_escada(x - sobe.x, z - sobe.y):
		_por("escada", x + 0.5 + sobe.x * 1.5, z + 0.5 + sobe.y * 1.5, atan2(-sobe.x, -sobe.y))

## Escolhe para onde o móvel olha: de costas para a parede, virado para a rua ou para a televisão.
func _mobiliar(tipo: String, x: int, z: int) -> void:
	var ocupa: Vector2i = Pecas.OCUPA.get(tipo, Vector2i.ONE)
	if tipo == "carro":
		var deitado := mapa.tipo("moveis", x + 2, z) == "resto" and mapa.tipo("moveis", x + 3, z) == "resto"
		var volta := (PI / 2 if deitado else 0.0) + (PI if _acaso(x, z, 90) < 0.5 else 0.0) + (_acaso(x, z, 91) - 0.5) * 0.08
		_por("carro_%d" % ((x + z) % 3), x + (2 if deitado else 1), z + (1 if deitado else 2), volta)
		return
	# Peça comprida atravessada: larga em z em vez de x, ou o contrário.
	var virada := ocupa.x != ocupa.y and mapa.tipo("moveis", x + signi(ocupa.x - 1), z + signi(ocupa.y - 1)) != "resto"
	if virada:
		ocupa = Vector2i(ocupa.y, ocupa.x)
	var giro := PI / 2 if virada else 0.0
	var px := x + ocupa.x / 2.0
	var pz := z + ocupa.y / 2.0
	if tipo in ["poste", "banco"]:
		giro = 0.0 if "asfalto" in [mapa.tipo("chao", x, z + 1), mapa.tipo("chao", x, z + 2)] else PI
	elif tipo in ["prateleira", "gondola"]: # em fila com as vizinhas
		var fila := func(i: int, j: int) -> bool: return mapa.tipo("moveis", x + i, z + j) in ["prateleira", "gondola"]
		giro = PI / 2 if (fila.call(0, 1) or fila.call(0, -1)) and not fila.call(1, 0) and not fila.call(-1, 0) else 0.0
	elif OLHA.has(tipo):
		var perto := 99
		var longe := 12 if tipo == "banco_igreja" else 6
		for j in range(-longe, longe + 1):
			for i in range(-longe, longe + 1):
				if absi(i) + absi(j) < perto and mapa.tipo("moveis", x + i, z + j) == OLHA[tipo]:
					perto = absi(i) + absi(j)
					giro = (0.0 if j > 0 else PI) if ocupa.x > 1 or (ocupa.y == 1 and absi(j) >= absi(i)) else PI / 2 if i > 0 else -PI / 2
	elif not tipo in SOLTOS:
		for v: Array in COSTAS:
			if ocupa.x != ocupa.y and (v[0] != 0) != virada:
				continue
			if mapa.tipo("paredes", x + (ocupa.x if v[0] > 0 else v[0]), z + (ocupa.y if v[1] > 0 else v[1])) in ["parede", "janela", "porta"]:
				giro = v[2]
				# A parede tem 20 cm e fica no meio do bloco dela: sobra espaço para encostar o móvel.
				var recua: float = 0.3 if ocupa.x * ocupa.y > 1 and tipo != "lousa" else 0.9 - Pecas.ENCOSTA.get(tipo, 0.48)
				px += v[0] * recua
				pz += v[1] * recua
				break
	_por(tipo, px, pz, giro)
	if not tipo in ["poste", "abajur", "fogueira"]:
		return
	var b: AABB = _pecas[tipo][0].malha.get_aabb()
	var braco := b.end.z if b.end.z > -b.position.z else b.position.z
	match tipo:
		"poste": _lote_luzes.append(Tempo.lampada(Vector3(px, b.end.y - 0.3, pz) + Basis(Vector3.UP, giro) * Vector3(0, 0, braco), 8.5, 2.4, Color("#ffd9a0")))
		"abajur": _lote_luzes.append(Tempo.lampada(Vector3(px, b.end.y + 0.12, pz), 5.5, 1.7, Color("#ffcf8f"), "lampada", true))
		"fogueira": _lote_luzes.append(Tempo.fogo(Vector3(px, 0, pz)))
