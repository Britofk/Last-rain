extends Node
## Abre o jogo de verdade, passeia e guarda fotos da tela. Uso:
## godot --path . res://testes/robo.tscn --windowed --resolution 1280x720 -- PASTA [lugares | combate | noite | base_a | base_b | anfitriao | visita | tiro | fogo | tiro_a | tiro_b | vila | vila_casas | vila_corrida | vila_a | visita_vila]

var jogo: Node
var pasta := "user://"

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	pasta = a[0]
	Rede.porta_padrao = 2570 + absi(pasta.hash()) % 200 if a.size() < 3 else int(a[2]) # uma porta por pasta: vários testes juntos, e o a 2567 fica livre para quem está jogando
	Opcoes.arquivo = pasta.path_join("opcoes_%s.cfg" % (a[1] if a.size() > 1 else "x"))
	Salvos.pasta = pasta.path_join("mundos_" + (a[1] if a.size() > 1 else "lugares"))
	Rede.mapa_novo = "vila" if a.size() > 1 and a[1].begins_with("vila") else "teste"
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

## Passeio pela Vila do Calado. "vila" fotografa a cidade; "vila_casas", as vinte casas por fora e por dentro.
func vila() -> void:
	await foto("v_menu")
	jogo._criar("", "Ana", "dandara")
	await espera(2)
	await foto("v_inicio")
	_sem_ocos()
	for p: Array in [["igreja", 69, 80], ["praca", 60, 88], ["escola", 125, 88], ["quadra", 110, 78], ["mercado", 66, 146], ["farmacia", 114, 126], ["prefeitura", 181, 98], ["posto", 10, 105], ["feira", 114, 145], ["acude", 36, 170], ["acampamento", 17, 23], ["rua", 94, 102], ["estacionamento", 68, 112],
			["d_igreja", 66, 70], ["d_escola", 104, 66], ["d_mercado", 66, 132], ["d_farmacia", 110, 113]]:
		levar(p[1] + 0.5, p[2] + 0.5)
		await espera(0.9)
		await foto("v_" + p[0])

func _sem_ocos() -> void:
	Rede._mundo.enxame.mentes.clear()
	Rede._mundo.estado.ocos.clear()

## Corre pelas ruas com todos os Ocos soltos e anota quanto cada quadro demorou.
func vila_corrida() -> void:
	var a := Time.get_ticks_msec()
	jogo._criar("", "Ana", "caio")
	while not eu():
		await get_tree().process_frame
	print("abriu em %d ms" % (Time.get_ticks_msec() - a))
	await espera(2)
	for rota: Array in [[Vector2(50, 102), Vector2(150, 102)], [Vector2(94, 180), Vector2(94, 20)], [Vector2(60, 52), Vector2(140, 52)]]:
		var tempos: Array[float] = []
		var desenhos := 0
		var onde: Vector2 = rota[0]
		levar(onde.x, onde.y)
		await espera(1)
		var fim := Time.get_ticks_msec() + 4500
		var ultimo := Time.get_ticks_usec()
		while Time.get_ticks_msec() < fim and onde != rota[1]:
			await get_tree().process_frame
			var agora := Time.get_ticks_usec() # o delta do Godot é suavizado e esconde os engasgos
			var dt := (agora - ultimo) / 1e6
			ultimo = agora
			onde = onde.move_toward(rota[1], 8 * dt)
			levar(onde.x, onde.y)
			eu_no_servidor().vida = 100
			tempos.append(dt * 1000)
			desenhos = maxi(desenhos, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		tempos.sort()
		var n := tempos.size()
		print("rua: %d quadros, meio %.1f ms, 95%% %.1f ms, 99%% %.1f ms, pior %.1f ms, até %d desenhos, %d Ocos na tela" % [n, tempos[n / 2], tempos[n * 95 / 100], tempos[n * 99 / 100], tempos[-1], desenhos, jogo._partida._ocos.size()])
		await foto("rua%d" % int(onde.x))

func eu_no_servidor() -> Estado.Jogador:
	return Rede._mundo.estado.jogadores["1"]

func vila_casas() -> void:
	jogo._criar("", "Ana", "caio")
	await espera(1.5)
	_sem_ocos()
	var m := Rede._mundo
	var casas := m.mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "interior" and z.nome.begins_with("Casa"))
	for c: Dictionary in casas:
		for dentro in [false, true]:
			for t in 200:
				var x: float = c.x + randf() * c.largura if dentro else c.x + c.largura / 2 + randf_range(-3, 3)
				var z: float = c.z + randf() * c.fundo if dentro else c.z + c.fundo + randf_range(4, 6)
				if m.terreno.cabe(x, z):
					levar(x, z)
					break
			await espera(0.7)
			await foto("%s_%s" % [c.nome.replace(" ", ""), "dentro" if dentro else "fora"])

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
	jogo._hud.renascer.emit("dandara")
	confere("renasceu", await ate(func() -> bool: return eu().vida > 0 and eu().personagem == "dandara", 2))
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
	menu._personagem = "caio" # os dois com o mesmo corpo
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
	jogo._criar("", "Ana", "caio")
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
	jogo._criar("", "Ana", "caio")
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
	confere("mesmo personagem no mesmo lugar", eu().personagem == "caio" and Vector2(eu().x, eu().z).distance_to(Vector2(33, 30)) < 0.3 and eu().itens.size() == antes.jogadores["1"][Estado.Jogador.CAMPOS.find("itens")].size() / 3)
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
	confere("na lista: " + str(l), l.size() == 1 and l[0].donos == { ana = "caio", beto = "dandara" })
	jogo._menu._nome.text = "Ana"
	jogo._menu._ao_continuar(l[0].arquivo)
	await espera(1)
	_anotar_codigo()
	m = Rede._mundo
	confere("Beto voltou", await ate(func() -> bool: return m.estado.jogadores.size() == 2, 25))
	await espera(1)
	var depois := m.estado.retrato()
	for parte: String in ["objetos", "construcoes", "recipientes", "chao"]:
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

func base_b() -> void:
	await _entrar_pelo_codigo()
	jogo._menu._personagem = "dandara"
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
	confere("de volta como Dandara", await ate(func() -> bool: return eu() != null) and eu().personagem == "dandara" and "violao" in eu().tipos() and eu().vida == 44)
	await espera(1)
	await foto("bb_depois")
	await espera(2)

# ---------- dois jogos na Vila ----------

func vila_a() -> void:
	jogo._criar("", "Ana", "dandara")
	await espera(0.5)
	_anotar_codigo()
	var m := Rede._mundo
	confere("mundo novo abre na Vila", m.mapa.nome == "vila" and jogo._cenario.mapa.nome == "vila")
	confere("Beto entrou", await ate(func() -> bool: return m.estado.jogadores.size() == 2, 25))
	var b: Estado.Jogador = m.estado.jogadores["2"]
	_sem_ocos()
	# Beto diante de uma prateleira do mercado; Ana ao lado.
	var saque := Itens.recipientes(m.mapa)
	for r in saque.filter(func(k: Itens.Recipiente) -> bool: return k.tipo == "prateleira"):
		var achou := false
		for lado: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
			var p := Vector2(r.x + 0.5, r.z + 0.5) + lado * 0.95
			var q := p + Vector2(lado.y, lado.x) * 1.2
			var perto := Itens.recipiente_perto(m.terreno, saque, p.x, p.y, atan2(-lado.x, -lado.y))
			if m.terreno.cabe(p.x, p.y) and m.terreno.cabe(q.x, q.y) and perto and perto.r == r:
				b.x = p.x
				b.z = p.y
				b.direcao = atan2(-lado.x, -lado.y)
				levar(q.x, q.y, b.direcao)
				achou = true
				break
		if achou:
			break
	confere("Beto abriu a prateleira", await ate(func() -> bool: return m.estado.recipientes.size() > 0, 12))
	await espera(1)
	await foto("va_mercado")
	# Os dois na praça, com um Oco de cada aparência.
	b.x = 61.5
	b.z = 89.5
	levar(63.5, 89.5)
	for i in 6:
		m.enxame.por(Regras.Oco.COMUM if i < 5 else Regras.Oco.ENCHARCADO, 58.5 + i * 1.6, 95.5)
	await espera(1.2)
	await foto("va_praca")
	b.vida = 100
	confere("Ocos chegam à tela", jogo._partida._ocos.size() == 6)
	await espera(3)

func visita_vila() -> void: # começa com o outro mapa montado, para conferir a troca
	confere("começa no mapa de teste", jogo._cenario.mapa.nome == "teste")
	await _entrar_pelo_codigo()
	jogo._menu._personagem = "caio"
	jogo._menu._ao_entrar()
	confere("entrou", await ate(func() -> bool: return eu() != null))
	confere("trocou para a Vila", jogo._cenario.mapa.nome == "vila" and jogo._cenario.mapa.largura == 192)
	await espera(2.5)
	await toque(KEY_E)
	confere("mochila abriu com o móvel", await ate(func() -> bool: return jogo._hud.mochila.visible, 6))
	await espera(0.5)
	await foto("vb_mercado")
	await toque(KEY_TAB)
	confere("viu os Ocos da praça", await ate(func() -> bool: return Rede.estado.ocos.size() == 6, 8))
	await espera(1)
	await foto("vb_praca")
	confere("aviso do fim", await ate(func() -> bool: return jogo._menu.visible, 12))

# ---------- armas de atirar ----------

## Move o ponteiro até um lugar do chão, e aperta ou solta o botão esquerdo se pedido.
func apontar(x: float, z: float) -> void:
	var e := InputEventMouseMotion.new()
	e.position = jogo._palco.camera.unproject_position(Vector3(x, 0.8, z))
	get_viewport().push_input(e, true) # na medida da tela do jogo, não da janela

func botao(qual: MouseButton, desce: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = jogo._entrada.ponteiro
	e.button_index = qual
	e.pressed = desce
	get_viewport().push_input(e, true) # na medida da tela do jogo, não da janela

## Mantém o ponteiro no lugar por "s" segundos, porque a câmera anda enquanto mira.
func segurar_mira(x: float, z: float, s: float) -> void:
	var fim := Rede.agora() + s
	while Rede.agora() < fim:
		apontar(x, z)
		await get_tree().process_frame

## Um ponto com "d" metros livres para o leste.
func _raia(m: Mundo, d: float) -> Vector2:
	for n in 20000:
		var p := Vector2(randf_range(4, m.mapa.largura - d - 4), randf_range(4, m.mapa.fundo - 4))
		if m.terreno.cabe(p.x, p.y) and [0.0, 0.5, 1.0].all(func(k: float) -> bool: return m.mapa.tipo("chao", p.x + d * k, p.y) == "asfalto") and m.terreno.linha_livre(p.x, p.y, p.x + d, p.y) and Tiro.ate_onde(m.terreno, Tiro.ARMAS.rifle, 1, p.x, p.y, PI / 2) > d:
			return p
	return Vector2.INF

func _dar(j: Estado.Jogador, tipos: Array) -> void:
	j.itens.clear()
	j.mao = ""
	for tipo: String in tipos:
		j.itens["t%d" % j.itens.size()] = Estado.novo_item(tipo)

func _oco_parado(m: Mundo, x: float, z: float) -> Estado.Oco:
	var id := m.enxame.por(0, x, z)
	m.enxame.mentes[id].decide_em = 1e9
	return m.estado.ocos[id]

func _campo_de_tiro() -> Array:
	jogo._criar("", "Ana", "dandara")
	await espera(1)
	var m := Rede._mundo
	m.enxame.mentes.clear()
	m.estado.ocos.clear()
	m._muda_em = 1e9
	var j := m.estado.jogadores["1"] as Estado.Jogador
	jogo._entrada.zoom.emit(-1)
	var p := _raia(m, 16)
	levar(p.x, p.y, PI / 4)
	await espera(1)
	return [m, j, p]

## Sozinho: comer, beber, e o arco com pouca e muita força.
func tiro() -> void:
	var l := await _campo_de_tiro()
	var m: Mundo = l[0]
	var j: Estado.Jogador = l[1]
	var p: Vector2 = l[2]
	_dar(j, ["maca", "feijao", "agua", "arco", "flecha", "flecha", "flecha", "flecha"])
	for i: Array in [["t0", 0.5, "t_maca"], ["t1", 1.4, "t_feijao"], ["t2", 1.2, "t_agua"]]:
		Rede.pedir("usar", { item = i[0] })
		await espera(i[1])
		await foto(i[2])
		await ate(func() -> bool: return j.tarefa == Regras.Tarefa.NENHUMA, 5)
	await toque(KEY_R)
	await espera(0.4)
	confere("arco na mão", j.tipo_na_mao() == "arco")
	var oco := _oco_parado(m, p.x + 9, p.y)
	apontar(p.x + 9, p.y)
	botao(MOUSE_BUTTON_LEFT, true)
	await segurar_mira(p.x + 9, p.y, 0.45)
	await foto("t_arco_pouco")
	confere("mirando no servidor", j.mirando)
	botao(MOUSE_BUTTON_RIGHT, true)
	await espera(0.4)
	confere("botão direito baixa sem atirar", not j.mirando and j.tiros == 0 and j.itens.values().filter(func(i: Estado.Item) -> bool: return i.tipo == "flecha").size() == 4 and not jogo._hud.medidor.visible)
	botao(MOUSE_BUTTON_LEFT, false)
	botao(MOUSE_BUTTON_LEFT, true)
	await segurar_mira(p.x + 9, p.y, 2.0)
	await foto("t_arco_cheio")
	print("força %d" % j.forca)
	confere("corda cheia", j.forca > 90)
	botao(MOUSE_BUTTON_LEFT, false)
	await espera(0.12)
	await foto("t_arco_solta")
	confere("flecha acertou", await ate(func() -> bool: return oco.feridas > 0 or not m.estado.ocos.values().has(oco), 2))
	await espera(0.5)
	await foto("t_cravada")
	m.enxame.mentes.clear()
	m.estado.ocos.clear()
	var ossos: Skeleton3D = jogo._partida._corpos["1"].boneco._ossos
	for lado: String in ["L", "R"]:
		var ombro := ossos.find_bone("UpperArm." + lado)
		var mao := ossos.find_bone("Middle1." + lado)
		var tem := ossos.get_bone_global_pose(ombro).origin.distance_to(ossos.get_bone_global_pose(mao).origin)
		confere("braço %s sem esticar (%.2f)" % [lado, tem], tem < 0.55)
	# Para o chão: a flecha volta a ser item.
	var no_chao: int = m.estado.chao.size()
	j.folego = 100
	apontar(p.x + 9, p.y)
	botao(MOUSE_BUTTON_LEFT, true)
	await segurar_mira(p.x + 9, p.y, 0.8)
	botao(MOUSE_BUTTON_LEFT, false)
	confere("flecha ficou no chão", await ate(func() -> bool: return m.estado.chao.size() > no_chao, 3))
	await espera(0.6)
	await foto("t_no_chao")

## Besta e armas de fogo: recarregar, mirar, atirar.
func fogo() -> void:
	var l := await _campo_de_tiro()
	var m: Mundo = l[0]
	var j: Estado.Jogador = l[1]
	var p: Vector2 = l[2]
	var oco: Estado.Oco
	for arma: Array in [["besta", "virote"], ["pistola", "municao_pistola"], ["espingarda", "cartucho"], ["rifle", "municao_rifle"]]:
		_dar(j, arma)
		j.itens.t0.usos = 0
		await espera(0.4) # a lista nova precisa chegar à tela
		await toque(KEY_R)
		await espera(0.3)
		await toque(KEY_T)
		await espera(0.6)
		await foto("t_%s_recarrega" % arma[0])
		confere(arma[0] + " recarregou", await ate(func() -> bool: return j.itens.has("t0") and j.itens.t0.usos > 0, 6))
		oco = _oco_parado(m, p.x + 7, p.y)
		var antes := j.tiros
		apontar(p.x + 7, p.y)
		botao(MOUSE_BUTTON_LEFT, true)
		await segurar_mira(p.x + 7, p.y, 1.3)
		await foto("t_%s_mira" % arma[0])
		botao(MOUSE_BUTTON_LEFT, false)
		await espera(0.1)
		await foto("t_%s_atira" % arma[0])
		confere(arma[0] + " atirou", j.tiros == antes + 1)
		confere(arma[0] + " acertou", await ate(func() -> bool: return oco.feridas > 0, 1.5))
		m.enxame.mentes.clear()
		m.estado.ocos.clear()
		await espera(0.5)

## Dois jogos: Beto atira e come; Ana, no outro jogo, vê tudo.
func tiro_a() -> void:
	jogo._criar("", "Ana", "caio")
	await espera(0.5)
	_anotar_codigo()
	var m := Rede._mundo
	confere("Beto entrou", await ate(func() -> bool: return m.estado.jogadores.size() == 2, 25))
	m._muda_em = 1e9
	m.enxame.mentes.clear()
	m.estado.ocos.clear()
	var j: Estado.Jogador = m.estado.jogadores["2"]
	var p := _raia(m, 14)
	j.x = p.x
	j.z = p.y
	levar(p.x + 1, p.y + 2.5, PI)
	_dar(j, ["arco", "flecha", "flecha", "violao"])
	var oco := _oco_parado(m, p.x + 8, p.y)
	confere("Beto mirando à vista", await ate(func() -> bool: return j.mirando and j.forca > 80, 15))
	await foto("ta_vendo")
	var corpo: Boneco = jogo._partida._corpos["2"].boneco
	confere("arco puxado na tela de Ana (%.2f)" % corpo.bracos._puxado, corpo.bracos.mirando and corpo.bracos._puxado > 0.6)
	confere("flecha voando na tela de Ana", await ate(func() -> bool: return jogo._partida._voos._voos.size() > 0, 5))
	confere("acertou o Oco", await ate(func() -> bool: return oco.feridas > 0, 3))
	_dar(j, ["maca"])
	confere("Beto comendo na tela de Ana", await ate(func() -> bool: return corpo.bracos._come == "maca", 8))
	await espera(0.5)
	await foto("ta_comendo")
	await espera(3)

func tiro_b() -> void:
	await _entrar_pelo_codigo()
	jogo._menu._personagem = "dandara"
	jogo._menu._ao_entrar()
	await ate(func() -> bool: return eu() != null)
	await ate(func() -> bool: return "violao" in eu().tipos())
	await espera(1)
	await toque(KEY_R)
	confere("arco na mão", await ate(func() -> bool: return eu().tipo_na_mao() == "arco", 2))
	var o: Estado.Oco = Rede.estado.ocos.values()[0]
	apontar(o.x, o.z)
	botao(MOUSE_BUTTON_LEFT, true)
	var ate_quando := Rede.agora() + 2.2
	var andou := Vector2(o.x, o.z)
	while Rede.agora() < ate_quando: # o Oco anda: a mira vai junto
		o = Rede.estado.ocos.values()[0]
		apontar(o.x, o.z)
		await get_tree().process_frame
	print("o Oco andou %.1f m" % andou.distance_to(Vector2(o.x, o.z)))
	await foto("tb_mira")
	confere("servidor confirmou a mira", eu().mirando)
	botao(MOUSE_BUTTON_LEFT, false)
	confere("atirou", await ate(func() -> bool: return eu().tiros == 1, 2))
	confere("viu acertar", await ate(func() -> bool: return Rede.estado.ocos.values().any(func(k: Estado.Oco) -> bool: return k.feridas > 0), 3))
	await ate(func() -> bool: return "maca" in eu().tipos(), 5)
	await espera(0.3)
	Rede.pedir("usar", { item = "t0" })
	await espera(2.5)
