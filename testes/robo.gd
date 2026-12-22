extends Node
## Abre o jogo de verdade, passeia e guarda fotos da tela. Uso:
## godot --path . res://testes/robo.tscn --windowed --resolution 1280x720 -- PASTA [lugares | combate | anfitriao | visita]

var jogo: Node
var pasta := "user://"

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	pasta = a[0]
	jogo = load("res://jogo/principal.tscn").instantiate()
	add_child(jogo)
	while not jogo._menu:
		await get_tree().process_frame
	await espera(1.5)
	await call(a[1] if a.size() > 1 else "lugares")
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)

func espera(s: float) -> void:
	await get_tree().create_timer(s).timeout

func foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta.path_join(nome + ".png"))
	print("foto %s: %d fps, %d desenhos, %d mil triângulos" % [nome, Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])

func eu() -> Estado.Jogador:
	return Rede.estado.jogadores.get(Rede.eu)

func tecla(t: Key, desce := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = t
	e.keycode = t
	e.pressed = desce
	Input.parse_input_event(e)

func toque(t: Key) -> void:
	tecla(t)
	await espera(0.05)
	tecla(t, false)

## Só para fotos: põe o personagem num lugar.
func levar(x: float, z: float, direcao := 0.0) -> void:
	var j: Estado.Jogador = Rede._mundo.estado.jogadores["1"]
	j.x = x
	j.z = z
	j.direcao = direcao

func lugares() -> void:
	await foto("menu")
	jogo._criar("Ana", "caio")
	await espera(2)
	await foto("inicio")
	var m := Rede._mundo
	var casas := m.mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "interior")
	for i in casas.size():
		var c: Dictionary = casas[i]
		for t in 60:
			var x: float = c.x + randf() * c.largura
			var z: float = c.z + randf() * c.fundo
			if m.terreno.cabe(x, z):
				levar(x, z)
				break
		await espera(1.2)
		await foto("casa%d" % i)
	levar(16, 50)
	await espera(1.5)
	await foto("acude")

# ---------- dois jogos abertos: um "anfitriao" e um "visita" ----------

func confere(o_que: String, certo: bool) -> void:
	print(("certo " if certo else "ERRADO ") + o_que)

## Espera a condição, no máximo por "s" segundos.
func ate(condicao: Callable, s := 6.0) -> bool:
	var fim := Rede.agora() + s
	while Rede.agora() < fim:
		if condicao.call():
			return true
		await get_tree().process_frame
	return false

func anfitriao() -> void:
	jogo._criar("Ana", "caio")
	await espera(0.5)
	var f := FileAccess.open(pasta.path_join("codigo.txt"), FileAccess.WRITE)
	f.store_string(Rede.codigo)
	f.close()
	var m := Rede._mundo
	confere("visita entrou", await ate(func() -> bool: return m.estado.jogadores.size() == 2, 25))
	await espera(4.5)
	await foto("a_dois")
	# Vasculhar de verdade, com a tecla E.
	var saque := Itens.recipientes(m.mapa)
	for n in 5000:
		var r := saque[randi() % saque.size()]
		var d := Vector2.from_angle(randf() * TAU) * 0.9
		var x := r.x + d.x
		var z := r.z + d.y
		var perto := Itens.recipiente_perto(m.terreno, saque, x, z, atan2(-d.x, -d.y))
		if r.tipo == "armario" and m.terreno.cabe(x, z) and perto and perto.r == r:
			levar(x, z, atan2(-d.x, -d.y))
			break
	await espera(0.6)
	await toque(KEY_E)
	await espera(0.7)
	await foto("a_vasculhando")
	confere("móvel aberto", await ate(func() -> bool: return m.estado.recipientes.size() > 0 and jogo._hud.mochila.visible, 8))
	var j: Estado.Jogador = m.estado.jogadores["1"]
	for tipo: String in ["pano", "pano", "tabua", "taco", "agua", "enlatado"]:
		if Itens.ITENS.has(tipo):
			var i := Estado.Item.new()
			i.tipo = tipo
			i.usos = Itens.usos(tipo)
			j.itens["teste" + str(j.itens.size())] = i
	await espera(0.4)
	await foto("a_mochila")
	var tinha := j.itens.size()
	for id: String in j.itens.keys():
		Rede.pedir("largar", { item = id })
		break
	await espera(0.4)
	confere("largou no chão", j.itens.size() == tinha - 1 and m.estado.chao.size() > 0)
	await toque(KEY_R)
	await espera(0.3)
	confere("arma na mão", j.mao != "")
	await toque(KEY_ESCAPE)
	await espera(0.3)
	await foto("a_armado")
	# Derruba a conexão da visita; ela precisa voltar sozinha.
	for quem: int in Rede._donos:
		if quem != 1:
			multiplayer.multiplayer_peer.disconnect_peer(quem)
	confere("queda notada", await ate(func() -> bool: return m.estado.jogadores.values().any(func(k: Estado.Jogador) -> bool: return not k.conectado), 3))
	confere("visita voltou", await ate(func() -> bool: return m.estado.jogadores.values().all(func(k: Estado.Jogador) -> bool: return k.conectado), 10))
	await espera(1)
	m._ferir("1", 999)
	await espera(2.8)
	await foto("a_morte")
	confere("corpo virou Oco", await ate(func() -> bool: return j.virou, 15))
	await espera(0.2)
	await foto("a_escolher")
	jogo._hud.renascer.emit("jade")
	confere("renasceu", await ate(func() -> bool: return eu().vida > 0 and eu().personagem == "jade", 2))
	await espera(0.6)
	confere("tela de morte sumiu", not jogo._hud._morte.visible)
	jogo._hud.sair.emit()
	await espera(1)
	confere("menu de volta", jogo._menu.visible and not Rede.conectado())

func visita() -> void:
	var arquivo := pasta.path_join("codigo.txt")
	await ate(func() -> bool: return FileAccess.file_exists(arquivo), 25)
	await espera(0.3)
	var menu: Menu = jogo._menu
	menu._nome.text = "Beto"
	menu._codigo.text = FileAccess.get_file_as_string(arquivo).to_lower()
	menu._codigo_mudou(menu._codigo.text)
	confere("menu mostra Caio ocupado", await ate(func() -> bool: return menu._cartas.caio.disabled))
	await foto("b_menu")
	menu._ao_entrar()
	if not await ate(func() -> bool: return eu() != null):
		confere("entrou: " + menu._aviso.text, false)
		return
	var id := Rede.eu
	await espera(0.5)
	var antes := Vector2(eu().x, eu().z)
	tecla(KEY_W)
	await espera(0.8)
	tecla(KEY_W, false)
	await espera(0.3)
	confere("andou %.1f m" % antes.distance_to(Vector2(eu().x, eu().z)), antes.distance_to(Vector2(eu().x, eu().z)) > 1)
	await toque(KEY_SPACE)
	await toque(KEY_SPACE)
	confere("esquivou", await ate(func() -> bool: return eu().esquivas > 0, 1))
	await espera(1)
	await toque(KEY_F)
	confere("golpeou", await ate(func() -> bool: return eu().golpes > 0, 1))
	await toque(KEY_C)
	confere("agachou", await ate(func() -> bool: return eu().acao == Regras.Acao.AGACHADO, 1.5))
	await toque(KEY_C)
	await foto("b_dois")
	confere("viu a queda", await ate(func() -> bool: return jogo._hud._conexao.visible, 30))
	confere("voltou ao mesmo personagem", await ate(func() -> bool: return not jogo._hud._conexao.visible, 10) and Rede.eu == id and eu() != null)
	confere("aviso no fim: ", await ate(func() -> bool: return menu.visible, 20))
	print(menu._aviso.text)
	await espera(0.3)
	await foto("b_fim")

## Briga com um Oco, corre, pula a cerca, e mede o som que sai.
func combate() -> void:
	jogo._criar("Ana", "tonho")
	await espera(1)
	var m := Rede._mundo
	var oco: Estado.Oco = null
	for o: Estado.Oco in m.estado.ocos.values():
		if m.terreno.cabe(o.x + 1, o.z) and m.terreno.linha_livre(o.x, o.z, o.x + 1, o.z):
			oco = o
			break
	levar(oco.x + 1, oco.z, -PI / 2)
	var feridas := oco.feridas
	var pico := -99.0
	var pior := 0.0
	var fim := Rede.agora() + 9
	var bate := 0.0
	var fotos := 0
	while Rede.agora() < fim and eu().vida:
		await get_tree().process_frame
		pico = maxf(pico, AudioServer.get_bus_peak_volume_left_db(0, 0))
		pior = maxf(pior, get_process_delta_time())
		if Rede.agora() > bate:
			bate = Rede.agora() + 0.5
			toque(KEY_F)
			if fotos < 3 and Rede.agora() > fim - 8:
				fotos += 1
				await espera(0.18)
				await foto("c_briga%d" % fotos)
				await espera(0.2) # guardar a foto trava um quadro
	confere("o Oco apanhou (%d golpes)" % (oco.feridas - feridas), oco.feridas != feridas)
	confere("saiu som (pico %.0f dB)" % pico, pico > -60)
	print("pior quadro: %.0f ms; vida %d" % [pior * 1000, eu().vida if eu() else 0])
	if not eu().vida:
		return
	# Porta: abre e fecha.
	for o in Movel.listar(m.mapa):
		if o.tipo != "porta":
			continue
		var c := o.centro()
		for d: Vector2 in [Vector2(0, 0.9), Vector2(0.9, 0), Vector2(0, -0.9), Vector2(-0.9, 0)]:
			var p := c + d
			var perto := Movel.perto(m.terreno, Movel.listar(m.mapa), p.x, p.y, atan2(-d.x, -d.y))
			if m.terreno.cabe(p.x, p.y) and perto and perto.bloco == o.bloco:
				levar(p.x, p.y, atan2(-d.x, -d.y))
				await espera(0.5)
				var antes: int = m.estado.objetos[o.bloco].estado
				await toque(KEY_E)
				await espera(0.7)
				var aberta: int = m.estado.objetos[o.bloco].estado
				await foto("c_porta")
				await toque(KEY_E)
				await espera(0.4)
				confere("porta abriu e fechou", aberta == 1 - antes and m.estado.objetos[o.bloco].estado == antes)
				return
