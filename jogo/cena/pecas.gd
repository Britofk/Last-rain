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
const OCUPA := { cama = Vector2i(2, 2), mesa = Vector2i(2, 2), sofa = Vector2i(2, 1), banheira = Vector2i(2, 1), carro = Vector2i(2, 4), barraca = Vector2i(3, 3) }
## Móveis que ficam encostados: a distância do centro até a parede de trás.
const ENCOSTA := { armario = 0.32, estante = 0.32, geladeira = 0.34, tv = 0.24, criado = 0.26, lavatorio = 0.32, sofa = 0.1, vaso = 0.44 }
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
	r.bau = [Parte.nova(bau().malha(), tabua)]
	r.faixa = [Parte.nova(Geo.new().caixa(0, 0, 0, 1, 0.012, 0.16, Color("#b7a768")).malha(), cor, false)]
	return r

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
				mapa = mapa, dupla = not casca, fina = not casca, corte_alfa = 0.0 if casca or pedra or capim else 0.45, alta = arvore,
				vento = 0.0 if pedra else 0.0022 if arvore else 0.11 if capim else 0.05, tremor = 0.02 if arvore and not casca else 0.0, amassa = capim,
			}), not capim))
			if nome == "Bush_Common": # a moita é o mesmo arbusto, bem maior: abre passagem e fica vazada em volta do jogador
				r.Moita = [Parte.nova(malha, Materiais.obter({ mapa = mapa, dupla = true, fina = true, corte_alfa = 0.45, alta = true, vento = 0.03, tremor = 0.008, abre = true }))]
	cena.free()
	return r
