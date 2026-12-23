class_name Chao
extends RefCounted
## Chão contínuo e água, desenhados a partir das máscaras tiradas do mapa.

const LEITO := -0.6
const NIVEL_AGUA := -0.17

var material := ShaderMaterial.new()
var _mapa: Mapa
var _mascara: ImageTexture
var _agua := PackedFloat32Array()

func _init(mapa: Mapa) -> void:
	_mapa = mapa
	var l := mapa.largura
	var a := Image.create_empty(l, mapa.fundo, false, Image.FORMAT_RGBA8)
	var b := Image.create_empty(l, mapa.fundo, false, Image.FORMAT_RGBA8)
	a.fill(Color(0, 0, 0, 0))
	b.fill(Color(0, 0, 0, 0))
	_agua.resize(l * mapa.fundo)
	# De uma vez, por zona: olhar todas as zonas em cada bloco não cabe num mapa grande.
	var dentro := PackedByteArray()
	var varanda := PackedByteArray()
	dentro.resize(l * mapa.fundo)
	varanda.resize(l * mapa.fundo)
	for c in mapa.zonas:
		if c.tipo == "interior" or c.tipo == "varanda":
			for z in range(int(c.z), int(c.z + c.fundo)):
				for x in range(int(c.x), int(c.x + c.largura)):
					(dentro if c.tipo == "interior" else varanda)[z * l + x] = 1
	var na_beira := func(i: int) -> bool: return [1, -1, l, -l, l + 1, l - 1, 1 - l, -1 - l].any(func(d: int) -> bool: return not dentro[i + d])
	for z in mapa.fundo:
		for x in l:
			# Embaixo das paredes de fora o piso para no meio da parede, para não aparecer no jardim.
			if mapa.fina[z * l + x] and dentro[z * l + x] and na_beira.call(z * l + x):
				continue
			if varanda[z * l + x]:
				b.set_pixel(x, z, Color(0, 0, 1, 0))
				continue
			match mapa.tipo("chao", x, z):
				"terra": a.set_pixel(x, z, Color(1, 0, 0, 0))
				"asfalto": a.set_pixel(x, z, Color(0, 1, 0, 0))
				"piso": a.set_pixel(x, z, Color(0, 0, 1, 0))
				"calcada": b.set_pixel(x, z, Color(1, 0, 0, 0))
				"ladrilho": b.set_pixel(x, z, Color(0, 1, 0, 0))
				"agua":
					a.set_pixel(x, z, Color(0, 0, 0, 1))
					_agua[z * l + x] = 1.0
	_mascara = ImageTexture.create_from_image(a)
	material.shader = load("res://jogo/cena/chao.gdshader")
	for p: Array in [["mascara", _mascara], ["pisos", ImageTexture.create_from_image(b)], ["tamanho", Vector2(l, mapa.fundo)], ["t_cimento", Materiais.textura("reboco")], ["t_grama", Materiais.textura("grama")],
			["t_terra", Materiais.textura("terra")], ["t_asfalto", Materiais.textura("asfalto")], ["t_piso", Materiais.textura("assoalho")]]:
		material.set_shader_parameter(p[0], p[1])

## Pedaço quadrado do chão, com o leito do açude rebaixado.
func pedaco(x: int, z: int, lado: int) -> MeshInstance3D:
	var molhado := false
	for j in range(maxi(0, z - 1), mini(_mapa.fundo, z + lado + 1)):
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
	return _agua[clampi(j, 0, _mapa.fundo - 1) * _mapa.largura + clampi(i, 0, _mapa.largura - 1)]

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
	mat.set_shader_parameter("tamanho", Vector2(_mapa.largura, _mapa.fundo))
	mat.set_shader_parameter("meio", (para_sol + para_camera).normalized())
	var m := MeshInstance3D.new()
	m.mesh = plano
	m.material_override = mat
	m.position = Vector3(area.get_center().x, NIVEL_AGUA, area.get_center().y)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
