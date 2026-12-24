extends Node3D
## Começo de tudo: carrega o vale, mostra o menu e abre a partida.
## "-- --servidor" abre só o servidor, sem janela nem personagem (use com --headless).

## Onde a câmera passeia atrás do menu.
const PASSEIO := { vila = Vector2(68, 82), teste = Vector2(26, 28) }

var _palco: Palco
var _cenario: Cenario
var _entrada: Entrada
var _som: Som
var _fotos := Fotos.new()
var _telas := CanvasLayer.new()
var _menu: Menu
var _hud: Hud
var _partida: Partida
var _tempo: Tempo

func _ready() -> void:
	if "--servidor" in OS.get_cmdline_user_args():
		var erro := Rede.criar(Regras.PORTA_PADRAO, "servidor", "Servidor")
		print(erro if erro else "Mundo aberto na porta %d (UDP). Código: %s" % [Regras.PORTA_PADRAO, Rede.codigo])
		if erro:
			get_tree().quit(1)
		return
	get_tree().auto_accept_quit = false # avisa os outros antes de fechar
	add_child(_telas)
	var espera := Estilo.texto("Carregando o vale…", 22, Estilo.BRUMA, "600")
	espera.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_telas.add_child(espera)
	await get_tree().process_frame
	await get_tree().process_frame
	_palco = Palco.new()
	add_child(_palco)
	await _fotos.tirar(self)
	_montar(Rede.mapa_novo)
	_tempo = Tempo.new(_palco)
	add_child(_tempo)
	_tempo.limpar()
	_som = Som.new()
	add_child(_som)
	_entrada = Entrada.new()
	add_child(_entrada)
	_entrada.zoom.connect(_palco.zoom)
	_entrada.arrastar.connect(_palco.arrastar)
	_entrada.mudo.connect(func() -> void: _hud.alternar_som())
	Rede.entrou.connect(_jogar)
	Rede.soube.connect(_soube)
	Rede.recusou.connect(func(motivo: String) -> void:
		if Rede.dono(): # abriu um mundo guardado, mas o personagem escolhido não serve
			Rede.fechar()
		_menu.avisar(motivo))
	Rede.salvou.connect(func(certo: bool) -> void:
		if _hud and is_instance_valid(_hud):
			_hud.avisar("Mundo salvo" if certo else "Não consegui salvar o mundo. Confira o espaço no disco."))
	Rede.terminou.connect(_voltar)
	Rede.conexao_caiu.connect(func() -> void: _hud.sem_conexao(true))
	Rede.conexao_voltou.connect(func() -> void: _hud.sem_conexao(false))
	_menu = Menu.new()
	_menu.montar(_fotos.retratos)
	_menu.criar.connect(func(nome: String, personagem: String) -> void: _criar("", nome, personagem))
	_menu.entrar.connect(func(codigo: String, nome: String, personagem: String) -> void: Rede.ligar(codigo, Rede.entrar.bind(nome, personagem)))
	_menu.conferir.connect(func(codigo: String) -> void: Rede.ligar(codigo, Rede.consultar.bind(_menu.nome())))
	_menu.continuar.connect(_criar)
	_menu.apagar.connect(func(arquivo: String) -> void:
		Salvos.apagar(arquivo)
		_menu.mundos(Salvos.listar()))
	_telas.add_child(_menu)
	_menu.mundos(Salvos.listar())
	espera.queue_free()

## O mundo parado do mapa pedido. Quem entra pode encontrar outro mapa, se o mundo é de antes da Vila.
func _montar(qual: String) -> void:
	if _cenario:
		if _cenario.mapa.nome == qual:
			return
		_cenario.free()
	_cenario = Cenario.new()
	_cenario.montar(Mapa.abrir(qual), Geo.ler_modelos("objetos"), Palco.PARA_SOL, Palco.PARA_CAMERA)
	add_child(_cenario)

func _criar(arquivo: String, nome: String, personagem: String) -> void:
	var erro := Rede.criar(Rede.porta_padrao, arquivo, "Mundo de " + nome.strip_edges())
	if erro:
		_menu.avisar(erro)
	else:
		Rede.entrar(nome, personagem)

func _soube(quantos: int) -> void:
	_menu.avisar("Este mundo já tem quatro jogadores." if quantos >= Regras.MAX_JOGADORES else "")

func _jogar() -> void:
	_montar(Rede.mapa)
	_menu.esperar(false)
	_menu.avisar("")
	_menu.hide()
	_hud = Hud.new()
	_hud.montar(_fotos.retratos, _fotos.icones, _som, Rede.codigo)
	_hud.sair.connect(func() -> void:
		Rede.sair()
		_voltar(""))
	_hud.renascer.connect(func(personagem: String) -> void: Rede.pedir("renascer", { personagem = personagem }))
	_telas.add_child(_hud)
	_palco.soltar()
	_entrada.agachado = false
	_entrada.ligada = true
	get_viewport().gui_release_focus()
	_partida = Partida.new()
	_partida.palco = _palco
	_partida.cenario = _cenario
	_partida.entrada = _entrada
	_partida.som = _som
	_partida.hud = _hud
	_partida.tempo = _tempo
	add_child(_partida)

func _voltar(motivo: String) -> void:
	if not _partida:
		return
	_partida.queue_free()
	_hud.queue_free()
	_partida = null
	_entrada.ligada = false
	_palco.soltar()
	_cenario.limpar()
	_tempo.limpar()
	for fundo: String in ["mata", "agua", "chuva", "grilos"]:
		_som.fundo(fundo, 0)
	_menu.mundos(Salvos.listar())
	_menu.show()
	_menu.avisar(motivo)

func _process(dt: float) -> void:
	if _cenario and not _partida: # passeio atrás do menu
		var meio: Vector2 = PASSEIO[_cenario.mapa.nome]
		_palco.mirar(Vector3(meio.x + sin(Rede.agora() / 14) * 6, 0, meio.y), false)
		_cenario.atualizar(meio, meio)
		_palco.atualizar(minf(dt, 0.1))

func _notification(o_que: int) -> void:
	if o_que == NOTIFICATION_WM_CLOSE_REQUEST:
		await Rede.sair()
		get_tree().quit()
