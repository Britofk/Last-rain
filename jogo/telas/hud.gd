class_name Hud
extends Control
## O que fica por cima do jogo: medidores, avisos, teclas, mochila e a tela de morte.

signal sair
signal renascer(personagem: String)

const MEDIDORES := [["comida", "Comida", "#2b2a24", "#b98a4a"], ["agua", "Água", "#2b2a24", "#5b93a6"], ["folego", "Fôlego", "#26302c", "#7fa06a"], ["vida", "Vida", "#3a2422", "#b9483a"]]
const TECLAS := [["W A S D", "andar"], ["Shift", "correr"], ["C", "agachar"], ["Espaço", "pular"], ["Espaço 2×", "esquivar"], ["E", "abrir e vasculhar"], ["Tab", "mochila"], ["R", "trocar arma"], ["T", "recarregar"], ["F", "empurrar"], ["L", "lanterna"], ["B", "pregar tábua"], ["X", "tirar tábua"], ["Clique", "bater, ou segurar para mirar"], ["Roda", "zoom, segure e arraste para ver o mapa"], ["F11", "tela cheia"]]

var mochila: Mochila
var medidor := Medidor.new()
var _retratos: Dictionary
var _som: Som
var _nomes := Control.new()
var _medidores := {}
var _estados := Estilo.caixa_horizontal(6)
var _lista := Estilo.caixa_vertical(4)
var _dicas := Estilo.caixa_horizontal(18)
var _tarefa := Estilo.caixa_vertical(5)
var _tarefa_nome := Estilo.sombra(Estilo.texto("", 16, Estilo.PAPEL, "600"))
var _tarefa_barra := _barra(120, 8, Color(Estilo.NOITE, 0.82), Estilo.CAPA)
var _dor := TextureRect.new()
var _morte := PanelContainer.new()
var _morte_titulo := Estilo.texto("", 64, Estilo.PAPEL, "700")
var _morte_texto := Estilo.texto("", 16, Estilo.BRUMA)
var _morte_cartas := Estilo.caixa_horizontal(10)
var _conexao := PanelContainer.new()
var _botao_som: Button
## O que cada parte mostra agora, para só refazer o que mudou.
var _antes := {}
var _hora := Estilo.sombra(Estilo.texto("", 20, Estilo.PAPEL, "600"))
var _aviso := Estilo.sombra(Estilo.texto("", 18, Estilo.PAPEL, "600"))
var _some: Tween

func montar(retratos: Dictionary, icones: Dictionary, som: Som, codigo: String) -> void:
	_retratos = retratos
	_som = som
	theme = Estilo.tema()
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_nomes.set_anchors_preset(PRESET_FULL_RECT)
	_nomes.mouse_filter = MOUSE_FILTER_IGNORE # senão ela engole os cliques do jogo inteiro
	add_child(_nomes)
	add_child(medidor)
	_montar_dor()
	_topo(codigo)
	_canto(_painel(_lista, Vector2(14, 8)), PRESET_TOP_RIGHT)
	_lista.custom_minimum_size.x = 160

	var teclas := HFlowContainer.new()
	teclas.add_theme_constant_override("h_separation", 12)
	teclas.add_theme_constant_override("v_separation", 5)
	teclas.custom_minimum_size.x = 640
	for t: Array in TECLAS:
		teclas.add_child(_tecla(t[0], t[1], 14))
	_canto(teclas, PRESET_BOTTOM_LEFT)

	var corpo := Estilo.caixa_vertical(6)
	_estados.alignment = BoxContainer.ALIGNMENT_END
	corpo.add_child(_estados)
	for m: Array in MEDIDORES:
		var h := Estilo.caixa_horizontal(10)
		var rotulo := Estilo.texto(m[1], 16, Estilo.BRUMA, "600")
		rotulo.custom_minimum_size.x = 52
		var barra := _barra(180, 12, Color(m[2]), Color(m[3]))
		barra.size_flags_vertical = SIZE_SHRINK_CENTER
		var numero := Estilo.texto("", 18, Estilo.PAPEL, "600")
		numero.custom_minimum_size.x = 30
		numero.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for c: Control in [rotulo, barra, numero]:
			h.add_child(c)
		var p := _painel(h, Vector2(14, 3))
		p.size_flags_horizontal = SIZE_SHRINK_END
		corpo.add_child(p)
		_medidores[m[0]] = [barra, numero, Color(m[3])]
	_canto(corpo, PRESET_BOTTOM_RIGHT)

	_canto(_painel(_hora, Vector2(14, 5)), PRESET_CENTER_TOP, Vector2(0, 16))
	_aviso.modulate.a = 0
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_canto(_aviso, PRESET_CENTER_TOP, Vector2(0, 66))
	_canto(_dicas, PRESET_CENTER_BOTTOM, Vector2(0, 124))
	_tarefa_nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tarefa.add_child(_tarefa_nome)
	_tarefa.add_child(_tarefa_barra)
	_canto(_tarefa, PRESET_CENTER)
	_tarefa.offset_top = 58
	_tarefa.offset_bottom = 58
	mochila = Mochila.new()
	mochila.icones = icones
	mochila.hide()
	add_child(mochila)
	_conexao.add_child(Estilo.texto("Conexão perdida. Tentando voltar…", 18))
	_canto(_conexao, PRESET_CENTER)
	_conexao.hide()
	_montar_morte()

func _montar_dor() -> void:
	var g := Gradient.new()
	g.offsets = [0.0, 0.62, 1.0]
	g.colors = [Color(0.59, 0.09, 0.06, 0), Color(0.59, 0.09, 0.06, 0), Color(0.59, 0.09, 0.06, 0.75)]
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.05, 1.05)
	_dor.texture = t
	_dor.set_anchors_preset(PRESET_FULL_RECT)
	_dor.mouse_filter = MOUSE_FILTER_IGNORE
	_dor.modulate.a = 0
	add_child(_dor)

func _topo(codigo: String) -> void:
	var h := Estilo.caixa_horizontal(10)
	h.add_child(Estilo.texto("Código", 16, Estilo.BRUMA, "600"))
	h.add_child(Estilo.texto(codigo, 24, Estilo.PAPEL, "600"))
	var copiar := _botao("Copiar código", func() -> void: DisplayServer.clipboard_set(codigo))
	copiar.pressed.connect(func() -> void:
		copiar.text = "Copiado"
		await get_tree().create_timer(2).timeout
		copiar.text = "Copiar código")
	h.add_child(copiar)
	_botao_som = _botao("", alternar_som)
	h.add_child(_botao_som)
	_mostrar_som()
	h.add_child(Estilo.texto("Volume", 16, Estilo.BRUMA, "600"))
	var volume := HSlider.new()
	volume.step = 5
	volume.value = _som.volume * 100
	volume.custom_minimum_size.x = 92
	volume.focus_mode = FOCUS_NONE
	volume.size_flags_vertical = SIZE_SHRINK_CENTER
	volume.value_changed.connect(func(v: float) -> void: _som.ajustar(v / 100))
	h.add_child(volume)
	h.add_child(_botao("Salvar e sair" if Rede.dono() else "Sair", sair.emit))
	_canto(_painel(h, Vector2(12, 7)), PRESET_TOP_LEFT)

func relogio(minutos: int, chuva: int) -> void:
	if _mudou("relogio", [minutos, chuva > 0]):
		var h := minutos % 1440
		_hora.text = "Dia %d · %02d:%02d%s" % [Regras.dia(minutos), h / 60, h % 60, " · Chuva" if chuva else ""]

## Frase curta no alto da tela, que some sozinha.
func avisar(t: String) -> void:
	_aviso.text = t
	if _some:
		_some.kill()
	_aviso.modulate.a = 1
	_some = create_tween()
	_some.tween_property(_aviso, "modulate:a", 0.0, 1.0).set_delay(4.5)

func _montar_morte() -> void:
	_morte.add_theme_stylebox_override("panel", Estilo.caixa(Color(0.055, 0.07, 0.07, 0.78), Color.TRANSPARENT, Vector2(24, 24), 0))
	_morte.set_anchors_preset(PRESET_FULL_RECT)
	var v := Estilo.caixa_vertical(14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	for l: Label in [_morte_titulo, _morte_texto]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	_morte_cartas.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_morte_cartas)
	_morte.add_child(v)
	_morte.hide()
	add_child(_morte)

## Prende num canto da tela; dali o painel cresce para dentro.
func _canto(c: Control, onde: LayoutPreset, margem := Vector2(16, 16)) -> void:
	add_child(c)
	c.set_anchors_preset(onde)
	var x := [margem.x, 0.0, -margem.x][int(c.anchor_left * 2)] as float
	var y := [margem.y, 0.0, -margem.y][int(c.anchor_top * 2)] as float
	c.offset_left = x
	c.offset_right = x
	c.offset_top = y
	c.offset_bottom = y
	c.grow_horizontal = [GROW_DIRECTION_END, GROW_DIRECTION_BOTH, GROW_DIRECTION_BEGIN][int(c.anchor_left * 2)]
	c.grow_vertical = [GROW_DIRECTION_END, GROW_DIRECTION_BOTH, GROW_DIRECTION_BEGIN][int(c.anchor_top * 2)]

static func _painel(dentro: Control, margem: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Estilo.caixa(Color(Estilo.NOITE, 0.82), Color.TRANSPARENT, margem))
	p.add_child(dentro)
	return p

## Botão que não rouba o teclado do jogo.
static func _botao(s: String, f: Callable) -> Button:
	var b := Estilo.botao(s, f, "Pequeno")
	b.focus_mode = FOCUS_NONE
	return b

static func _barra(l: float, a: float, fundo: Color, cor: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = 1
	b.step = 0.001
	b.show_percentage = false
	b.custom_minimum_size = Vector2(l, a)
	b.add_theme_stylebox_override("background", Estilo.caixa(fundo, Color.TRANSPARENT, Vector2.ZERO, 3))
	b.add_theme_stylebox_override("fill", Estilo.caixa(cor, Color.TRANSPARENT, Vector2.ZERO, 3))
	return b

static func _tecla(tecla: String, acao: String, tamanho := 16) -> Control:
	var h := Estilo.caixa_horizontal(5)
	h.mouse_filter = MOUSE_FILTER_IGNORE
	var k := _painel(Estilo.texto(tecla, 13, Estilo.PAPEL, "600"), Vector2(7, 1))
	k.size_flags_vertical = SIZE_SHRINK_CENTER
	k.mouse_filter = MOUSE_FILTER_IGNORE
	h.add_child(k)
	h.add_child(Estilo.sombra(Estilo.texto(acao, tamanho)))
	return h

## Verdadeiro se "valor" é diferente do que esta parte mostrava.
func _mudou(parte: String, valor: Variant) -> bool:
	if _antes.has(parte) and _antes[parte] == valor:
		return false
	_antes[parte] = valor
	return true

func etiqueta(nome: String) -> Label:
	var l := Estilo.sombra(Estilo.texto(nome, 16, Estilo.PAPEL, "600"))
	_nomes.add_child(l)
	return l

func lista(jogadores: Dictionary, eu: String) -> void:
	var l := []
	for id: String in jogadores:
		var j: Estado.Jogador = jogadores[id]
		l.append([j.nome + (" (você)" if id == eu else ""), "sem conexão" if not j.conectado else Regras.personagem(j.personagem).nome if j.vida else "morto", j.conectado and j.vida > 0])
	if not _mudou("lista", l):
		return
	Estilo.limpar(_lista)
	for i: Array in l:
		var h := Estilo.caixa_horizontal(18)
		var nome := Estilo.texto(i[0])
		nome.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(nome)
		h.add_child(Estilo.texto(i[1], 14, Estilo.BRUMA))
		h.modulate.a = 1.0 if i[2] else 0.55
		_lista.add_child(h)

func corpo(j: Estado.Jogador) -> void:
	var baixo: int = Regras.CORPO.baixo
	for m: String in _medidores:
		var v: int = j.get(m)
		if not _mudou(m, [v, j.vida_maxima]):
			continue
		_medidores[m][0].value = v / float(j.vida_maxima if m == "vida" else 100)
		_medidores[m][1].text = str(v)
		_medidores[m][0].get_theme_stylebox("fill").bg_color = Estilo.CAPA if m != "vida" and v < baixo else _medidores[m][2]
	var e := []
	if j.sangrando: e.append("Sangrando")
	if j.escondido: e.append("Escondido na moita")
	elif j.acao in [Regras.Acao.AGACHADO, Regras.Acao.ANDAR_AGACHADO]: e.append("Agachado, em silêncio")
	if j.folego < 25: e.append("Sem fôlego")
	if j.comida < baixo: e.append("Com fome" if j.comida else "Morrendo de fome")
	if j.agua < baixo: e.append("Com sede" if j.agua else "Morrendo de sede")
	if j.doente: e.append("Doente")
	if j.curando: e.append("Melhorando")
	if j.luz:
		var melhor := 0
		for i: Estado.Item in j.itens.values():
			melhor = maxi(melhor, i.usos if i.tipo == "lanterna" else 0)
		e.append("Lanterna %d%%" % melhor)
	if j.itens.has(j.mao):
		var i: Estado.Item = j.itens[j.mao]
		var a := Tiro.arma(i.tipo)
		if a:
			var sobra := 0
			for k: Estado.Item in j.itens.values():
				sobra += k.usos if k.tipo == a.municao else 0
			e.append("%s %d/%d · %d" % [Itens.ITENS[i.tipo].nome, i.usos, a.pente, sobra] if a.has("pente") else "%s · %d flechas" % [Itens.ITENS[i.tipo].nome, sobra])
		else: e.append("%s %d%%" % [Itens.ITENS[i.tipo].nome, roundi(100.0 * i.usos / Itens.usos(i.tipo))])
	if not _mudou("estados", e):
		return
	Estilo.limpar(_estados)
	for t: String in e:
		var p := _painel(Estilo.texto(t, 16, Estilo.PAPEL, "600"), Vector2(10, 1))
		var ruim := t in ["Sangrando", "Doente"] or t.begins_with("Morrendo")
		var bom := t in ["Escondido na moita", "Melhorando"]
		(p.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Color("#7a2a20") if ruim else Color("#3f5a35") if bom else Color(Estilo.NOITE, 0.82)
		_estados.add_child(p)

func dicas(d: Array) -> void:
	if _mudou("dicas", d):
		Estilo.limpar(_dicas)
		for i: Array in d:
			_dicas.add_child(_tecla(i[0], i[1]))

func tarefa(nome: String, feito: float) -> void:
	_tarefa.visible = nome != ""
	_tarefa_nome.text = nome
	_tarefa_barra.value = feito

func doer() -> void:
	_dor.modulate.a = 1
	create_tween().tween_property(_dor, "modulate:a", 0.0, 0.65).set_ease(Tween.EASE_OUT)

func sem_conexao(sim: bool) -> void:
	_conexao.visible = sim

func alternar_som() -> void:
	_som.alternar()
	_mostrar_som()

func _mostrar_som() -> void:
	_botao_som.text = "Ligar som" if _som.mudo else "Desligar som"

func morte(j: Estado.Jogador, livres: Array) -> void:
	if not _mudou("morte", [j.vida > 0, j.virou, j.personagem, livres]):
		return
	if j.vida:
		_morte.hide()
		return
	if not _morte.visible:
		_morte.show()
		_morte.modulate.a = 0
		create_tween().tween_property(_morte, "modulate:a", 1.0, 1.2).set_delay(1)
	_morte_titulo.text = Regras.personagem(j.personagem).nome + " morreu"
	_morte_texto.text = "O corpo ainda está quente." if not j.virou else "O corpo se levantou e agora anda com os Ocos. Escolha quem continua."
	Estilo.limpar(_morte_cartas)
	for id: String in livres:
		var c := Estilo.carta(Regras.personagem(id), _retratos[id], false, func() -> void: renascer.emit(id))
		c.focus_mode = FOCUS_NONE
		_morte_cartas.add_child(c)
