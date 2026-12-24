extends Node
## Abre o jogo de verdade, passeia e guarda fotos da tela. Uso:
## godot --path . res://testes/robo.tscn --windowed --resolution 1280x720 -- PASTA [lugares | combate | noite | base_a | base_b | anfitriao | visita | tiro | fogo | tiro_a | tiro_b | vila | vila_casas | vila_corrida | vila_a | visita_vila]
## Um jogador, na Vila: e_escada | e_briga | e_laje | e_salvar | e_prefeitura | e_prefeitura2 | e_prefeitura3 | e_posto | e_desempenho | e_subir1 a e_subir4 | e_garagem | e_porta15 | e_mira | e_quadros | e_antigos (cópias de mundos em PASTA/mundos_e_antigos)
## Sem janela (use --headless), com semente opcional depois do modo: cantos | perseguir

var jogo: Node
var pasta := "user://"

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	pasta = a[0]
	if a.size() > 1 and a[1] in ["cantos", "perseguir"]: # só o servidor, sem janela (use com --headless)
		await call(a[1])
		get_tree().quit()
		return
	Rede.porta_padrao = 2570 + absi(pasta.hash()) % 200 if a.size() < 3 else int(a[2]) # uma porta por pasta: vários testes juntos, e o a 2567 fica livre para quem está jogando
	Opcoes.arquivo = pasta.path_join("opcoes_%s.cfg" % (a[1] if a.size() > 1 else "x"))
	Salvos.pasta = pasta.path_join("mundos_" + (a[1] if a.size() > 1 else "lugares"))
	Rede.mapa_novo = "vila" if a.size() > 1 and (a[1].begins_with("vila") or a[1].begins_with("e_")) else "teste"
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
func apontar(x: float, z: float, y := 0.8) -> void:
	var e := InputEventMouseMotion.new()
	e.position = jogo._palco.camera.unproject_position(Vector3(x, y, z))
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

# ---------- escadas sem janela: correr, pular e esquivar nos cantos ----------

## Cada escada da Vila: { nome, pe, alto, sobe, larga }, com "pe" no térreo e "alto" no andar de cima.
func _escadas(m: Mapa) -> Array:
	var l := []
	var visto := {}
	for i in m.fundo_andar * m.largura:
		if not m.degrau[i] or visto.has(i):
			continue
		var d: Vector2i = Mapa.SOBE[m.degrau[i]]
		var x := i % m.largura
		var z := i / m.largura
		if m.na_escada(x - d.x + 0.5, z - d.y + 0.5):
			continue
		var lado := Vector2i(absi(d.y), absi(d.x))
		if m.na_escada(x - lado.x + 0.5, z - lado.y + 0.5):
			continue
		var larga := 2 if m.na_escada(x + lado.x + 0.5, z + lado.y + 0.5) else 1
		var n := 1
		while m.na_escada(x + d.x * n + 0.5, z + d.y * n + 0.5):
			n += 1
		var meio := Vector2(x + 0.5, z + 0.5) + Vector2(lado) * (larga - 1) * 0.5
		var nome := "?"
		for zz: Dictionary in m.zonas:
			if zz.tipo == "interior" and not zz.props.has("andar") and Mapa.dentro_da_zona(zz, x, z):
				nome = zz.nome
		if nome == "?":
			for zz: Dictionary in m.zonas:
				if zz.tipo == "interior" and zz.props.has("andar") and Mapa.dentro_da_zona(zz, x, z + m.fundo_andar):
					nome = zz.nome
		l.append({ nome = "%s %d,%d" % [nome, x, z], pe = meio - Vector2(d), alto = meio + Vector2(d) * n + Vector2(0, m.fundo_andar), sobe = Vector2(d), larga = larga, n = n })
	return l

func _copia(x: float, z: float) -> Estado.Oco:
	var c := Estado.Oco.new()
	c.x = x
	c.z = z
	return c

## Dá para sair a mais de "quanto" metros daqui andando? Devolve os pontos visitados quando não dá.
func _sai(t: Mapa, x: float, z: float, quanto := 1.5) -> bool:
	var fila := [Vector2(x, z)]
	var visto := {}
	var n := 0
	while n < fila.size() and n < 1500:
		var p: Vector2 = fila[n]
		n += 1
		if t.longe(x, z, p.x, p.y) > quanto:
			return true
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var c := _copia(p.x, p.y)
			Movimento.mover(t, c, d.x, d.y, 0.12)
			var k := Vector2i(roundi(c.x / 0.1), roundi(c.z / 0.1))
			if not visto.has(k):
				visto[k] = true
				fila.append(Vector2(c.x, c.z))
	return false

func cantos() -> void:
	seed(int(OS.get_cmdline_user_args()[2]) if OS.get_cmdline_user_args().size() > 2 else 1)
	var mapa := Mapa.abrir("vila")
	var total := {}
	for e: Dictionary in _escadas(mapa):
		var w := Mundo.new(mapa)
		w.enxame.mentes.clear()
		w.estado.ocos.clear()
		w._muda_em = 1e9
		var id := w.entrar("Ana", "caio")
		var j: Estado.Jogador = w.estado.jogadores[id]
		var c = w.controles[id]
		var t := w.terreno
		var falhas := {}
		var andares := 0
		var baus := 0
		for volta in 400:
			# Recomeça perto de uma das pontas de vez em quando.
			if volta % 10 == 0:
				var onde: Vector2 = [e.pe, e.alto][(volta / 10) % 2]
				for k in 300:
					var p := onde + Vector2(randf_range(-3, 3), randf_range(-3, 3))
					if t.cabe(p.x, p.y) and t.andar(p.y) == t.andar(onde.y) and (t.andar(p.y) == 0 or t.tipo("chao", floori(p.x), floori(p.y)) != ""):
						j.x = p.x
						j.z = p.y
						break
				for b: int in w.estado.construcoes.keys():
					w.estado.construcoes.erase(b)
					w.estado.recipientes.erase(b)
					t.demolir(b)
			var alvo: Vector2 = [e.pe, e.alto][randi() % 2] + Vector2(randf_range(-2, 2), randf_range(-2, 2))
			var rumo := t.rumo(j.x, j.z, alvo.x, alvo.y).normalized()
			var d := [rumo, e.sobe, -e.sobe, Vector2.from_angle(randi() % 8 * PI / 4)][randi() % 4] as Vector2
			var correr := randf() < 0.7
			var agachar := not correr and randf() < 0.3
			var faz := randf()
			for tique in randi_range(4, 30):
				c.folego = 100
				c.cansado = false
				j.vida = 100
				w.receber(id, "mover", { dx = d.x, dz = d.y, correr = correr, agachar = agachar })
				if tique == 2:
					if faz < 0.25:
						w.receber(id, "pular")
					elif faz < 0.4:
						w.receber(id, "esquivar")
					elif faz < 0.45:
						for k in 4:
							j.itens["m%d" % k] = Estado.novo_item("madeira")
							j.itens["p%d" % k] = Estado.novo_item("pregos")
						j.direcao = atan2(d.x, d.y)
						w.receber(id, "fabricar", { receita = "bau" if randf() < 0.5 else "fogueira" })
						if j.tarefa:
							for q in j.tarefa_dura + 2:
								w.passo()
							j.itens.clear()
							if w.estado.construcoes.size() > baus:
								baus = w.estado.construcoes.size()
								for b: int in w.estado.construcoes:
									var bx := b % t.largura + 0.5
									var bz := b / t.largura + 0.5
									if t.junto_da_escada(bx, bz):
										falhas["construiu na escada"] = Vector2(bx, bz)
				var antes := Vector2(j.x, j.z)
				var passando: bool = c.travessia != null
				w.passo()
				passando = passando or c.travessia != null
				var agora := Vector2(j.x, j.z)
				if passando:
					continue
				if t.andar(antes.y) != t.andar(agora.y):
					andares += 1
					if not t.na_escada(antes.x, antes.y) and not t.na_escada(agora.x, agora.y):
						falhas["trocou de andar fora da escada"] = [antes, agora]
				if not t.cabe(agora.x, agora.y, 0.28):
					falhas["dentro de parede ou móvel"] = [antes, agora]
				if t.andar(agora.y) == 1 and not t.na_escada(agora.x, agora.y) and t.tipo("chao", floori(agora.x), floori(agora.y)) == "":
					falhas["sobre o vão, sem piso"] = [antes, agora]
				var passo := t.rumo(antes.x, antes.y, agora.x, agora.y)
				if passo.length() > 0.6:
					falhas["salto de %.2f m num tique" % passo.length()] = [antes, agora]
				elif t.andar(antes.y) == t.andar(agora.y):
					for k in range(1, 5):
						var p := antes.lerp(agora, k / 5.0)
						if not t.cabe(p.x, p.y, 0.2):
							falhas["atravessou"] = [antes, agora]
			for q in 60: # o pulo e a travessia terminam antes de se procurar a saída
				if not c.ocupado():
					break
				w.passo()
			if not _sai(t, j.x, j.z):
				falhas["preso"] = [Vector2(j.x, j.z), "andar %d" % t.andar(j.z), "baús %d" % w.estado.construcoes.size()]
		print("%s (largura %d): %d trocas de andar; %s" % [e.nome, e.larga, andares, falhas if falhas else "sem falhas"])
		for k in falhas:
			total[k] = true
	confere("cantos: %s" % str(total.keys()), total.is_empty())

func perseguir() -> void:
	seed(int(OS.get_cmdline_user_args()[2]) if OS.get_cmdline_user_args().size() > 2 else 1)
	var mapa := Mapa.abrir("vila")
	for e: Dictionary in _escadas(mapa):
		var w := Mundo.new(mapa)
		w.enxame.mentes.clear()
		w.estado.ocos.clear()
		w._muda_em = 1e9
		var id := w.entrar("Ana", "caio")
		var j: Estado.Jogador = w.estado.jogadores[id]
		var t := w.terreno
		var sorteia := func(onde: Vector2) -> Vector2:
			for k in 500:
				var p: Vector2 = onde + Vector2(randf_range(-4, 4), randf_range(-4, 4))
				if t.cabe(p.x, p.y) and t.andar(p.y) == t.andar(onde.y) and (t.andar(p.y) == 0 or t.tipo("chao", floori(p.x), floori(p.y)) != ""):
					return p
			return onde
		var ruins := []
		var chegou := 0
		for volta in 30:
			var de: Vector2 = sorteia.call(e.pe if volta % 2 == 0 else e.alto)
			var ate: Vector2 = sorteia.call(e.alto if volta % 2 == 0 else e.pe)
			j.x = ate.x
			j.z = ate.y
			w.enxame.mentes.clear()
			w.estado.ocos.clear()
			var m: Enxame.Mente = w.enxame.mentes[w.enxame.por(0, de.x, de.y)]
			m.olhos = 1.0
			m.ouvidos = 1.0
			var perto := false
			var fora := ""
			for tique in 120 * Regras.TPS: # o Oco anda devagar, mais ainda na escada
				j.vida = 100
				if tique % 10 == 0:
					w.enxame.barulho(j.x, j.z, 30.0)
				w.passo()
				var o := m.corpo
				if j.vida < 100: # mordeu: chegou
					perto = true
					break
				if t.andar(o.z) == 1 and not t.na_escada(o.x, o.z) and t.tipo("chao", floori(o.x), floori(o.z)) == "":
					fora = "Oco sem piso em %.2f,%.2f" % [o.x, o.z]
			if perto:
				chegou += 1
			else:
				ruins.append("de %s para %s parou em %.2f,%.2f (andar %d), a %.2f m, estado %d" % [de.snappedf(0.01), ate.snappedf(0.01), m.corpo.x, m.corpo.z, t.andar(m.corpo.z), t.rumo(m.corpo.x, m.corpo.z, j.x, j.z).length(), m.corpo.acao])
			if fora:
				ruins.append(fora)
		print("%s: chegou %d de 30" % [e.nome, chegou])
		for r: String in ruins.slice(0, 5):
			print("   " + r)

# ---------- um jogador nos andares (modos "e_", sempre na Vila) ----------

## As teclas que andam em cada rumo do mundo, a partir do leste, em passos de 45 graus para o sul.
const RUMOS := [[KEY_D, KEY_S], [KEY_S], [KEY_S, KEY_A], [KEY_A], [KEY_W, KEY_A], [KEY_W], [KEY_W, KEY_D], [KEY_D]]
var _segurando := []

func rumar(d := Vector2.ZERO) -> void:
	var novas: Array = [] if d == Vector2.ZERO else RUMOS[posmod(roundi(d.angle() / (PI / 4)), 8)]
	for t: Key in _segurando:
		if not t in novas:
			tecla(t, false)
	for t: Key in novas:
		if not t in _segurando:
			tecla(t)
	_segurando = novas

## Caminho em passos de 25 cm, só nos oito rumos das teclas, com a mesma conta de colisão do jogo. Vazio se não há.
func _rota(x0: float, z0: float, x: float, z: float) -> Array:
	var t := Rede._mundo.terreno
	var chave := func(p: Vector2) -> Vector2i: return Vector2i(roundi(p.x * 8), roundi(p.y * 8))
	var fila := [Vector2(x0, z0)]
	var de := { chave.call(fila[0]): -1 }
	var n := 0
	while n < fila.size() and n < 30000:
		var p: Vector2 = fila[n]
		if p.distance_to(Vector2(x, z)) < 0.3:
			var rota := []
			while n >= 0:
				rota.push_front(fila[n])
				n = de[chave.call(fila[n])]
			return rota
		for k in 4: # reto: é andando reto que o personagem contorna a quina das portas
			var d := Vector2.from_angle(k * PI / 2)
			var c := _copia(p.x, p.y)
			if Movimento.levar(t, c, c.x + d.x * 0.25, c.z + d.y * 0.25) and not de.has(chave.call(Vector2(c.x, c.z))):
				de[chave.call(Vector2(c.x, c.z))] = n
				fila.append(Vector2(c.x, c.z))
		n += 1
	return []

## Anda só com o teclado até o ponto do mapa. Portas fechadas quem abre é o modo, antes.
func ir(x: float, z: float, s := 12.0, correr := false) -> bool:
	var j := eu_no_servidor()
	var rota := _rota(j.x, j.z, x, z)
	if rota.is_empty():
		confere("não há caminho de %.2f,%.2f até %.1f,%.1f" % [j.x, j.z, x, z], false)
		return false
	var fim := Rede.agora() + s
	if correr:
		tecla(KEY_SHIFT)
	var i := 1
	var antes := Vector2.INF
	var parou := Rede.agora()
	while i < rota.size() and Rede.agora() < fim:
		j = eu_no_servidor()
		var aqui := Vector2(j.x, j.z)
		if aqui.distance_to(rota[i]) < (0.2 if not correr else 0.3) or (i + 1 < rota.size() and aqui.distance_to(rota[i + 1]) < aqui.distance_to(rota[i])):
			i += 1
			continue
		var v := Rede._mundo.terreno.rumo(j.x, j.z, rota[i].x, rota[i].y)
		# Reto, como quem atravessa uma porta. Parado há um tempo, tenta o outro eixo.
		if aqui.distance_to(antes) > 0.03:
			antes = aqui
			parou = Rede.agora()
		var no_x := (absf(v.x) > absf(v.y)) != (fmod(maxf(0, Rede.agora() - parou - 0.4), 0.8) > 0.4)
		rumar(Vector2(signf(v.x), 0) if no_x else Vector2(0, signf(v.y)))
		await get_tree().process_frame
	rumar()
	if correr:
		tecla(KEY_SHIFT, false)
	j = eu_no_servidor()
	var chegou := Vector2(j.x, j.z).distance_to(Vector2(x, z)) < 0.8
	if not chegou:
		confere("andando até %.1f,%.1f parou em %.2f,%.2f" % [x, z, j.x, j.z], false)
	return chegou

## Vira-se para a porta à frente e a abre com a tecla E.
func abrir_porta(direcao: float) -> void:
	eu_no_servidor().direcao = direcao
	await espera(0.3)
	var antes := Rede._mundo.estado.objetos.values().map(func(o: Estado.Objeto) -> int: return o.estado)
	await toque(KEY_E)
	await espera(0.5)
	confere("a porta abriu com E", Rede._mundo.estado.objetos.values().map(func(o: Estado.Objeto) -> int: return o.estado) != antes)

func _vila_vazia(personagem := "caio") -> Mundo:
	jogo._criar("", "Ana", personagem)
	await espera(1)
	var m := Rede._mundo
	_sem_ocos()
	m._muda_em = 1e9
	m.minutos = 12 * 60
	return m

func _comodos(lista: Array, prefixo: String) -> void:
	for i in lista.size():
		if await ir(lista[i][0], lista[i][1], 14):
			await espera(0.5)
			await foto("%s%d" % [prefixo, i])

func e_prefeitura() -> void:
	await _vila_vazia()
	levar(181.5, 89.7, PI)
	await espera(1)
	await foto("pf_fora")
	await abrir_porta(PI)
	await foto("pf_porta")
	await _comodos([[181.5, 87.0], [175.0, 86.5], [176.5, 83.5], [174.5, 80.5], [185.5, 80.5], [185.5, 86.5]], "pf_t")

func e_prefeitura2() -> void:
	await _vila_vazia()
	levar(181.0, 85.6, PI)
	await espera(0.8)
	rumar(Vector2(0, -1))
	await espera(1.1)
	await foto("pf_subindo")
	rumar()
	await _comodos([[181.0, 271.5], [175.0, 272.5], [174.5, 278.5], [185.5, 278.5], [185.5, 272.5]], "pf_c")

## Desce da prefeitura e sai pela porta.
func e_prefeitura3() -> void:
	await _vila_vazia()
	levar(185.5, 278.5, PI)
	await espera(0.8)
	if await ir(181.0, 86.0, 25):
		await foto("pf_desceu")
		await ir(181.5, 87.3, 8)
		await abrir_porta(0.0)
		await ir(181.5, 91.5, 8)
		await espera(0.5)
		await foto("pf_saiu")

func e_posto() -> void:
	await _vila_vazia("dandara")
	levar(8.7, 120.5, -PI / 2)
	await espera(1)
	await foto("po_fora")
	await abrir_porta(-PI / 2)
	await _comodos([[6.0, 120.5], [4.5, 123.5], [4.5, 118.5], [4.5, 116.5], [6.0, 119.5]], "po_")
	await ir(9.0, 120.5, 14)
	await espera(0.5)
	await foto("po_saiu")

## Casa 2: sobe e desce com o teclado, pula, esquiva, agacha e constrói nas duas pontas.
func e_escada() -> void:
	var m := await _vila_vazia()
	levar(68.5, 45.5, PI)
	await espera(0.8)
	await foto("es_pe")
	for tecla_extra: Key in [KEY_SPACE, KEY_Q, KEY_C]:
		await toque(tecla_extra)
		await espera(0.25)
		await foto("es_pe_tecla%d" % tecla_extra)
		await espera(0.8)
	eu_no_servidor().x = 68.5
	eu_no_servidor().z = 45.5
	await espera(0.3)
	if eu().acao != Regras.Acao.AGACHADO:
		await toque(KEY_C)
	await toque(KEY_C) if eu().acao == Regras.Acao.AGACHADO else null
	rumar(Vector2(0, -1))
	await espera(1.1)
	await foto("es_subindo1")
	await espera(0.55)
	await foto("es_subindo2")
	rumar()
	await espera(0.4)
	await foto("es_parado_meio")
	for tecla_extra: Key in [KEY_SPACE, KEY_Q, KEY_C]:
		await toque(tecla_extra)
		await espera(0.2)
		await foto("es_meio_tecla%d" % tecla_extra)
		await espera(0.9)
		var j := eu_no_servidor()
		print("depois da tecla %s no meio: %.2f,%.2f altura %.2f" % [OS.get_keycode_string(tecla_extra), j.x, j.z, m.terreno.altura(j.x, j.z)])
	await toque(KEY_C)
	await ir(68.5, 232.4, 8)
	await espera(0.5)
	await foto("es_alto")
	for tecla_extra: Key in [KEY_SPACE, KEY_Q]:
		await toque(tecla_extra)
		await espera(0.2)
		await foto("es_alto_tecla%d" % tecla_extra)
		await espera(0.9)
		var j := eu_no_servidor()
		print("depois da tecla %s no alto: %.2f,%.2f altura %.2f" % [OS.get_keycode_string(tecla_extra), j.x, j.z, m.terreno.altura(j.x, j.z)])
	var j := eu_no_servidor()
	_dar(j, ["madeira", "madeira", "madeira", "madeira", "pregos", "pregos", "pregos", "pregos"])
	levar(67.5, 232.5, PI / 2)
	await espera(0.3)
	Rede.pedir("fabricar", { receita = "bau" })
	await espera(4)
	print("construções junto do alto da escada: ", m.estado.construcoes.size())
	await foto("es_bau_alto")

## Casa 2: um Oco sobe atrás, apanha e morde na escada; morre-se em cima, vira Oco ali e se volta.
func e_briga() -> void:
	var m := await _vila_vazia()
	var j := eu_no_servidor()
	_dar(j, ["taco"])
	levar(68.5, 232.4, 0.0)
	await espera(0.3)
	await toque(KEY_R)
	var id := m.enxame.por(0, 68.5, 45.6)
	var o: Estado.Oco = m.estado.ocos[id]
	m.enxame.mentes[id].olhos = 1.0
	m.enxame.mentes[id].ouvidos = 1.0
	var fim := Rede.agora() + 14
	while Rede.agora() < fim and not m.terreno.na_escada(o.x, o.z):
		m.enxame.barulho(j.x, j.z, 30)
		await espera(0.3)
	await espera(1.0)
	await foto("br_oco_subindo")
	while Rede.agora() < fim and j.vida == j.vida_maxima:
		m.enxame.barulho(j.x, j.z, 30)
		await get_tree().process_frame
	print("mordido com o Oco em %.2f,%.2f (altura %.2f) e eu altura %.2f" % [o.x, o.z, m.terreno.altura(o.x, o.z), m.terreno.altura(j.x, j.z)])
	await espera(0.15)
	await foto("br_mordida")
	var antes := o.feridas
	for i in 3:
		j.vida = 100
		j.direcao = 0.0
		await toque(KEY_F)
		await espera(0.25)
		await foto("br_golpe%d" % i)
		await espera(0.6)
	confere("o Oco apanhou na escada (%d), está em %.2f,%.2f altura %.2f, vivo %s" % [o.feridas - antes, o.x, o.z, m.terreno.altura(o.x, o.z), o.vivo], o.feridas != antes)
	_sem_ocos()
	levar(65.5, 234.5, 0.0)
	await espera(0.5)
	m._ferir("1", 999)
	await espera(1.5)
	await foto("br_morto")
	confere("virou Oco", await ate(func() -> bool: return j.virou, 10))
	await espera(1.5)
	await foto("br_virado")
	for k: Estado.Oco in m.estado.ocos.values():
		print("Oco do corpo em %.2f,%.2f andar %d" % [k.x, k.z, m.terreno.andar(k.z)])
	jogo._hud.renascer.emit("dandara")
	confere("renasceu", await ate(func() -> bool: return eu().vida > 0, 3))
	await espera(1)
	print("renasceu em %.2f,%.2f" % [eu().x, eu().z])
	await foto("br_voltou")

## Ocos em cima, vistos da rua: nas duas lajes aparecem em pé no piso; nos sobrados não aparecem.
func e_laje() -> void:
	var m := await _vila_vazia()
	var poe := func(x: float, z: float) -> void:
		var id := m.enxame.por(0, x, z)
		m.enxame.mentes[id].decide_em = 1e9
	for c: Array in [["c7", 54.0, 354.0, 54.0, 169.0], ["c7n", 52.0, 351.5, 47.5, 156.0], ["c19", 160.0, 308.0, 160.0, 125.0], ["c19o", 157.5, 312.0, 153.0, 118.0], ["c2", 65.5, 234.5, 66.0, 50.0], ["pf", 174.5, 278.5, 178.0, 92.0]]:
		_sem_ocos()
		poe.call(c[1], c[2])
		var eu_em := Vector2(c[3], c[4])
		if not m.terreno.cabe(eu_em.x, eu_em.y): # o lugar livre mais perto, para a foto ser de onde se chega andando
			eu_em = m.terreno.lugar_perto(eu_em.x, eu_em.y, func(bx: int, bz: int) -> bool: return m.terreno.cabe(bx + 0.5, bz + 0.5))
		levar(eu_em.x, eu_em.y, atan2(c[1] - eu_em.x, c[2] - 192 - eu_em.y))
		await espera(1.2)
		var ok: bool = m.terreno.cabe(eu_em.x, eu_em.y)
		var corpo: Partida.Corpo = jogo._partida._ocos.values()[-1]
		print("%s: eu em %s, cabe %s; Oco visível %s em %s" % [c[0], eu_em, ok, corpo.boneco.visible, corpo.boneco.position])
		await foto("lj_" + c[0])

## Salva no meio da escada e no andar de cima, sai e reabre.
func e_salvar() -> void:
	var m := await _vila_vazia()
	for c: Array in [["meio", 68.5, 42.6], ["cima", 65.5, 234.5], ["laje", 54.0, 354.0]]:
		m = Rede._mundo
		var j := eu_no_servidor()
		_dar(j, ["martelo", "violao", "maca"])
		levar(c[1], c[2], 0.0)
		var id := m.enxame.por(0, 68.5, 43.8) if c[0] == "cima" else ""
		if id:
			m.enxame.mentes[id].decide_em = 1e9
		Rede.pedir("largar", { item = "t2" })
		await espera(0.6)
		var antes := Vector2(j.x, j.z)
		var chao: int = m.estado.chao.size()
		var ocos := m.estado.ocos.values().map(func(o: Estado.Oco) -> Vector2: return Vector2(o.x, o.z))
		await foto("sv_%s_antes" % c[0])
		jogo._hud.sair.emit()
		await espera(1.2)
		jogo._menu._nome.text = "Ana"
		jogo._menu._ao_continuar(Salvos.listar()[0].arquivo)
		confere("voltou ao mundo", await ate(func() -> bool: return eu() != null))
		await espera(1.2)
		m = Rede._mundo
		var k := Vector2(eu().x, eu().z)
		confere("%s: voltou em %s (saiu de %s), altura %.2f, itens %s, chão %d de %d, ocos %s de %s" % [c[0], k, antes, m.terreno.altura(k.x, k.y), eu().tipos(), m.estado.chao.size(), chao, m.estado.ocos.values().map(func(o: Estado.Oco) -> Vector2: return Vector2(o.x, o.z)), ocos],
			k.distance_to(antes) < 0.1 and "martelo" in eu().tipos() and m.estado.chao.size() == chao)
		await foto("sv_%s_depois" % c[0])
		_sem_ocos()

## Abre uma cópia de cada mundo guardado que estiver na pasta, anda e golpeia.
func e_antigos() -> void:
	for mundo: Dictionary in Salvos.listar():
		var dono: String = mundo.donos.keys()[0] if mundo.donos else "Ana"
		jogo._menu._nome.text = dono
		jogo._menu._personagem = mundo.donos.get(dono, "caio")
		print("mundo %s: %s" % [mundo.arquivo, mundo])
		jogo._menu._ao_continuar(mundo.arquivo)
		confere("abriu " + mundo.arquivo, await ate(func() -> bool: return eu() != null, 8))
		if not eu():
			continue
		await espera(1.5)
		var antes := Vector2(eu().x, eu().z)
		await foto("an_%s_abriu" % mundo.arquivo)
		for d: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]:
			rumar(d)
			await espera(1.0)
			rumar()
			if antes.distance_to(Vector2(eu().x, eu().z)) > 0.7:
				break
		await toque(KEY_F)
		await toque(KEY_TAB)
		await espera(0.5)
		confere("andou e golpeou em %s (%.1f m, mapa %s, itens %s)" % [mundo.arquivo, antes.distance_to(Vector2(eu().x, eu().z)), Rede.mapa, eu().tipos()], antes.distance_to(Vector2(eu().x, eu().z)) > 0.7 and eu().golpes > 0)
		await foto("an_%s_jogando" % mundo.arquivo)
		await toque(KEY_TAB)
		jogo._hud.sair.emit()
		await espera(1.2)

## Quadros por segundo e passo do servidor, na rua, no térreo e em cima.
func e_desempenho() -> void:
	jogo._criar("", "Ana", "caio")
	await espera(1.5)
	var m := Rede._mundo
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for c: Array in [["rua", 94.0, 102.0], ["casa2_terreo", 65.0, 43.0], ["casa2_cima", 65.5, 234.5], ["pf_terreo", 181.0, 87.0], ["pf_cima", 175.0, 278.0], ["laje7", 54.0, 354.0]]:
		levar(c[1], c[2])
		await espera(2)
		var tempos: Array[float] = []
		var ultimo := Time.get_ticks_usec()
		var fim := Time.get_ticks_msec() + 4000
		while Time.get_ticks_msec() < fim:
			await get_tree().process_frame
			var agora := Time.get_ticks_usec()
			tempos.append((agora - ultimo) / 1000.0)
			ultimo = agora
			eu_no_servidor().vida = 100
		tempos.sort()
		var passos: Array[float] = []
		for i in 60:
			var a := Time.get_ticks_usec()
			m.passo()
			passos.append((Time.get_ticks_usec() - a) / 1000.0)
		passos.sort()
		var n := tempos.size()
		print("%s: %d quadros em 4 s; meio %.1f ms, 95%% %.1f, 99%% %.1f, pior %.1f; passo do servidor meio %.1f ms, pior %.1f; %d Ocos" % [c[0], n, tempos[n / 2], tempos[n * 95 / 100], tempos[n * 99 / 100], tempos[-1], passos[30], passos[-1], m.estado.ocos.size()])
		await foto("dp_" + c[0])

# ---------- escadas das casas, uma por uma ----------

func e_subir1() -> void: await _subir_casas(["Casa 2", "Casa 4"])
func e_subir2() -> void: await _subir_casas(["Casa 7", "Casa 10"])
func e_subir3() -> void: await _subir_casas(["Casa 13", "Casa 14"])
func e_subir4() -> void: await _subir_casas(["Casa 15", "Casa 19"])

## Quanto o pé de apoio está acima do piso ou do degrau debaixo dele. O osso fica no tornozelo: compare com o valor parado no chão.
func _pe_de_apoio(e: Dictionary) -> float:
	var ossos: Skeleton3D = jogo._partida._corpos["1"].boneco._ossos
	var menor := INF
	for nome: String in ["Foot.L", "Foot.R"]:
		var p := ossos.global_transform * ossos.get_bone_global_pose(ossos.find_bone(nome)).origin
		var s: float = (Vector2(p.x, p.z) - e.pe).dot(e.sobe) - 0.5
		menor = minf(menor, p.y - clampf(ceilf(s / Boneco.DEGRAU.x), 0, e.n / Boneco.DEGRAU.x) * Boneco.DEGRAU.y)
	return menor

## Anda para "d" até a condição valer, anotando a folga do pé de apoio enquanto está no meio da escada.
func _andar_ate(d: Vector2, e: Dictionary, folgas: Array[float], chegou: Callable, s := 8.0) -> bool:
	rumar(d)
	var ok := await ate(func() -> bool:
		var j := eu_no_servidor()
		var k := Rede._mundo.terreno.subida(j.x, j.z)
		if k > 0.2 and k < 0.8:
			folgas.append(_pe_de_apoio(e))
		return chegou.call(j, k), s)
	return ok

## Sobe e desce com o teclado; no alto, abre a porta que estiver à mão. De perto, para ver os pés.
func _subir_casas(casas: Array) -> void:
	var m := await _vila_vazia()
	jogo._entrada.zoom.emit(-1)
	var n := 0
	for e: Dictionary in _escadas(m.mapa):
		if not casas.any(func(c: String) -> bool: return e.nome.begins_with(c + " ")):
			continue
		var nome := "%s_%d" % [e.nome.get_slice(" ", 1), n]
		n += 1
		levar(e.pe.x, e.pe.y, atan2(e.sobe.x, e.sobe.y))
		await espera(1.0)
		var parado := _pe_de_apoio(e)
		await foto("su%s_a_pe" % nome)
		var folgas: Array[float] = []
		var subiu := await _andar_ate(e.sobe, e, folgas, func(_j: Estado.Jogador, k: float) -> bool: return k >= 0.42)
		await foto("su%s_b_subindo" % nome)
		subiu = subiu and await _andar_ate(e.sobe, e, folgas, func(j: Estado.Jogador, k: float) -> bool: return k < 0 and m.terreno.andar(j.z) == 1)
		await espera(0.12)
		rumar()
		await espera(0.6)
		await foto("su%s_c_alto" % nome)
		for o: Movel in m.moveis.values():
			var j := eu_no_servidor()
			if o.tipo == "porta" and m.estado.objetos[o.bloco].estado == Regras.PORTA.fechada and m.terreno.andar(o.z) == 1 and o.alcanca(m.terreno, j.x, j.z):
				await toque(KEY_E)
				await espera(0.7)
				await foto("su%s_d_porta" % nome)
				break
		var desceu := await _andar_ate(-e.sobe, e, folgas, func(_j: Estado.Jogador, k: float) -> bool: return k >= 0 and k <= 0.5)
		await foto("su%s_e_descendo" % nome)
		desceu = desceu and await _andar_ate(-e.sobe, e, folgas, func(j: Estado.Jogador, k: float) -> bool: return k < 0 and m.terreno.andar(j.z) == 0)
		rumar()
		folgas.sort()
		confere("%s subiu e desceu" % e.nome, subiu and desceu)
		print("  pé de apoio: parado %.3f; na escada de %.3f a %.3f, meio %.3f (%d quadros)" % [parado, folgas[0], folgas[-1], folgas[folgas.size() / 2], folgas.size()])

## Casas 2, 4 e 14: no térreo, em cima e de fora, para ver a cobertura da garagem.
func e_garagem() -> void:
	var m := await _vila_vazia()
	for casa: String in ["Casa 2", "Casa 4", "Casa 14"]:
		var e: Dictionary = _escadas(m.mapa).filter(func(k: Dictionary) -> bool: return k.nome.begins_with(casa + " "))[0]
		var l: Dictionary = m.mapa.zonas.filter(func(z: Dictionary) -> bool: return z.tipo == "predio" and z.nome == casa)[0]
		var frente: Vector2 = Vector2(0, 1).rotated(-deg_to_rad(l.props.giro))
		var fora: Vector2 = Vector2(l.x + l.largura / 2, l.z + l.fundo / 2) + frente * (l.fundo / 2 + 3.5)
		fora = m.terreno.lugar_perto(fora.x, fora.y, func(bx: int, bz: int) -> bool: return m.terreno.cabe(bx + 0.5, bz + 0.5))
		for p: Array in [["terreo", e.pe], ["cima", e.alto], ["fora", fora]]:
			levar(p[1].x, p[1].y, atan2(e.sobe.x, e.sobe.y))
			await espera(1.2)
			await foto("ga_%s_%s" % [casa.replace(" ", ""), p[0]])

## Casa 15, em cima: anda em volta das portas abertas junto da escada, para ver se a folha tapa o jogador.
func e_porta15() -> void:
	var m := await _vila_vazia()
	jogo._entrada.zoom.emit(-1)
	var e: Dictionary = _escadas(m.mapa).filter(func(k: Dictionary) -> bool: return k.nome.begins_with("Casa 15 "))[0]
	var n := 0
	for o: Movel in m.moveis.values():
		if o.tipo != "porta" or m.terreno.andar(o.z) != 1 or o.centro().distance_to(e.alto) > 4.5:
			continue
		var folha: Vector3 = jogo._partida.cenario.esquadrias.pecas[o.bloco].folha.global_transform * Vector3(0.45, 0, 0)
		var atras := Vector2(folha.x, folha.z + m.mapa.fundo_andar) # logo atrás da folha, visto da câmera
		for p: Vector2 in [atras - Vector2(0.45, 0), atras - Vector2(0, 0.45), atras - Vector2(0.75, 0.1), atras - Vector2(0.1, 0.75), o.centro()]:
			if m.terreno.cabe(p.x, p.y):
				levar(p.x, p.y, PI / 4)
				await espera(0.9)
				await foto("pt_%d" % n)
				n += 1

## Casa 2: do meio da escada, mira e atira num Oco no alto e em outro no pé dela.
func e_mira() -> void:
	var m := await _vila_vazia()
	jogo._entrada.zoom.emit(-1)
	var j := eu_no_servidor()
	var e: Dictionary = _escadas(m.mapa).filter(func(k: Dictionary) -> bool: return k.nome.begins_with("Casa 2 "))[0]
	for arma: String in ["besta", "pistola"]:
		for caso: Array in [["cima", e.alto, 1.0], ["baixo", e.pe, -1.0]]:
			_dar(j, [arma, "virote" if arma == "besta" else "municao_pistola"])
			j.itens.t0.usos = 1
			var meio: Vector2 = e.pe + e.sobe * 2.5
			levar(meio.x, meio.y, atan2(e.sobe.x * caso[2], e.sobe.y * caso[2]))
			await espera(0.7)
			await toque(KEY_R)
			await espera(0.4)
			var oco := _oco_parado(m, caso[1].x, caso[1].y)
			var nome := "mi_%s_%s" % [arma, caso[0]]
			var alvo: Vector2 = e.pe + e.sobe * (4.2 if caso[2] > 0 else 0.0) # em cima, o último degrau: dali o andar de cima ainda não aparece
			var alto := 0.8 + maxf(0, m.terreno.altura(alvo.x, alvo.y))
			apontar(alvo.x, alvo.y, alto)
			botao(MOUSE_BUTTON_LEFT, true)
			var fim := Rede.agora() + 1.3
			while Rede.agora() < fim:
				apontar(alvo.x, alvo.y, alto)
				await get_tree().process_frame
			confere(nome + ": mirando", j.mirando)
			await foto(nome + "_mira")
			var antes := j.tiros
			botao(MOUSE_BUTTON_LEFT, false)
			await espera(0.12)
			await foto(nome + "_atira")
			confere(nome + ": atirou", j.tiros == antes + 1)
			confere(nome + ": acertou de altura %.2f em altura %.2f" % [m.terreno.altura(j.x, j.z), m.terreno.altura(oco.x, oco.z)], await ate(func() -> bool: return oco.feridas > 0, 1.5))
			await espera(0.3)
			_sem_ocos()

## Tempo de cada quadro subindo e descendo sem parar, com a vila cheia: casa 2 e prefeitura.
func e_quadros() -> void:
	jogo._criar("", "Ana", "caio")
	await espera(1.5)
	var m := Rede._mundo
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for casa: String in ["Casa 2", "Casa 13", "Prefeitura"]:
		var e: Dictionary = _escadas(m.mapa).filter(func(k: Dictionary) -> bool: return k.nome.begins_with(casa + " "))[0]
		levar(e.pe.x, e.pe.y, atan2(e.sobe.x, e.sobe.y))
		await espera(2)
		var tempos: Array[float] = []
		var voltas := 0
		var sobe := 1.0
		var fim := Time.get_ticks_msec() + 10000
		var ultimo := Time.get_ticks_usec()
		while Time.get_ticks_msec() < fim:
			var j := eu_no_servidor()
			j.vida = 100
			var cima := m.terreno.andar(j.z) == 1
			if m.terreno.subida(j.x, j.z) < 0 and cima == (sobe > 0):
				sobe = -sobe
				voltas += 1
				print("  fim de trecho aos %.1f s" % ((Time.get_ticks_msec() - fim + 10000) / 1000.0))
			rumar(e.sobe * sobe)
			await get_tree().process_frame
			var agora := Time.get_ticks_usec()
			tempos.append((agora - ultimo) / 1000.0)
			ultimo = agora
		print("  acabou em altura %.2f, subida %.2f" % [m.terreno.altura(eu_no_servidor().x, eu_no_servidor().z), m.terreno.subida(eu_no_servidor().x, eu_no_servidor().z)])
		rumar()
		tempos.sort()
		var n := tempos.size()
		print("%s: %d trechos, %d quadros em 10 s; meio %.1f ms, 95%% %.1f, 99%% %.1f, pior %.1f; %d desenhos" % [casa, voltas, n, tempos[n / 2], tempos[n * 95 / 100], tempos[n * 99 / 100], tempos[-1], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
