class_name Pecas
## O que se repete em lote no cenário: móveis, cercas, plantas e pedras.

class Parte:
	var malha: ArrayMesh
	var material: Material
	var sombra := true
	static func nova(m: ArrayMesh, mat: Material, faz_sombra := true) -> Parte:
		var p := Parte.new()
		p.malha = m; p.material = mat; p.sombra = faz_sombra
		return p

## Quantos blocos cada móvel ocupa, em x e z, com a frente para +z. Os outros têm um só.
const OCUPA := { cama = Vector2i(2, 2), mesa = Vector2i(2, 2), sofa = Vector2i(2, 1), banheira = Vector2i(2, 1), carro = Vector2i(2, 4), barraca = Vector2i(3, 3),
	lousa = Vector2i(3, 1), altar = Vector2i(3, 1), banco_igreja = Vector2i(3, 1), maca = Vector2i(1, 2), escrivaninha = Vector2i(2, 1), aparador = Vector2i(2, 1) }
## Móveis que ficam encostados: a distância do centro até a parede de trás.
const ENCOSTA := { armario = 0.32, estante = 0.32, geladeira = 0.34, tv = 0.24, criado = 0.26, lavatorio = 0.32, sofa = 0.1, vaso = 0.44, lousa = 0.06, remedio = 0.3, arquivo = 0.34, bandeira = 0.3 }
## Altura do tampo de cada andar da prateleira.
const PRATELEIRAS := [0.22, 0.53, 0.85, 1.16, 1.48]
const BRANCA := Color("#efece2")

## Peças do mapa, por tipo.
static func montar(o: Dictionary[String, ArrayMesh]) -> Dictionary:
	var cor := Materiais.obter()
	var tabua := Materiais.obter({ textura = "madeira", por_metro = 0.9 })
	var r := {}
	for nome in o:
		r[nome] = [Parte.nova(o[nome], Materiais.obter({ alta = true }) if nome == "poste" else cor, not nome.split("_")[0] in ["tapete", "quadro", "cogumelo"])]
	# Mesa posta com quatro cadeiras.
	var cadeira := Geo.de_malha(o.cadeira)
	var mesa := Geo.de_malha(o.mesa)
	for c: Array in [[-0.4, 0.62, PI], [0.4, 0.62, PI], [-0.4, -0.62, 0.0], [0.4, -0.62, 0.0]]:
		mesa.juntar(cadeira, Geo.posta(c[0], 0, c[1], c[2]))
	r.mesa = [Parte.nova(mesa.malha(), cor)]
	r.cerca = [Parte.nova(Geo.new().caixa(0, 0, 0, 0.11, 0.84, 0.11, BRANCA).caixa(0, 0.84, 0, 0.16, 0.05, 0.16, BRANCA).malha(), tabua)]
	var trilho := Geo.new().caixa(0.25, 0.18, 0, 0.5, 0.08, 0.04, BRANCA).caixa(0.25, 0.54, 0, 0.5, 0.08, 0.04, BRANCA)
	for x: float in [0.17, 0.38]: # estacas com a ponta aparada
		trilho.caixa(x, 0.05, 0.035, 0.13, 0.66, 0.035, BRANCA).bloco(0.092, 0.092, 0.034, x, 0.71, 0.035, BRANCA, Basis(Vector3.BACK, PI / 4))
	r.trilho = [Parte.nova(trilho.malha(), tabua)]
	var branco := Color("#ddd6c6")
	r.muro = [Parte.nova(Geo.new().caixa(0, 0, 0, 0.2, 0.92, 0.2, branco).caixa(0, 0.92, 0, 0.25, 0.06, 0.25, Color("#b9b2a2")).malha(), Materiais.obter({ textura = "reboco", por_metro = 0.4 }))]
	r.muro_lado = [Parte.nova(Geo.new().caixa(0.25, 0, 0, 0.5, 0.78, 0.15, branco).caixa(0.25, 0.78, 0, 0.5, 0.05, 0.2, Color("#b9b2a2")).malha(), r.muro[0].material)]
	_da_cidade(r, o, cor)
	_do_escritorio(r, cor)
	r.bau = [Parte.nova(bau().malha(), tabua)]
	r.faixa = [Parte.nova(Geo.new().caixa(0, 0, 0, 1, 0.012, 0.16, Color("#b7a768")).malha(), cor, false)]
	return r

## Móveis de loja, escola e igreja: peças prontas com o que vai em cima delas.
static func _da_cidade(r: Dictionary, o: Dictionary[String, ArrayMesh], cor: Material) -> void:
	var vivas := ["#b5483c", "#d8a23c", "#3f7f9a", "#5f8f4a", "#d9d2c0", "#8a5a86", "#c9763a"]
	var claras := ["#eef0ec", "#e3ebe8", "#cfe3da", "#f0f0ee", "#4f9a78", "#eef0ec", "#c2504a"]
	for par: Array in [["prateleira", vivas, 0.8], ["gondola", vivas, 0.35], ["remedio", claras, 0.75]]:
		var g := Geo.de_malha(o.gondola)
		for andar in PRATELEIRAS.size():
			for i in 6:
				var s := fposmod(sin(andar * 12.9 + i * 78.2 + par[2] * 37) * 43758.5, 1.0)
				if s < par[2]:
					g.caixa(-0.35 + i * 0.14, PRATELEIRAS[andar], 0.02, 0.1 + s * 0.03, 0.12 + s * 0.1, 0.24, Color(par[1][(andar * 3 + i + int(s * 9)) % 7]))
		r[par[0]] = [Parte.nova(g.malha(), cor)]
	var carteira := Geo.de_malha(o.mesinha).juntar(Geo.de_malha(o.cadeira), Geo.posta(0, 0, -0.42))
	r.mesinha = [Parte.nova(carteira.malha(), cor)]
	r.carteira = [Parte.nova(Geo.new().juntar(carteira).caixa(0.1, 0.72, 0.02, 0.26, 0.05, 0.2, Color("#3f6f9a")).caixa(-0.18, 0.72, 0.05, 0.2, 0.02, 0.27, Color("#efeadb")).malha(), cor)]
	var madeira := Color("#8a5c38")
	r.balcao_loja = [Parte.nova(Geo.new().caixa(0, 0, 0, 1, 0.9, 0.56, madeira).caixa(0, 0.9, 0, 1, 0.06, 0.66, Color("#cfc6b2")).caixa(0.1, 0.96, 0.02, 0.36, 0.14, 0.34, Color("#4a4f55")).caixa(0.1, 1.1, -0.08, 0.3, 0.18, 0.06, Color("#30353a")).malha(), cor)]
	r.lousa = [Parte.nova(Geo.new().caixa(0, 0.85, 0, 2.7, 1.2, 0.05, madeira).caixa(0, 0.92, 0.02, 2.56, 1.06, 0.04, Color("#2f5a46")).caixa(0, 0.82, 0.06, 2.5, 0.04, 0.1, madeira)
		.caixa(-0.6, 1.6, 0.042, 0.8, 0.025, 0.004, Color("#dfe6df")).caixa(-0.7, 1.45, 0.042, 0.6, 0.025, 0.004, Color("#dfe6df")).caixa(0.6, 1.3, 0.042, 0.5, 0.025, 0.004, Color("#dfe6df")).malha(), cor)]
	var ouro := Color("#d9b04c")
	var altar := Geo.new().caixa(0, 0, 0, 2.3, 0.86, 0.6, Color("#cfc8b8")).caixa(0, 0.86, 0, 2.5, 0.05, 0.74, Color("#f3f0e8")).caixa(0, 0.5, 0.33, 0.7, 0.4, 0.03, Color("#a13a34"))
	altar.caixa(0, 0.91, -0.1, 0.22, 0.05, 0.14, ouro).caixa(0, 0.96, -0.1, 0.05, 0.6, 0.05, ouro).caixa(0, 1.32, -0.1, 0.34, 0.05, 0.05, ouro)
	for x: float in [-0.95, -0.75, 0.75, 0.95]:
		altar.caixa(x, 0.91, 0, 0.1, 0.03, 0.1, ouro).caixa(x, 0.94, 0, 0.055, 0.24, 0.055, Color("#f6f1df"))
	r.altar = [Parte.nova(altar.malha(), cor)]
	var maca := Geo.new().caixa(0, 0.5, 0, 0.8, 0.06, 1.85, Color("#9aa4a8")).caixa(0, 0.56, 0, 0.76, 0.12, 1.8, Color("#e9eef0")).caixa(0, 0.66, -0.68, 0.6, 0.09, 0.34, Color("#f6f8f8")).caixa(0, 0.665, 0.35, 0.78, 0.03, 0.95, Color("#7fb0a6"))
	for x: float in [-0.35, 0.35]:
		for z: float in [-0.85, 0.85]:
			maca.caixa(x, 0, z, 0.05, 0.5, 0.05, Color("#7f888c"))
	r.maca = [Parte.nova(maca.malha(), cor)]
	var predios := Geo.ler_modelos("predios")
	for nome: String in ["ipe", "arvore_praca", "jardineira", "guarda_sol"]:
		r[nome] = [Parte.nova(predios[nome], Materiais.obter({ alta = true, copa = true }) if nome != "jardineira" else cor)]

## Arquivo de aço, bandeiras de gabinete e a grade em volta do vão da escada.
static func _do_escritorio(r: Dictionary, cor: Material) -> void:
	var aco := Color("#8b979b")
	var claro := Color("#a3aeb1")
	var escuro := Color("#4d565a")
	var arquivo := Geo.new()
	for lado: float in [-0.235, 0.235]:
		arquivo.caixa(lado, 0, 0, 0.45, 1.36, 0.56, aco)
		for i in 4:
			arquivo.caixa(lado, 0.05 + i * 0.325, 0.285, 0.41, 0.3, 0.02, claro).caixa(lado, 0.23 + i * 0.325, 0.3, 0.16, 0.03, 0.03, escuro).caixa(lado, 0.15 + i * 0.325, 0.297, 0.13, 0.05, 0.006, Color("#efeadb"))
	arquivo.caixa(-0.2, 1.36, -0.02, 0.32, 0.2, 0.36, Color("#b98a58")).caixa(0.22, 1.36, 0.02, 0.24, 0.05, 0.32, Color("#efeadb")).caixa(0.23, 1.41, 0, 0.23, 0.04, 0.3, Color("#3f6f9a"))
	r.arquivo = [Parte.nova(arquivo.malha(), cor)]
	# Dois mastros num pé de madeira, com o pano caído em dobras.
	var ouro := Color("#d9b04c")
	var bandeira := Geo.new().caixa(0, 0, 0, 0.72, 0.1, 0.34, Color("#6b4630"))
	for par: Array in [[-0.2, ["#2f8a4e", "#2f8a4e", "#e2bb3c", "#2f8a4e"]], [0.2, ["#f0ede4", "#3a63a0", "#f0ede4", "#3a63a0"]]]:
		bandeira.caixa(par[0], 0.1, 0, 0.045, 1.9, 0.045, Color("#8a5c38")).bloco(0.1, 0.1, 0.1, par[0], 2.04, 0, ouro, Basis(Vector3.UP, PI / 4))
		for i in 4: # cada dobra desce um pouco menos que a anterior
			bandeira.caixa(par[0] - 0.02 + i * 0.062, 0.78 + i * 0.1, 0.05 - (i % 2) * 0.05, 0.07, 1.12 - i * 0.1, 0.07, Color(par[1][i]))
	r.bandeira = [Parte.nova(bandeira.malha(), cor)]
	# Um metro de grade, ao longo de x e no meio do bloco: fica na beira do vão, no andar de cima.
	var ferro := Color("#3d4448")
	var grade := Geo.new().caixa(0, 0.9, 0, 1, 0.06, 0.08, Color("#7a4f31")).caixa(0, 0.08, 0, 1, 0.035, 0.035, ferro)
	for i in 5:
		grade.caixa(-0.4 + i * 0.2, 0, 0, 0.035, 0.9, 0.035, ferro)
	r.guarda_corpo = [Parte.nova(grade.malha(), cor)]

## Baú de tábuas com cantoneiras de metal.
static func bau() -> Geo:
	var g := Geo.new()
	var clara := Color("#b98a58")
	var escura := Color("#8f6840")
	var ferro := Color("#565b5e")
	g.caixa(0, 0.04, 0, 0.86, 0.4, 0.56, escura)
	for i in 3:
		g.caixa(0, 0.07 + i * 0.125, 0, 0.88, 0.105, 0.58, clara)
	g.caixa(0, 0.44, 0, 0.92, 0.09, 0.62, clara).caixa(0, 0.53, 0, 0.86, 0.05, 0.5, clara)
	for x: float in [-0.34, 0.34]:
		g.caixa(x, 0.03, 0, 0.07, 0.42, 0.6, ferro).caixa(x, 0.43, 0, 0.07, 0.115, 0.64, ferro).caixa(x, 0.54, 0, 0.07, 0.055, 0.52, ferro)
	return g.caixa(0, 0.36, 0.3, 0.13, 0.15, 0.04, ferro)

## Plantas e pedras do Stylized Nature MegaKit. A cor é branca: o tom vem de cada planta.
static func plantas() -> Dictionary:
	var r := {}
	var cena: Node = load("res://arte/modelos/natureza.glb").instantiate()
	var texturas := {}
	for o: MeshInstance3D in cena.find_children("*", "MeshInstance3D", true, false):
		var nome := str(o.name)
		var arvore := "Tree" in nome or "Pine" in nome
		var pedra := nome.begins_with("Rock")
		var capim := nome.begins_with("Grass")
		r[nome] = []
		for i in o.mesh.get_surface_count():
			var de := o.mesh.surface_get_material(i) as BaseMaterial3D
			var casca := de.resource_name.begins_with("Bark")
			if not texturas.has(de.albedo_texture):
				var img := de.albedo_texture.get_image()
				if not img.has_mipmaps():
					img.generate_mipmaps()
				texturas[de.albedo_texture] = ImageTexture.create_from_image(img)
			var mapa: Texture2D = texturas[de.albedo_texture]
			var malha := Geo.superficie(o, i, cena)
			r[nome].append(Parte.nova(malha, Materiais.obter({
				mapa = mapa, dupla = not casca, fina = not casca, corte_alfa = 0.0 if casca or pedra or capim else 0.45, alta = arvore, copa = arvore,
				vento = 0.0 if pedra else 0.0022 if arvore else 0.11 if capim else 0.05, tremor = 0.02 if arvore and not casca else 0.0, amassa = capim,
			}), not capim))
			if nome == "Bush_Common": # a moita é o mesmo arbusto, bem maior: abre passagem e fica vazada em volta do jogador
				r.Moita = [Parte.nova(malha, Materiais.obter({ mapa = mapa, dupla = true, fina = true, corte_alfa = 0.45, alta = true, copa = true, vento = 0.03, tremor = 0.008, abre = true }))]
	cena.free()
	return r
