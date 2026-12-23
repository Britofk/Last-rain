extends Node
## Abre o jogo de verdade, passeia e guarda fotos da tela. Uso:
## godot --path . res://testes/robo.tscn --windowed --resolution 1280x720 -- PASTA [lugares | combate | noite | base_a | base_b | anfitriao | visita]

var jogo: Node
var pasta := "user://"

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	pasta = a[0]
	Opcoes.arquivo = pasta.path_join("opcoes_%s.cfg" % (a[1] if a.size() > 1 else "x"))
	Salvos.pasta = pasta.path_join("mundos_" + (a[1] if a.size() > 1 else "lugares"))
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
	jogo._criar("", "Ana", "caio")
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
	jogo._criar("", "Ana", "caio")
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
	jogo._criar("", "Ana", "tonho")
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

## Noite, chuva, luzes, tábuas e construções; depois fecha, abre o mundo de novo e compara.
func noite() -> void:
	jogo._criar("", "Ana", "tonho")
	await espera(1)
	var m := Rede._mundo
	m.enxame.mentes.clear()
	m.estado.ocos.clear()
	m._muda_em = 1e9
	var j := m.estado.jogadores["1"] as Estado.Jogador
	for tipo: String in ["madeira", "madeira", "madeira", "madeira", "madeira", "madeira", "madeira", "lanterna", "pilha", "pregos"]:
		j.itens["n%d" % j.itens.size()] = Estado.novo_item(tipo)
	var janela: Movel = m.moveis.values().filter(func(o: Movel) -> bool: return o.tipo == "janela" and o.em_x and m.terreno.cabe(o.x + 0.5, o.z + 1.4) and m.mapa.tipo("chao", o.x, o.z + 1) == "grama")[0]
	levar(janela.x + 0.5, janela.z + 1.4, PI)
	await espera(0.5)
	for i in 2:
		await toque(KEY_B)
		await espera(1.1)
		if i: await foto("n_pregando")
		await espera(1.3)
	confere("duas tábuas na janela", janela.tabuas == 2)
	await foto("n_tabuas")
	levar(33.5, 31.5, 0.8)
	await espera(0.3)
	Rede.pedir("fabricar", { receita = "bau" })
	confere("baú construído", await ate(func() -> bool: return m.estado.construcoes.size() == 1))
	await foto("n_bau")
	levar(30.5, 31.5, 0.8)
	await espera(0.3)
	j.itens.nx = Estado.novo_item("madeira")
	j.itens.ny = Estado.novo_item("madeira")
	Rede.pedir("fabricar", { receita = "fogueira" })
	confere("fogueira feita", await ate(func() -> bool: return m.estado.construcoes.size() == 2))
	await toque(KEY_TAB)
	await espera(0.3)
	await foto("n_mochila")
	await toque(KEY_TAB)
	m.minutos = 19 * 60 + 5
	await espera(1)
	await foto("n_tarde")
	m.minutos = 23 * 60
	await espera(1.6)
	await foto("n_fogueira")
	await toque(KEY_L)
	levar(12, 33, 0.8)
	await espera(1.2)
	await foto("n_rua")
	var casa: Dictionary = m.mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "interior")[0]
	for t in 80:
		var x: float = casa.x + 1 + randf() * (casa.largura - 2)
		var z: float = casa.z + 1 + randf() * (casa.fundo - 2)
		if m.terreno.cabe(x, z):
			levar(x, z, 0.5)
			break
	m._chuva = 1.0
	m._chuva_alvo = 1.0
	await espera(1.2)
	await foto("n_casa_chuva")
	m.minutos = 13 * 60
	levar(33, 30, 0.8)
	await espera(1.2)
	await foto("n_chuva")
	confere("sem erro de quadro: %d fps" % Engine.get_frames_per_second(), Engine.get_frames_per_second() > 40)
	Rede._salvar_em = 0
	await espera(0.3)
	confere("salva sozinho", Salvos.listar().size() == 1 and Rede._salvar_em > Rede.agora() + 50)
	var antes := m.estado.retrato()
	jogo._hud.sair.emit()
	await espera(1)
	confere("salvou ao sair", Salvos.listar().size() >= 1)
	await foto("n_menu")
	jogo._menu._nome.text = "ana"
	jogo._menu._ao_continuar(Salvos.listar()[0].arquivo)
	confere("voltou ao mundo", await ate(func() -> bool: return eu() != null))
	await espera(1)
	var depois := Rede._mundo.estado.retrato()
	for parte: String in ["objetos", "construcoes", "recipientes", "chao"]:
		confere("igual: " + parte, antes[parte] == depois[parte])
	confere("mesmo personagem no mesmo lugar", eu().personagem == "tonho" and Vector2(eu().x, eu().z).distance_to(Vector2(33, 30)) < 0.3 and eu().itens.size() == antes.jogadores["1"][-1].size() / 3)
	await foto("n_voltou")

## Dois jogos: constroem, o mundo fecha, abre de novo e cada um volta ao que tinha.
func base_a() -> void:
	jogo._criar("", "Ana", "caio")
	await espera(0.5)
	_anotar_codigo()
	var m := Rede._mundo
	confere("Beto entrou", await ate(func() -> bool: return m.estado.jogadores.size() == 2, 25))
	m._muda_em = 1e9
	var j: Estado.Jogador = m.estado.jogadores["2"]
	j.itens.clear()
	for tipo: String in ["martelo", "madeira", "madeira", "pregos", "violao"]:
		j.itens["b%d" % j.itens.size()] = Estado.novo_item(tipo)
	var o: Movel = m.moveis.values().filter(func(k: Movel) -> bool: return k.tipo == "janela" and k.em_x and m.terreno.cabe(k.x + 0.5, k.z + 1.1))[0]
	j.x = o.x + 0.5
	j.z = o.z + 1.1
	j.direcao = PI
	levar(o.x + 0.5, o.z + 2.4, PI)
	confere("Beto pregou duas tábuas", await ate(func() -> bool: return o.tabuas == 2, 14))
	m.minutos = 21 * 60 + 30
	m._chuva = 0.7
	m._chuva_alvo = 0.7
	j.vida = 44
	await espera(1)
	await foto("ba_antes")
	m.enxame.mentes.clear() # para ninguém se ferir na volta
	m.estado.ocos.clear()
	DirAccess.remove_absolute(pasta.path_join("codigo.txt"))
	var antes := m.estado.retrato()
	jogo._hud.sair.emit()
	await espera(1.5)
	var l := Salvos.listar()
	confere("na lista: " + str(l), l.size() == 1 and l[0].donos == { ana = "caio", beto = "jade" })
	jogo._menu._nome.text = "Ana"
	jogo._menu._ao_continuar(l[0].arquivo)
	await espera(1)
	_anotar_codigo()
	m = Rede._mundo
	confere("Beto voltou", await ate(func() -> bool: return m.estado.jogadores.size() == 2, 25))
	await espera(1)
	var depois := m.estado.retrato()
	for parte: String in ["objetos", "construcoes", "recipientes", "chao", "mortos"]:
		confere("igual: " + parte, antes[parte] == depois[parte])
	confere("hora e chuva seguem: %d, %d" % [m.estado.minutos, m.estado.chuva], m.estado.minutos in range(antes.minutos, antes.minutos + 6) and m.estado.chuva == 70)
	for i in 2:
		for campo: String in ["nome", "personagem", "x", "z", "itens", "mao"]:
			var n := Estado.Jogador.CAMPOS.find(campo)
			confere("jogador %d, %s" % [i + 1, campo], antes.jogadores[str(i + 1)][n] == depois.jogadores[str(i + 1)][n])
	await foto("ba_depois")
	await espera(2)

func _anotar_codigo() -> void:
	var f := FileAccess.open(pasta.path_join("codigo.txt"), FileAccess.WRITE)
	f.store_string(Rede.codigo)

func _entrar_pelo_codigo() -> void:
	var arquivo := pasta.path_join("codigo.txt")
	await ate(func() -> bool: return FileAccess.file_exists(arquivo), 25)
	await espera(0.3)
	var menu: Menu = jogo._menu
	menu._nome.text = "Beto"
	menu._codigo.text = FileAccess.get_file_as_string(arquivo)
	menu._codigo_mudou(menu._codigo.text)
	await ate(func() -> bool: return menu._cartas.caio.disabled)
	confere("Jade livre para Beto", not menu._cartas.jade.disabled)

func base_b() -> void:
	await _entrar_pelo_codigo()
	jogo._menu._personagem = "jade"
	jogo._menu._ao_entrar()
	await ate(func() -> bool: return eu() != null)
	await ate(func() -> bool: return "violao" in eu().tipos())
	for i in 2:
		await espera(0.6)
		await toque(KEY_B)
		confere("tábua %d à vista" % (i + 1), await ate(func() -> bool: return Rede.estado.objetos.values().any(func(o: Estado.Objeto) -> bool: return o.tabuas == i + 1), 5))
	confere("noite e chuva chegaram", await ate(func() -> bool: return Rede.estado.minutos > 21 * 60 and Rede.estado.chuva > 60))
	await foto("bb_antes")
	confere("aviso do fim", await ate(func() -> bool: return jogo._menu.visible, 10))
	await _entrar_pelo_codigo()
	jogo._menu._ao_entrar()
	confere("de volta como Jade", await ate(func() -> bool: return eu() != null) and eu().personagem == "jade" and "violao" in eu().tipos() and eu().vida == 44)
	await espera(1)
	await foto("bb_depois")
	await espera(2)
