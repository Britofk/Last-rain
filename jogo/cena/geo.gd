class_name Geo
extends RefCounted
## Triângulos soltos, com cor, para montar as peças do cenário por código.
## A ordem dos pontos é anti-horária vista de fora; ao guardar ela é trocada para a do Godot.

## Largura máxima de um pilar ou caixa em pé, em metros (ver "partir").
const PILAR := 3.0

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
## Marca das paredes (ver "marcar").
var eixo := PackedVector2Array()

func tri(p: Array, ordem: Array, cor: Color, uvs := []) -> Geo:
	for i in range(0, ordem.size(), 3):
		var a: Vector3 = p[ordem[i]]
		var b: Vector3 = p[ordem[i + 1]]
		var d: Vector3 = p[ordem[i + 2]]
		var normal := (b - a).cross(d - a).normalized()
		for k: int in [0, 2, 1]:
			v.append(p[ordem[i + k]])
			n.append(normal)
			c.append(cor)
			if uvs:
				uv.append(uvs[ordem[i + k]])
	return self

## Caixa centrada em (x, y, z).
func bloco(l: float, a: float, f: float, x: float, y: float, z: float, cor: Color, giro := Basis.IDENTITY) -> Geo:
	var p := []
	for i in 8:
		p.append(giro * Vector3((i & 1) * l - l / 2, (i >> 1 & 1) * a - a / 2, (i >> 2 & 1) * f - f / 2) + Vector3(x, y, z))
	return tri(p, [4, 5, 7, 4, 7, 6, 1, 0, 2, 1, 2, 3, 5, 1, 3, 5, 3, 7, 0, 4, 6, 0, 6, 2, 6, 7, 3, 6, 3, 2, 0, 1, 5, 0, 5, 4], cor)

## Caixa apoiada em y e centrada em x e z.
func caixa(x: float, y: float, z: float, l: float, a: float, f: float, cor: Color) -> Geo:
	return bloco(l, a, f, x, y + a / 2, z, cor)

func juntar(g: Geo, onde := Transform3D.IDENTITY) -> Geo:
	v.append_array(onde * g.v)
	n.append_array(Transform3D(onde.basis, Vector3.ZERO) * g.n)
	c.append_array(g.c)
	uv.append_array(g.uv)
	return self

## Diz de que parede são os triângulos ainda sem marca: centro do bloco e eixo (0 corre em x, 1 em z). Usado no recorte das casas.
func marcar(x: float, z: float, em_z: int) -> Geo:
	var de := eixo.size()
	uv.resize(v.size())
	eixo.resize(v.size())
	for i in range(de, v.size()):
		uv[i] = Vector2(x, z)
		eixo[i] = Vector2(em_z, 0)
	return self

## O andar de cima é montado mais ao sul, nas coordenadas do mapa; a marca vale onde a parede aparece na cena.
func recuar_marca(quanto: float) -> Geo:
	for i in uv.size():
		uv[i].y -= quanto
	return self

## Separa os triângulos: [o resto, os que ficam inteiros acima de y]. Um pilar que sobe do chão fica inteiro, com o topo. Só posição, normal e cor.
func partir(y: float) -> Array[Geo]:
	var r: Array[Geo] = [Geo.new(), Geo.new()]
	var pecas := _pecas()
	for i in range(0, v.size(), 3):
		var caixa: AABB = pecas[i / 3]
		var pilar := caixa.position.y < y and maxf(caixa.size.x, caixa.size.z) < PILAR
		var g := r[1 if not pilar and minf(v[i].y, minf(v[i + 1].y, v[i + 2].y)) > y else 0]
		for k in range(i, i + 3):
			g.v.append(v[k])
			g.n.append(n[k])
			g.c.append(c[k])
	return r

## Para cada triângulo, a caixa da peça de que ele faz parte: o que se toca num vértice é uma peça só.
func _pecas() -> Array[AABB]:
	var pai := {}
	var raiz := func(k: Vector3i) -> Vector3i:
		while pai[k] != k:
			k = pai[k]
		return k
	var chaves: Array[Vector3i] = []
	for p in v:
		chaves.append(Vector3i((p * 200).round()))
		pai[chaves[-1]] = chaves[-1]
	for i in range(0, v.size(), 3):
		for k in [i + 1, i + 2]:
			pai[raiz.call(chaves[k])] = raiz.call(chaves[i])
	var caixas := {}
	for i in v.size():
		var k: Vector3i = raiz.call(chaves[i])
		caixas[k] = caixas[k].expand(v[i]) if caixas.has(k) else AABB(v[i], Vector3.ZERO)
	var r: Array[AABB] = []
	for i in range(0, v.size(), 3):
		r.append(caixas[raiz.call(chaves[i])])
	return r

func malha() -> ArrayMesh:
	var m := ArrayMesh.new()
	if v.is_empty():
		return m
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	if uv: a[Mesh.ARRAY_TEX_UV] = uv
	if eixo: a[Mesh.ARRAY_TEX_UV2] = eixo
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

static func posta(x: float, y: float, z: float, giro := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, giro), Vector3(x, y, z))

## De uma malha pronta para triângulos soltos.
static func de_malha(m: ArrayMesh) -> Geo:
	var g := Geo.new()
	var a := m.surface_get_arrays(0)
	var indice: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in indice:
		g.v.append(a[Mesh.ARRAY_VERTEX][i])
		g.n.append(a[Mesh.ARRAY_NORMAL][i])
		g.c.append(a[Mesh.ARRAY_COLOR][i])
	return g

## Objetos de um arquivo de modelos, já no lugar e com a cor nos vértices. A frente olha para +z.
static func ler_modelos(arquivo: String) -> Dictionary[String, ArrayMesh]:
	var r: Dictionary[String, ArrayMesh] = {}
	var cena: Node = load("res://arte/modelos/%s.glb" % arquivo).instantiate()
	for o: MeshInstance3D in cena.find_children("*", "MeshInstance3D", true, false):
		r[o.name] = superficie(o, 0, cena)
	cena.free()
	return r

## Uma superfície de um modelo, com a posição do objeto aplicada.
static func superficie(o: MeshInstance3D, i: int, cena: Node) -> ArrayMesh:
	var t := Transform3D.IDENTITY
	var p: Node = o
	while p != cena and p is Node3D:
		t = p.transform * t
		p = p.get_parent()
	var de := o.mesh.surface_get_arrays(i)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = t * (de[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	a[Mesh.ARRAY_NORMAL] = Transform3D(t.basis.orthonormalized(), Vector3.ZERO) * (de[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	a[Mesh.ARRAY_INDEX] = de[Mesh.ARRAY_INDEX]
	if de[Mesh.ARRAY_COLOR]:
		var cores: PackedColorArray = de[Mesh.ARRAY_COLOR]
		for k in cores.size(): # o arquivo traz luz linear; aqui as cores são guardadas como na tela
			cores[k] = cores[k].linear_to_srgb()
		a[Mesh.ARRAY_COLOR] = cores
	else:
		a[Mesh.ARRAY_TEX_UV] = de[Mesh.ARRAY_TEX_UV]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m
