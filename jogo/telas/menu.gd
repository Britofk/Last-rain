class_name Menu
extends Control
## Tela inicial: escolher personagem, criar um mundo ou entrar no de alguém.

signal criar(nome: String, personagem: String)
signal entrar(codigo: String, nome: String, personagem: String)
## Código completo digitado: dá para perguntar quem está lá.
signal conferir(codigo: String)

var _cartas := {}
var _nome := LineEdit.new()
var _codigo := LineEdit.new()
var _aviso := Estilo.texto("", 16, Estilo.ALERTA)
var _criar: Button
var _entrar: Button
var _personagem := ""

func montar(retratos: Dictionary) -> void:
	theme = Estilo.tema()
	set_anchors_preset(PRESET_FULL_RECT)
	var fundo := TextureRect.new()
	var g := Gradient.new()
	g.offsets = [0.0, 0.42, 1.0]
	g.colors = [Color(Estilo.NOITE, 0.96), Color(Estilo.NOITE, 0.96), Color(Estilo.NOITE, 0.5)]
	var gt := GradientTexture2D.new()
	gt.gradient = g
	fundo.texture = gt
	fundo.set_anchors_preset(PRESET_FULL_RECT)
	add_child(fundo)
	var v := Estilo.caixa_vertical(16)
	v.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	v.grow_vertical = GROW_DIRECTION_BOTH
	v.offset_left = 80
	v.custom_minimum_size.x = 660
	add_child(v)
	var titulo := Estilo.caixa_vertical(0)
	titulo.add_child(Estilo.texto("Última Chuva", 86, Estilo.PAPEL, "700"))
	titulo.add_child(Estilo.texto("Choveu dezenove dias sem parar no Vale do Calado. Depois, o silêncio.", 16, Estilo.BRUMA))
	v.add_child(titulo)
	v.add_child(Estilo.texto("Quem é você?", 22, Estilo.PAPEL, "600"))
	var linha := Estilo.caixa_horizontal(10)
	var grupo := ButtonGroup.new()
	for p: Dictionary in Regras.PERSONAGENS:
		var c := Estilo.carta(p, retratos[p.id], true, func() -> void: _personagem = p.id)
		c.button_group = grupo
		_cartas[p.id] = c
		linha.add_child(c)
	v.add_child(linha)
	linha = Estilo.caixa_horizontal(10)
	_nome.max_length = Regras.MAX_NOME
	_nome.placeholder_text = "Como te chamam"
	_nome.text = Opcoes.ler("nome", "")
	_codigo.max_length = 15
	_codigo.placeholder_text = "Só para entrar"
	for par: Array in [["Nome", _nome], ["Código do mundo", _codigo]]:
		var campo := Estilo.caixa_vertical(5)
		campo.size_flags_horizontal = SIZE_EXPAND_FILL
		campo.add_child(Estilo.texto(par[0], 15, Estilo.BRUMA))
		campo.add_child(par[1])
		linha.add_child(campo)
	v.add_child(linha)
	_aviso.custom_minimum_size.y = 22
	_aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_aviso)
	linha = Estilo.caixa_horizontal(10)
	_criar = Estilo.botao("Criar um mundo", _ao_criar, "Principal")
	_entrar = Estilo.botao("Entrar no mundo", _ao_entrar)
	for b: Button in [_criar, _entrar]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		linha.add_child(b)
	v.add_child(linha)
	_codigo.text_changed.connect(_codigo_mudou)
	for campo: LineEdit in [_nome, _codigo]:
		campo.text_submitted.connect(func(_t: String) -> void: _ao_entrar() if _codigo.text else _ao_criar())
	ocupados([])

## Com código preenchido, entrar é a ação principal; sem código, criar.
func _codigo_mudou(t: String) -> void:
	var onde := _codigo.caret_column
	_codigo.text = t.to_upper()
	_codigo.caret_column = onde
	_criar.theme_type_variation = "" if t else "Principal"
	_entrar.theme_type_variation = "Principal" if t else ""
	_aviso.text = ""
	ocupados([])
	if t.length() == Rede.TAMANHO_CODIGO and not "." in t or t.is_valid_ip_address():
		conferir.emit(_codigo.text)

func ocupados(l: Array) -> void:
	for id: String in _cartas:
		_cartas[id].disabled = id in l
		_cartas[id].modulate = Color(0.6, 0.6, 0.6, 0.6) if id in l else Color.WHITE
	if not _personagem or _personagem in l:
		_personagem = ""
		for id: String in _cartas:
			if not id in l:
				_personagem = id
				break
	for id: String in _cartas:
		_cartas[id].set_pressed_no_signal(id == _personagem)

func avisar(t: String) -> void:
	_aviso.text = t
	esperar(false)

func esperar(sim: bool) -> void:
	_criar.disabled = sim
	_entrar.disabled = sim

func _guardar_nome() -> String:
	Opcoes.guardar("nome", _nome.text.strip_edges())
	return _nome.text

func _ao_criar() -> void:
	esperar(true)
	criar.emit(_guardar_nome(), _personagem)

func _ao_entrar() -> void:
	if not Rede.endereco_de(_codigo.text):
		avisar("O código tem %d letras e números." % Rede.TAMANHO_CODIGO if _codigo.text.length() != Rede.TAMANHO_CODIGO else "Esse código não existe. Confira as letras.")
		_codigo.grab_focus()
		return
	_aviso.text = "Procurando o mundo…"
	esperar(true)
	entrar.emit(_codigo.text, _guardar_nome(), _personagem)
