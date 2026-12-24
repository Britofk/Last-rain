class_name Casas
extends Node3D
## As construções. Na Vila, casas do interior do Brasil: o telhado, a varanda e o andar de cima vêm prontos do Kit Prédios Brasil
## (ver versao-web/assets/predios.mjs) e as paredes do térreo são feitas aqui, com a cor de cada casa.
## No mapa de teste, casas de madeira com telhado e varanda feitos aqui.
## Portas e janelas são peças prontas; aqui entram a parede em volta delas, o telhado e os acabamentos.
## O andar de cima por dentro só aparece para quem está nele; de fora se vê a fachada do kit.

## Meia espessura das paredes: a mesma da colisão.
const E := Mapa.MEIA_PAREDE
const H := Regras.ALTURA_ANDAR
const BRANCO := Color("#f1eee6")
const REBOCO := Color("#e6d9bf")
const AZULEJO := Color("#c7dbd8")
## Vidro visto da rua contra uma parede cheia: a cor que o vidro transparente tem nas janelas do térreo.
const VIDRO_DE_FORA := Color("#8fa9a8")
const BEIRA := 0.45
## Acima desta altura, o que fica em volta da casa é teto.
const COBERTURA := 1.9
const SUBIDA := 0.5

## A partir de que parte da escada se vê o andar de cima e, na volta, até onde. A folga evita que ele pisque.
const APARECE := 0.6
const SOME := 0.55

## Prédios cujas janelas de cima, na fachada, são as do mapa. Nos outros, o modelo do kit já traz as dele.
const JANELAS_DO_MAPA := ["prefeitura"]

## { zona, tapa, no }: o telhado de cada zona e as outras zonas que ele encobre. "partes": as zonas que somem com ele, num prédio de várias.
## Com andar de cima: "andar", o nó dele; "de_cima", a zona; "nele", se o jogador o vê agora; "aberto", se é uma laje sem paredes nem teto.
## "cobre", se houver: o teto da garagem e da varanda, que some para quem está no térreo da casa.
var _telhados: Array[Dictionary] = []
## Grupo -> nó do andar de cima. Dentro dele valem as coordenadas do mapa, com a altura contada do piso.
var andares := {}
var _mapa: Mapa
var _batente: Geo
var _caixilho: Geo

func montar(mapa: Mapa, objetos: Dictionary[String, ArrayMesh]) -> void:
	_mapa = mapa
	_batente = Geo.de_malha(objetos.porta_batente)
	_caixilho = Geo.de_malha(objetos.janela_caixilho)
	var telha := Materiais.obter({ textura = "telha", alta = true })
	var oitao := Materiais.obter({ textura = "tabuado", por_metro = 0.55, alta = true })
	var tijolo := Materiais.obter({ textura = "tijolo", por_metro = 0.6, alta = true })
	var liso := Materiais.obter({ alta = true })
	var interiores := mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "interior" and not mapa.andar(z.z))
	for z: Dictionary in mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "interior" and mapa.andar(z.z)):
		var no := Node3D.new()
		no.position = Vector3(0, H, -mapa.fundo_andar)
		no.visible = false
		add_child(no)
		andares[z.props.grupo] = no
		if not z.props.has("aberto"):
			_paredes(z, no)
	_predios(mapa, interiores, liso)
	for z: Dictionary in interiores:
		_paredes(z)
		if z.props.has("grupo"):
			continue
		var partes := [[_telhado(z, false, Color(str(z.props.get("telha", "#8b8f96")))), telha], [_telhado(z, true, Color(z.cor)), oitao], [_beiral(z), liso]]
		if z.props.has("chamine_x"):
			var topo := H + minf(z.largura, z.fundo) / 2 * 0.5 + 0.75
			var x: float = z.x + float(z.props.chamine_x) + 0.5
			var f: float = z.z + float(z.props.chamine_z) + 0.5
			partes.append([Geo.new().caixa(x, H - 0.1, f, 0.8, topo - H, 0.8, Color("#b98a78")).caixa(x, topo - 0.1, f, 0.95, 0.14, 0.95, Color("#8d8b86")), tijolo])
		_cobrir(z, [], partes)
	for v: Dictionary in mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "varanda"):
		for casa: Dictionary in interiores:
			if v.x < casa.x + casa.largura and v.x + v.largura > casa.x and (v.z == casa.z + casa.fundo or v.z + v.fundo == casa.z):
				var sul: bool = v.z > casa.z
				_cobrir(v, [casa], [[_alpendre(v, sul, Color(str(v.props.get("telha", "#8b8f96")))), telha], [_forro(v, sul), liso]])
				_colunas(v, sul, Geo.de_malha(objetos.coluna), liso)
				break

## Prédios do kit: "cima" some com o telhado, "fora" fica; os marcos da cidade são uma peça só.
func _predios(mapa: Mapa, interiores: Array, m: Material) -> void:
	var lotes := mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "predio")
	if lotes.is_empty():
		return
	var modelos := Geo.ler_modelos("predios")
	var partidos := {} # modelo -> [a parte de baixo, a cobertura]
	for l: Dictionary in lotes:
		var nome: String = l.props.modelo
		var no := Node3D.new()
		no.transform = Geo.posta(l.x + l.largura / 2, 0, l.z + l.fundo / 2, deg_to_rad(l.props.giro))
		add_child(no)
		var cima := Node3D.new()
		no.add_child(cima)
		var cobre: MeshInstance3D = null
		for par: Array in [[no, nome], [no, nome + "_fora"], [cima, nome + "_cima"], [cima, nome + "_cor"]]:
			if not modelos.has(par[1]):
				continue
			var i := MeshInstance3D.new()
			i.mesh = modelos[par[1]]
			if par[1].ends_with("_cor"):
				var g := Geo.de_malha(i.mesh)
				g.c.fill(Color(l.cor))
				i.mesh = g.malha()
			elif par[1].ends_with("_fora") and l.props.has("grupo") and not (andares.has(l.props.grupo) and _laje(l.props.grupo)):
				if not partidos.has(nome):
					partidos[nome] = Geo.de_malha(i.mesh).partir(COBERTURA).map(func(g: Geo) -> ArrayMesh: return g.malha())
				i.mesh = partidos[nome][0]
				cobre = MeshInstance3D.new()
				cobre.mesh = partidos[nome][1]
				cobre.material_override = m
				no.add_child(cobre)
			i.material_override = m
			par[0].add_child(i)
		if l.props.has("grupo"):
			var partes := interiores.filter(func(z: Dictionary) -> bool: return z.props.get("grupo") == l.props.grupo)
			var tudo := Rect2(partes[0].x, partes[0].z, partes[0].largura, partes[0].fundo)
			for p: Dictionary in partes:
				tudo = tudo.merge(Rect2(p.x, p.z, p.largura, p.fundo))
			var t := { zona = { nome = l.nome, tipo = "interior", x = tudo.position.x, z = tudo.position.y, largura = tudo.size.x, fundo = tudo.size.y }, partes = partes, tapa = [], no = cima, cobre = cobre }
			if andares.has(l.props.grupo):
				var de_cima: Dictionary = mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "interior" and mapa.andar(z.z) and z.props.grupo == l.props.grupo)[0]
				t.merge({ andar = andares[l.props.grupo], de_cima = de_cima, nele = false, aberto = de_cima.props.has("aberto") })
				if nome in JANELAS_DO_MAPA:
					var janelas := _janelas_de_cima(de_cima)
					janelas.transform = no.transform.affine_inverse()
					cima.add_child(janelas)
			_telhados.append(t)

## As janelas de um andar de cima como se veem da rua: o mesmo caixilho das de dentro, sobre a parede da fachada.
func _janelas_de_cima(z: Dictionary) -> Node3D:
	var g := Geo.new()
	for j in range(int(z.z), int(z.z + z.fundo)):
		for i in range(int(z.x), int(z.x + z.largura)):
			if _mapa.tipo("paredes", i, j) != "janela":
				continue
			var fora := Vector3(int(i == z.x + z.largura - 1) - int(i == z.x), 0, int(j == z.z + z.fundo - 1) - int(j == z.z))
			var onde := Geo.posta(i + 0.5, H, j + 0.5 - _mapa.fundo_andar, 0.0 if fora.z else -PI / 2)
			onde.origin += fora * 0.09 # a parede do kit passa um pouco da do jogo
			g.juntar(_caixilho, onde)
			var vidro := Geo.new()
			vidro.bloco(2 * Esquadrias.MEIO, Esquadrias.ALTO - Esquadrias.BAIXO, 0.1, 0, (Esquadrias.ALTO + Esquadrias.BAIXO) / 2, 0, VIDRO_DE_FORA)
			g.juntar(vidro, onde)
	var no := Node3D.new()
	_por(no, g, Materiais.obter({ alta = true }))
	return no

## O andar de cima deste grupo é uma laje aberta?
func _laje(grupo: Variant) -> bool:
	return _mapa.zonas.any(func(z: Dictionary) -> bool: return z.tipo == "interior" and _mapa.andar(z.z) and z.props.get("grupo") == grupo and z.props.has("aberto"))

func _cobrir(zona: Dictionary, tapa: Array, partes: Array) -> void:
	var no := Node3D.new()
	add_child(no)
	for p: Array in partes:
		_por(no, p[0], p[1])
	_telhados.append({ zona = zona, tapa = tapa, no = no })

static func _por(onde: Node3D, g: Geo, m: Material) -> void:
	var i := MeshInstance3D.new()
	i.mesh = g.malha()
	i.material_override = m
	onde.add_child(i)

## Nó do andar de cima deste ponto do mapa, ou null no térreo.
func andar_em(x: float, z: float) -> Node3D:
	if _mapa.andar(z):
		for t in _telhados:
			if t.has("andar") and Mapa.dentro_da_zona(t.de_cima, x, z):
				return t.andar
	return null

## O que é do andar de cima aparece agora neste ponto do mapa?
func a_vista(x: float, z: float) -> bool:
	var no := andar_em(x, z)
	return no != null and no.visible

## Some o telhado de onde o jogador está e mostra o andar dele. Devolve { casa, piso, onde }: a casa, ou {} se estiver a céu aberto,
## a altura do piso que se vê e a construção em que ele está, mesmo que numa laje.
func atualizar(x: float, z: float) -> Dictionary:
	var casa := {}
	var onde := {}
	var piso := 0.0
	var subiu := _mapa.altura(x, z) / H
	z = _mapa.no_mundo(x, z).z
	for t in _telhados:
		var dentro: bool = Mapa.dentro_da_zona(t.zona, x, z) and (not t.has("partes") or t.partes.any(func(o: Dictionary) -> bool: return Mapa.dentro_da_zona(o, x, z)))
		t.no.visible = not dentro and not t.tapa.any(func(o: Dictionary) -> bool: return Mapa.dentro_da_zona(o, x, z))
		if t.has("andar"):
			t.nele = subiu > (SOME if t.nele else APARECE) and Mapa.dentro_da_zona(t.de_cima, x, z + _mapa.fundo_andar)
			if t.nele:
				piso = H
			if t.aberto: # a laje faz parte da vista da rua
				t.no.visible = t.nele or not dentro
				t.andar.visible = t.no.visible
				dentro = dentro and not t.nele
			else:
				t.andar.visible = t.nele
		if t.get("cobre"):
			t.cobre.visible = not dentro or t.get("nele", false)
		if t.zona.tipo == "interior" and (dentro or t.get("nele", false)):
			onde = t.zona
		elif t.get("aberto", false) and Mapa.dentro_da_zona(t.de_cima, x, z + _mapa.fundo_andar): # na escada de fora, que leva à laje
			onde = { x = t.de_cima.x, z = t.de_cima.z - _mapa.fundo_andar, largura = t.de_cima.largura, fundo = t.de_cima.fundo }
		if dentro and t.zona.tipo == "interior":
			casa = t.zona
	return { casa = casa, piso = piso, onde = onde }

## As paredes de uma casa em construção: um conjunto de triângulos por acabamento.
class Obra:
	var casa: Dictionary
	## As outras partes do mesmo prédio: a parede entre duas não tem lado de fora.
	var vizinhas := []
	var x0: int
	var z0: int
	var x1: int
	var z1: int
	var mapa: Mapa
	var partes := { tabuado = Geo.new(), tijolo = Geo.new(), reboco = Geo.new(), liso = Geo.new() }

	func na(x: int, z: int) -> bool:
		return x >= x0 and z >= z0 and x <= x1 and z <= z1

	func muro(x: int, z: int) -> bool:
		return na(x, z) and mapa.tipo("paredes", x, z) in ["parede", "janela", "porta"]

	func _faixa(de: String, cor: Color, p: float, q: float, x: int, z: int, n: int, a: float, b: float, fixo: float, y0: float, y1: float, eixo: int) -> void:
		var lo := maxf(y0, p)
		var hi := minf(y1, q)
		if hi - lo <= 1e-4:
			return
		var pts := [Vector3(fixo, lo, a), Vector3(fixo, lo, b), Vector3(fixo, hi, b), Vector3(fixo, hi, a)] if n < 2 else [Vector3(a, lo, fixo), Vector3(b, lo, fixo), Vector3(b, hi, fixo), Vector3(a, hi, fixo)]
		partes[de].tri(pts, [0, 1, 2, 0, 2, 3] if n in [1, 2] else [0, 2, 1, 0, 3, 2], cor).marcar(x + 0.5, z + 0.5, eixo)

	## Face vertical no plano da parede. "n" é o lado para onde olha: 0 +x, 1 -x, 2 +z, 3 -z.
	func face(x: int, z: int, n: int, a: float, b: float, fixo: float, y0: float, y1: float, eixo: int) -> void:
		var vx := x + (1 if n == 0 else -1 if n == 1 else 0)
		var vz := z + (1 if n == 2 else -1 if n == 3 else 0)
		if not na(vx, vz):
			if vizinhas.any(func(v: Dictionary) -> bool: return Mapa.dentro_da_zona(v, vx, vz)):
				return
			if casa.props.has("fora"): # barrado de tinta mais escura embaixo, como nas casas do interior
				var acabamento: String = "tabuado" if casa.props.fora == "tabuado" else "liso"
				var barrado := 0.0 if mapa.andar(z) else 0.6
				_faixa("liso", Color(str(casa.props.barra)), 0, barrado, x, z, n, a, b, fixo, y0, y1, eixo)
				_faixa(acabamento, Color(casa.cor), barrado, H, x, z, n, a, b, fixo, y0, y1, eixo)
				return
			_faixa("tijolo", Color("#a8776a"), 0, 0.28, x, z, n, a, b, fixo, y0, y1, eixo)
			_faixa("tabuado", Color(casa.cor), 0.28, H, x, z, n, a, b, fixo, y0, y1, eixo)
		else:
			_faixa("liso", BRANCO, 0, 0.13, x, z, n, a, b, fixo, y0, y1, eixo)
			if not mapa._e_fina(vx, vz):
				_faixa("reboco", _acabamento(vx, vz), 0.13, H, x, z, n, a, b, fixo, y0, y1, eixo)
				return
			# De frente para o topo de outra parede: cada metade é do cômodo do seu lado.
			var meio := (z if n < 2 else x) + 0.5
			var lado := 1 if n in [0, 2] else -1
			for k: int in [-1, 1]:
				var de := maxf(a, meio) if k > 0 else a
				var ate := b if k > 0 else minf(b, meio)
				if ate > de:
					var c := Chao.canto(mapa, x, z, lado if n < 2 else k, k if n < 2 else lado)
					_faixa("reboco", _acabamento(c.x, c.y), 0.13, H, x, z, n, de, ate, fixo, y0, y1, eixo)

	func _acabamento(x: int, z: int) -> Color:
		return AZULEJO if mapa.tipo("chao", x, z) == "ladrilho" else REBOCO

	## Trecho de parede, de a até b no próprio eixo, com ou sem as pontas.
	func trecho(x: int, z: int, em_x: bool, a: float, b: float, y0: float, y1: float, ponta_a := false, ponta_b := false) -> void:
		var cx := x + 0.5
		var cz := z + 0.5
		var ei := 0 if em_x else 1
		if em_x:
			face(x, z, 2, cx + a, cx + b, cz + E, y0, y1, ei)
			face(x, z, 3, cx + a, cx + b, cz - E, y0, y1, ei)
			if ponta_a: face(x, z, 1, cz - E, cz + E, cx + a, y0, y1, ei)
			if ponta_b: face(x, z, 0, cz - E, cz + E, cx + b, y0, y1, ei)
		else:
			face(x, z, 0, cz + a, cz + b, cx + E, y0, y1, ei)
			face(x, z, 1, cz + a, cz + b, cx - E, y0, y1, ei)
			if ponta_a: face(x, z, 3, cx - E, cx + E, cz + a, y0, y1, ei)
			if ponta_b: face(x, z, 2, cx - E, cx + E, cz + b, y0, y1, ei)
		# Tampas: a de cima aparece quando o telhado some; a de baixo escurece o corte.
		var l := (b - a if em_x else 2 * E) / 2
		var f := (2 * E if em_x else b - a) / 2
		var mx := cx + (a + b) / 2 if em_x else cx
		var mz := cz if em_x else cz + (a + b) / 2
		for y: float in [y1, y0]:
			partes.liso.tri([Vector3(mx - l, y, mz - f), Vector3(mx + l, y, mz - f), Vector3(mx + l, y, mz + f), Vector3(mx - l, y, mz + f)], [0, 2, 1, 0, 3, 2] if y == y1 else [0, 1, 2, 0, 2, 3], Color("#6b625a")).marcar(cx, cz, ei)

func _paredes(c: Dictionary, pai: Node3D = self) -> void:
	var o := Obra.new()
	o.casa = c
	o.mapa = _mapa
	if c.props.has("grupo"):
		o.vizinhas = _mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "interior" and z != c and z.props.get("grupo") == c.props.grupo and _mapa.andar(z.z) == _mapa.andar(c.z))
	var do_kit: bool = c.props.has("fora")
	o.x0 = int(c.x)
	o.z0 = int(c.z)
	o.x1 = int(c.x + c.largura) - 1
	o.z1 = int(c.z + c.fundo) - 1
	var venezianas := Color(str(c.props.get("porta", "#4a5a60")))
	var liso: Geo = o.partes.liso
	for z in range(o.z0, o.z1 + 1):
		for x in range(o.x0, o.x1 + 1):
			var t := _mapa.tipo("paredes", x, z)
			var oe := o.muro(x - 1, z)
			var le := o.muro(x + 1, z)
			var no := o.muro(x, z - 1)
			var su := o.muro(x, z + 1)
			var cx := x + 0.5
			var cz := z + 0.5
			if t == "parede":
				var em_x := (oe or le) and (oe and le or not (no and su)) # onde uma parede encosta em outra que segue reto, o encontro é da que segue
				if em_x:
					o.trecho(x, z, true, -0.5 if oe else -E, 0.5 if le else E, 0, H, not oe, not le)
					if no: o.trecho(x, z, false, -0.5, -E, 0, H)
					if su: o.trecho(x, z, false, E, 0.5, 0, H)
				else:
					o.trecho(x, z, false, -0.5 if no else -E, 0.5 if su else E, 0, H, not no, not su)
					if oe: o.trecho(x, z, true, -0.5, -E, 0, H)
					if le: o.trecho(x, z, true, E, 0.5, 0, H)
				if not do_kit and x in [o.x0, o.x1] and z in [o.z0, o.z1]: # cantoneira branca nas quinas
					liso.caixa(cx, 0, cz, 0.27, H, 0.27, BRANCO).marcar(cx, cz, 0)
			elif t == "janela" or t == "porta":
				var em_x := oe and le
				var onde := Geo.posta(cx, 0, cz, 0.0 if em_x else -PI / 2)
				var ei := 0 if em_x else 1
				if t == "porta":
					o.trecho(x, z, em_x, -0.5, 0.5, 2.15, H)
					liso.juntar(_batente, onde).marcar(cx, cz, ei)
					continue
				o.trecho(x, z, em_x, -0.5, 0.5, 0, 0.8)
				o.trecho(x, z, em_x, -0.5, 0.5, 2, H)
				o.trecho(x, z, em_x, -0.5, -0.44, 0.8, 2, false, true)
				o.trecho(x, z, em_x, 0.44, 0.5, 0.8, 2, true, false)
				liso.juntar(_caixilho, onde).marcar(cx, cz, ei)
				var fora := (-1 if z == o.z0 else 1 if z == o.z1 else 0) if em_x else (-1 if x == o.x0 else 1 if x == o.x1 else 0)
				if not fora or (do_kit and not c.nome.begins_with("Casa")):
					continue
				var d := fora * (E + 0.03)
				for lado: float in [-0.72, 0.72]:
					for y: float in [0.76, 1.42]:
						var alto := 0.6 if y < 1 else 0.62
						if em_x: liso.caixa(cx + lado, y, cz + d, 0.3, alto, 0.05, venezianas)
						else: liso.caixa(cx + d, y, cz + lado, 0.05, alto, 0.3, venezianas)
				liso.marcar(cx, cz, ei)
			elif x in [o.x0, o.x1] or z in [o.z0, o.z1]: # vão da garagem: só a viga e o portão erguido
				var em_x := z in [o.z0, o.z1]
				o.trecho(x, z, em_x, -0.5, 0.5, 2.15, H)
				liso.caixa(cx, 2.05, cz, 1.0 if em_x else 0.24, 0.12, 0.24 if em_x else 1.0, BRANCO).marcar(cx, cz, 0 if em_x else 1)
	for g: Geo in o.partes.values():
		g.recuar_marca(_mapa.andar(c.z) * _mapa.fundo_andar)
	_por(pai, o.partes.tabuado, Materiais.obter({ textura = "tabuado", por_metro = 0.55, alta = true, casa = true }))
	_por(pai, o.partes.tijolo, Materiais.obter({ textura = "tijolo", por_metro = 0.6, alta = true, casa = true }))
	_por(pai, o.partes.reboco, Materiais.obter({ textura = "reboco", por_metro = 0.4, alta = true, casa = true }))
	_por(pai, liso, Materiais.obter({ alta = true, casa = true }))

func _colunas(v: Dictionary, sul: bool, coluna: Geo, m: Material) -> void:
	coluna.c.fill(BRANCO)
	var g := Geo.new()
	var vaos := maxi(1, roundi((v.largura - 0.4) / 2.6))
	for i in vaos + 1:
		g.juntar(coluna, Geo.posta(v.x + 0.2 + (v.largura - 0.4) * i / vaos, 0, v.z + v.fundo - 0.22 if sul else v.z + 0.22))
	_por(self, g, m)

## Telhado de duas águas com a cumeeira no lado mais comprido: as telhas ou os oitões.
static func _telhado(z: Dictionary, oitoes: bool, cor: Color) -> Geo:
	var deitado: bool = z.largura >= z.fundo
	var b := -0.4 if oitoes else BEIRA
	var c: float = maxf(z.largura, z.fundo) / 2 + b
	var l: float = minf(z.largura, z.fundo) / 2 + b
	var h: float = H + (minf(z.largura, z.fundo) / 2 - 0.4) * SUBIDA
	var y := h - l * SUBIDA
	var desce := Vector2(l, h - y).length() * 0.42
	var meio := Vector3(z.x + z.largura / 2, 0.0 if oitoes else 0.02, z.z + z.fundo / 2)
	# "u" corre pela cumeeira e "v" desce a água.
	var p := []
	var uvs := []
	for k: Array in [[-c, l, y], [c, l, y], [c, -l, y], [-c, -l, y], [-c, 0.0, h], [c, 0.0, h]]:
		p.append((Vector3(k[0], k[2], k[1]) if deitado else Vector3(k[1], k[2], -k[0])) + meio)
		uvs.append(Vector2(k[0] * 0.42, 0.0 if k[2] == h else desce))
	return Geo.new().tri(p, [1, 2, 5, 3, 0, 4] if oitoes else [0, 1, 5, 0, 5, 4, 2, 3, 4, 2, 4, 5], cor, uvs)

## Tábuas brancas na borda do telhado: ao longo das calhas e subindo pelos oitões.
static func _beiral(z: Dictionary) -> Geo:
	var c: float = maxf(z.largura, z.fundo) / 2 + BEIRA
	var l: float = minf(z.largura, z.fundo) / 2 + BEIRA
	var h := H + (l - BEIRA - 0.4) * SUBIDA
	var y := h - l * SUBIDA
	var g := Geo.new()
	for s: float in [-1.0, 1.0]:
		g.bloco(2 * c, 0.2, 0.06, 0, y - 0.07, s * l, BRANCO)
		for t: float in [-1.0, 1.0]:
			g.bloco(0.06, 0.2, Vector2(l, h - y).length(), t * c, (y + h) / 2 - 0.07, s * l / 2, BRANCO, Basis(Vector3.RIGHT, s * atan2(h - y, l)))
	return Geo.new().juntar(g, Geo.posta(z.x + z.largura / 2, 0, z.z + z.fundo / 2, 0.0 if z.largura >= z.fundo else PI / 2))

## Meia-água sobre a varanda, encostada na casa.
static func _alpendre(v: Dictionary, sul: bool, cor: Color) -> Geo:
	var casa: float = v.z - 0.4 if sul else v.z + v.fundo + 0.4
	var ponta: float = v.z + v.fundo + 0.3 if sul else v.z - 0.3
	var a: float = v.x - 0.25
	var b: float = v.x + v.largura + 0.25
	var d := absf(ponta - casa) * 0.42
	return Geo.new().tri([Vector3(a, 2.36, ponta), Vector3(b, 2.36, ponta), Vector3(b, 2.86, casa), Vector3(a, 2.86, casa)], [0, 1, 2, 0, 2, 3] if sul else [0, 2, 1, 0, 3, 2], cor,
		[Vector2(a * 0.42, d), Vector2(b * 0.42, d), Vector2(b * 0.42, 0), Vector2(a * 0.42, 0)])

static func _forro(v: Dictionary, sul: bool) -> Geo:
	var g := Geo.new().caixa(v.x + v.largura / 2, 2.2, v.z + v.fundo - 0.22 if sul else v.z + 0.22, v.largura + 0.1, 0.17, 0.2, BRANCO)
	for x: float in [v.x + 0.1, v.x + v.largura - 0.1]:
		g.caixa(x, 2.2, v.z + v.fundo / 2, 0.12, 0.17, v.fundo, BRANCO)
	return g
