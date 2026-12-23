class_name Fotos
extends RefCounted
## Retratos dos personagens e ícones dos itens, tirados dos próprios modelos quando o jogo abre.

var retratos := {}
var icones := {}

func tirar(dono: Node) -> void:
	var corpos := []
	for p: Dictionary in Regras.PERSONAGENS:
		var b := Boneco.new(Boneco.de_jogador(p.id))
		b.animar(0.4)
		corpos.append(b)
	var foto := await _revelar(dono, corpos, 4, 384, 1.84, Vector3(1.2, 0.67, 4).normalized(), 0.83)
	for i in Regras.PERSONAGENS.size():
		retratos[Regras.PERSONAGENS[i].id] = _recorte(foto, i, 4, 384)

	var modelos := Itens3D.modelos().duplicate()
	modelos.bau = Pecas.bau().malha()
	modelos.fogueira = Geo.ler_modelos("objetos").fogueira
	var tipos := modelos.keys()
	var pecas := []
	var frente := Vector3.ONE.normalized()
	var ponta := (Vector3(1, 0, -1).normalized() + Vector3(-1, 2, -1).normalized()).normalized()
	for t: String in tipos:
		var m := MeshInstance3D.new()
		m.mesh = modelos[t]
		m.material_override = Boneco.material(null)
		var b := m.mesh.get_aabb()
		var arma := b.size.z > 0.75 and not t in ["bau", "fogueira"]
		if arma: # compridas: em pé na diagonal da foto, de face
			m.basis = Basis(frente.cross(ponta), frente, ponta)
			if b.size.y > 2 * b.size.x:
				m.basis = m.basis * Basis(Vector3.BACK, PI / 2)
		var raio := 0.0
		for v: Vector3 in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			raio = maxf(raio, v.distance_to(b.get_center()))
		m.basis = m.basis.scaled(Vector3.ONE * 0.98 / raio)
		m.position = -(m.basis * b.get_center())
		var caixa := Node3D.new()
		caixa.add_child(m)
		pecas.append(caixa)
	foto = await _revelar(dono, pecas, 6, 128, 2.0, frente, 0)
	for i in tipos.size():
		icones[tipos[i]] = _recorte(foto, i, 6, 128)

static func _recorte(foto: Texture2D, i: int, colunas: int, lado: int) -> AtlasTexture:
	var a := AtlasTexture.new()
	a.atlas = foto
	a.region = Rect2(i % colunas * lado, i / colunas * lado, lado, lado)
	return a

## Fotografa tudo de uma vez, numa grade.
func _revelar(dono: Node, nos: Array, colunas: int, lado: int, metros: float, para_camera: Vector3, altura: float) -> Texture2D:
	var linhas := ceili(nos.size() / float(colunas))
	var tela := SubViewport.new()
	tela.own_world_3d = true
	tela.transparent_bg = true
	tela.msaa_3d = Viewport.MSAA_4X
	tela.size = Vector2i(colunas * lado, linhas * lado)
	tela.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	dono.add_child(tela)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = metros * linhas
	cam.environment = Palco.ambiente(Environment.BG_CLEAR_COLOR)
	tela.add_child(cam)
	cam.look_at_from_position(para_camera * 30 + Vector3.UP * altura, Vector3.UP * altura)
	var luz := DirectionalLight3D.new()
	luz.light_color = Color("#ffe9c9")
	luz.light_energy = 0.8
	tela.add_child(luz)
	luz.look_at_from_position(Vector3(-1, 2.5, 2.5), Vector3.ZERO)
	for i in nos.size():
		tela.add_child(nos[i])
		nos[i].position = cam.basis.x * ((i % colunas) - (colunas - 1) / 2.0) * metros - cam.basis.y * (i / colunas - (linhas - 1) / 2.0) * metros
	for i in 2:
		await RenderingServer.frame_post_draw
	var foto := ImageTexture.create_from_image(tela.get_texture().get_image())
	tela.queue_free()
	return foto
