class_name Chao
extends RefCounted
## Chão contínuo e água, desenhados a partir das máscaras tiradas do mapa.

const LEITO := -0.6
const NIVEL_AGUA := -0.17

## Espessura da laje entre os andares, que se vê na beira do vão.
const LAJE := 0.25

var material := ShaderMaterial.new()
## O do andar de cima: bloco a bloco, sem as máscaras.
var _de_cima := ShaderMaterial.new()
var _mapa: Mapa
var _mascara: ImageTexture
var _agua := PackedFloat32Array()

## Bloco de cujo piso é este canto (qx e qz, -1 ou 1) do bloco: embaixo de parede fina, porta ou janela, a divisa fica no meio
## dela e cada lado é do cômodo que o vê.
static func canto(mapa: Mapa, x: int, z: int, qx: int, qz: int) -> Vector2i:
	if mapa._e_fina(x, z):
		for v: Vector2i in [Vector2i(x, z + qz), Vector2i(x + qx, z), Vector2i(x + qx, z + qz)]:
			if v.x >= 0 and v.y >= 0 and v.x < mapa.largura and v.y < mapa.fundo and not mapa._e_fina(v.x, v.y):
				return v
	return Vector2i(x, z)

func _init(mapa: Mapa) -> void:
	_mapa = mapa
	var l := mapa.largura
	var fundo := mapa.fundo_andar # só o térreo; o andar de cima é feito em "piso"
	var a := Image.create_empty(l, fundo, false, Image.FORMAT_RGBA8)
	var b := Image.create_empty(l, fundo, false, Image.FORMAT_RGBA8)
	a.fill(Color(0, 0, 0, 0))
	b.fill(Color(0, 0, 0, 0))
	_agua.resize(l * fundo)
	# De uma vez, por zona: olhar todas as zonas em cada bloco não cabe num mapa grande.
	var dentro := PackedByteArray()
	var varanda := PackedByteArray()
	dentro.resize(l * fundo)
	varanda.resize(l * fundo)
	for c in mapa.zonas:
		if (c.tipo == "interior" or c.tipo == "varanda") and not mapa.andar(c.z):
			for z in range(int(c.z), int(c.z + c.fundo)):
				for x in range(int(c.x), int(c.x + c.largura)):
					(dentro if c.tipo == "interior" else varanda)[z * l + x] = 1
	# Assoalho e ladrilho têm divisa reta, na linha da parede ou da porta: vão numa máscara à parte, com quatro cantos por bloco e sem filtro.
	var casa := PackedByteArray()
	casa.resize(l * fundo * 4)
	const VIZINHOS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	var de_casa := func(x: int, z: int) -> bool: return varanda[z * l + x] or mapa.tipo("chao", x, z) in ["piso", "ladrilho"]
	for z in fundo:
		for x in l:
			var chao := mapa.tipo("chao", x, z)
			if chao == "":
				continue
			var i := z * l + x
			var borda: bool = dentro[i] and mapa.fina[i]
			if borda or de_casa.call(x, z):
				for k in 4:
					var c := canto(mapa, x, z, (k & 1) * 2 - 1, (k >> 1) * 2 - 1) if borda else Vector2i(x, z)
					if c.y < fundo and de_casa.call(c.x, c.y) and (dentro[c.y * l + c.x] or varanda[c.y * l + c.x] or not borda):
						casa[(z * 2 + (k >> 1)) * l * 2 + x * 2 + (k & 1)] = 255 if mapa.tipo("chao", c.x, c.y) == "ladrilho" and not varanda[c.y * l + c.x] else 128
				# Por baixo, o chão de fora continua até a parede.
				chao = ""
				for d in VIZINHOS:
					var v := Vector2i(x, z) + d
					if v.x >= 0 and v.y >= 0 and v.x < l and v.y < fundo and not dentro[v.y * l + v.x] and not de_casa.call(v.x, v.y):
						chao = mapa.tipo("chao", v.x, v.y)
						break
			match chao:
				"terra": a.set_pixel(x, z, Color(1, 0, 0, 0))
				"asfalto": a.set_pixel(x, z, Color(0, 1, 0, 0))
				"calcada": b.set_pixel(x, z, Color(1, 0, 0, 0))
				"agua" when not de_casa.call(x, z):
					a.set_pixel(x, z, Color(0, 0, 0, 1))
					_agua[z * l + x] = 1.0
	_mascara = ImageTexture.create_from_image(a)
	material.shader = load("res://jogo/cena/chao.gdshader")
	for p: Array in [["mascara", _mascara], ["pisos", ImageTexture.create_from_image(b)], ["casa", ImageTexture.create_from_image(Image.create_from_data(l * 2, fundo * 2, false, Image.FORMAT_R8, casa))], ["tamanho", Vector2(l, fundo)], ["t_cimento", Materiais.textura("reboco")], ["t_grama", Materiais.textura("grama")],
			["t_terra", Materiais.textura("terra")], ["t_asfalto", Materiais.textura("asfalto")], ["t_piso", Materiais.textura("assoalho")]]:
		material.set_shader_parameter(p[0], p[1])
		_de_cima.set_shader_parameter(p[0], p[1])
	var s := Shader.new()
	s.code = material.shader.code.replace("#include", "#define POR_BLOCO\n#include")
	_de_cima.shader = s

## Piso do andar de cima de uma casa, nas coordenadas do mapa e com a altura contada dele: os quatro cantos de cada bloco e a beira da laje no vão.
func piso(zona: Dictionary) -> MeshInstance3D:
	var g := Geo.new()
	var y := 0.012 # acima do topo das paredes de baixo
	var tem := func(x: int, z: int) -> bool: return Mapa.dentro_da_zona(zona, x, z) and _mapa.tipo("chao", x, z) != ""
	for z in range(int(zona.z), int(zona.z + zona.fundo)):
		for x in range(int(zona.x), int(zona.x + zona.largura)):
			if not tem.call(x, z):
				continue
			# Embaixo das paredes de fora, vai só até a face delas.
			var x0 := maxf(x, zona.x + 0.5 - Mapa.MEIA_PAREDE)
			var z0 := maxf(z, zona.z + 0.5 - Mapa.MEIA_PAREDE)
			var x1 := minf(x + 1, zona.x + zona.largura - 0.5 + Mapa.MEIA_PAREDE)
			var z1 := minf(z + 1, zona.z + zona.fundo - 0.5 + Mapa.MEIA_PAREDE)
			var pisos := []
			for k in 4:
				var c := canto(_mapa, x, z, (k & 1) * 2 - 1, (k >> 1) * 2 - 1)
				pisos.append(Color.GREEN if _mapa.tipo("chao", c.x if tem.call(c.x, c.y) else x, c.y if tem.call(c.x, c.y) else z) == "ladrilho" else Color.RED)
			if pisos.all(func(c: Color) -> bool: return c == pisos[0]):
				_ladrilhar(g, x0, z0, x1, z1, y, pisos[0])
			else:
				for k in 4:
					_ladrilhar(g, x + 0.5 if k & 1 else x0, z + 0.5 if k >> 1 else z0, x1 if k & 1 else x + 0.5, z1 if k >> 1 else z + 0.5, y, pisos[k])
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if Mapa.dentro_da_zona(zona, x + d.x, z + d.y) and not tem.call(x + d.x, z + d.y):
					var meio := Vector3(x + 0.5, 0, z + 0.5) + Vector3(d.x, 0, d.y) * 0.5
					var lado := Vector3(d.y, 0, -d.x) * 0.5
					g.tri([meio - lado + Vector3.DOWN * LAJE, meio + lado + Vector3.DOWN * LAJE, meio + lado + Vector3.UP * y, meio - lado + Vector3.UP * y], [0, 1, 2, 0, 2, 3], Color.BLUE)
	var m := MeshInstance3D.new()
	m.mesh = g.malha()
	m.material_override = _de_cima
	return m

static func _ladrilhar(g: Geo, x0: float, z0: float, x1: float, z1: float, y: float, cor: Color) -> void:
	g.tri([Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)], [0, 2, 1, 0, 3, 2], cor)

## Pedaço quadrado do chão, com o leito do açude rebaixado.
func pedaco(x: int, z: int, lado: int) -> MeshInstance3D:
	var molhado := false
	for j in range(maxi(0, z - 1), mini(_mapa.fundo_andar, z + lado + 1)):
		for i in range(maxi(0, x - 1), mini(_mapa.largura, x + lado + 1)):
			molhado = molhado or _agua[j * _mapa.largura + i] > 0
	var n := lado * 2 if molhado else 1
	var p := float(lado) / n
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var normais := PackedVector3Array()
	var indice := PackedInt32Array()
	for j in n + 1:
		for i in n + 1:
			var px := x + i * p
			var pz := z + j * p
			v.append(Vector3(px, _altura(px, pz) if molhado else 0.0, pz))
			normais.append(Vector3(_altura(px - 0.25, pz) - _altura(px + 0.25, pz), 0.5, _altura(px, pz - 0.25) - _altura(px, pz + 0.25)).normalized() if molhado else Vector3.UP)
			if i < n and j < n:
				var k := j * (n + 1) + i
				indice.append_array([k, k + 1, k + n + 1, k + 1, k + n + 2, k + n + 1])
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = normais
	a[Mesh.ARRAY_INDEX] = indice
	var m := MeshInstance3D.new()
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.mesh = malha
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

func _altura(x: float, z: float) -> float:
	var a := _agueiro(x, z)
	# Margem irregular: mexe só onde a água encontra a terra.
	var torto := 0.16 * sin(x * 2.1 + sin(z * 1.3) * 2) * cos(z * 1.7) if a > 0 and a < 1 else 0.0
	return LEITO * smoothstep(0.05, 0.95, a + torto)

## Quanto há de água em volta de um ponto, de 0 a 1 (igual à leitura da máscara no desenho).
func _agueiro(x: float, z: float) -> float:
	var i := floori(x - 0.5)
	var j := floori(z - 0.5)
	var u := x - 0.5 - i
	var v := z - 0.5 - j
	return lerpf(lerpf(_tem(i, j), _tem(i + 1, j), u), lerpf(_tem(i, j + 1), _tem(i + 1, j + 1), u), v)

func _tem(i: int, j: int) -> float:
	return _agua[clampi(j, 0, _mapa.fundo_andar - 1) * _mapa.largura + clampi(i, 0, _mapa.largura - 1)]

## Superfície da água, ou null se o mapa não tem.
func superficie(para_sol: Vector3, para_camera: Vector3) -> MeshInstance3D:
	var area := Rect2()
	for i in _agua.size():
		if _agua[i]:
			var r := Rect2(i % _mapa.largura, i / _mapa.largura, 1, 1)
			area = area.merge(r) if area.has_area() else r
	if not area.has_area():
		return null
	area = area.grow(1)
	var plano := PlaneMesh.new()
	plano.size = area.size
	var mat := ShaderMaterial.new()
	mat.shader = load("res://jogo/cena/agua.gdshader")
	mat.set_shader_parameter("mascara", _mascara)
	mat.set_shader_parameter("ondas", Materiais.textura("agua_n"))
	mat.set_shader_parameter("tamanho", Vector2(_mapa.largura, _mapa.fundo_andar))
	mat.set_shader_parameter("meio", (para_sol + para_camera).normalized())
	var m := MeshInstance3D.new()
	m.mesh = plano
	m.material_override = mat
	m.position = Vector3(area.get_center().x, NIVEL_AGUA, area.get_center().y)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
