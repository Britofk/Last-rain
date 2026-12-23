class_name Mochila
extends HBoxContainer
## Painel da mochila, do móvel aberto e do chão. Só mostra o que o servidor mandou e envia pedidos.

const VERBO := { comida = "Comer", bebida = "Beber", cura = "Usar" }

var icones: Dictionary
var _antes := []
var _colunas: Array[VBoxContainer] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	offset_left = 16
	offset_top = 78
	offset_bottom = -104
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 10)
	for largura: int in [350, 300]:
		var v := Estilo.caixa_vertical(8)
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		var rolagem := ScrollContainer.new()
		rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		rolagem.add_child(v)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Estilo.caixa(Color(Estilo.NOITE, 0.93), Color.TRANSPARENT, Vector2(12, 12)))
		p.custom_minimum_size.x = largura
		p.size_flags_vertical = SIZE_SHRINK_BEGIN
		p.add_child(rolagem)
		add_child(p)
		_colunas.append(v)
		# O painel acompanha a lista até encher a tela; daí em diante, rola.
		var ajustar := func() -> void: rolagem.custom_minimum_size.y = minf(v.get_combined_minimum_size().y, size.y - 24)
		v.minimum_size_changed.connect(ajustar)
		resized.connect(ajustar)

func atualizar(eu: Estado.Jogador, chao: Dictionary, movel: Itens.Recipiente, no_movel: Dictionary, perto: Array) -> void:
	var ferido := eu.vida < eu.vida_maxima or eu.sangrando
	var agora := [_chave(eu.itens), eu.mao, eu.luz, eu.personagem, ferido, _chave(chao), movel, _chave(no_movel), perto]
	if agora == _antes and _colunas[0].get_child_count():
		return
	_antes = agora
	for c in _colunas:
		Estilo.limpar(c)
	_carrega(_colunas[0], eu, ferido, movel, perto)
	if movel:
		_topo(_colunas[1], Itens.NOME_MOVEL.get(movel.tipo, "Móvel"), Estilo.botao("Pegar tudo", Rede.pedir.bind("pegar", { bloco = movel.bloco }), "ItemLeve") if no_movel.size() > 1 else null)
		_lista(_colunas[1], no_movel, "", "Vazio.", func(id: String, _i: Estado.Item) -> Array: return [["Pegar", "pegar", { bloco = movel.bloco, item = id }, "Item"]])
	if chao or not movel:
		_topo(_colunas[1], "No chão", Estilo.botao("Pegar tudo", Rede.pedir.bind("pegar", {}), "ItemLeve") if chao.size() > 1 else null)
		_lista(_colunas[1], chao, "", "Nada por perto. Procure nos móveis.", func(id: String, _i: Estado.Item) -> Array: return [["Pegar", "pegar", { item = id }, "Item"]])

static func _chave(itens: Dictionary) -> Array:
	return itens.keys().map(func(k: String) -> Array: return [k, itens[k].usos])

func _carrega(v: VBoxContainer, eu: Estado.Jogador, ferido: bool, movel: Itens.Recipiente, perto: Array) -> void:
	var peso := Itens.peso(eu.tipos())
	var carga := Itens.carga(Regras.personagem(eu.personagem), eu.tipos())
	_topo(v, "Você carrega", Estilo.texto("%s de %s" % [_quilos(peso), _quilos(carga)], 15, Estilo.CAPA if peso > carga * 0.85 else Estilo.BRUMA))
	_lista(v, eu.itens, eu.mao, "Nada nos bolsos.", func(id: String, i: Estado.Item) -> Array:
		var tipo: String = Itens.ITENS[i.tipo].tipo
		var l := []
		if tipo == "tiro" and id == eu.mao and Tiro.arma(i.tipo).has("pente") and i.usos < Tiro.arma(i.tipo).pente and Tiro.arma(i.tipo).municao in eu.tipos():
			l.append(["Recarregar", "recarregar", {}, "Item"])
		if tipo in ["arma", "tiro"]:
			l.append(["Tirar da mão" if id == eu.mao else "Empunhar", "usar", { item = id }, "Item"])
		elif VERBO.has(tipo) and (tipo != "cura" or ferido):
			l.append([VERBO[tipo], "usar", { item = id }, "Item"])
		elif tipo == "luz" and i.usos:
			l.append(["Apagar" if eu.luz else "Acender", "usar", { item = id }, "Item"])
		elif tipo == "pilha" and "lanterna" in eu.tipos():
			l.append(["Trocar pilhas", "usar", { item = id }, "Item"])
		l.append(["Guardar", "largar", { bloco = movel.bloco, item = id }, "ItemLeve"] if movel else ["Largar", "largar", { item = id }, "ItemLeve"])
		return l)
	var tipos := eu.tipos()
	var receitas := Itens.RECEITAS.filter(func(r: Dictionary) -> bool: return (r.usa.keys() + [r.get("com", "")]).any(func(t: String) -> bool: return t in tipos))
	if receitas:
		_topo(v, "Dá para fazer")
	for r: Dictionary in receitas:
		var falta := []
		var gasta := []
		for t: String in r.usa:
			var n: int = r.usa[t] - tipos.count(t)
			if n > 0:
				falta.append("%d %s" % [n, Itens.ITENS[t].nome.to_lower()])
			gasta.append("%d %s" % [r.usa[t], Itens.ITENS[t].nome.to_lower()])
		if r.has("pregos"):
			var tenho := 0
			for i: Estado.Item in eu.itens.values():
				tenho += i.usos if i.tipo == "pregos" else 0
			if tenho < r.pregos:
				falta.append("%d pregos" % (r.pregos - tenho))
			gasta.append("%d pregos" % r.pregos)
		if r.has("com") and not r.com in tipos:
			falta.append(Itens.ITENS[r.com].nome.to_lower())
		var longe: bool = r.has("onde") and not r.id in perto
		var b := _botao(["Fazer", "fabricar", { receita = r.id }, "Item"])
		b.disabled = falta.size() > 0 or longe
		_linha(v, r.get("faz", r.get("constroi")), r.nome, "Falta " + " e ".join(falta) if falta else "Só " + r.onde if longe else "Gasta " + ", ".join(gasta) if gasta else "Com " + Itens.ITENS[r.com].nome.to_lower(), [b])

func _topo(v: VBoxContainer, titulo: String, ao_lado: Control = null) -> void:
	var h := Estilo.caixa_horizontal(8)
	h.custom_minimum_size.y = 28
	var t := Estilo.texto(titulo, 20, Estilo.PAPEL, "600")
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(t)
	if ao_lado:
		ao_lado.focus_mode = FOCUS_NONE
		h.add_child(ao_lado)
	v.add_child(h)

## Itens iguais aparecem numa linha só. "acoes" recebe a chave e o item e devolve [texto, pedido, dados, estilo].
func _lista(v: VBoxContainer, itens: Dictionary, mao: String, vazio: String, acoes: Callable) -> void:
	if itens.is_empty():
		var l := Estilo.texto(vazio, 15, Estilo.BRUMA)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
		return
	var grupos := {}
	for id: String in itens:
		var i: Estado.Item = itens[id]
		grupos.get_or_add(id if Itens.empunha(i.tipo) else "%s/%d" % [i.tipo, i.usos], []).append(id)
	for g: Array in grupos.values():
		var id: String = g[0]
		var i: Estado.Item = itens[id]
		var d: Dictionary = Itens.ITENS[i.tipo]
		var na_mao := mao == id
		var partes := ["Na mão"] if na_mao else []
		partes.append_array([_quilos(d.peso * g.size())] + _efeitos(i))
		_linha(v, i.tipo, "%s ×%d" % [d.nome, g.size()] if g.size() > 1 else d.nome, " · ".join(partes), acoes.call(id, i).map(_botao), na_mao)

static func _botao(a: Array) -> Button:
	var b := Estilo.botao(a[0], Rede.pedir.bind(a[1], a[2]), a[3])
	b.focus_mode = FOCUS_NONE
	return b

func _linha(v: VBoxContainer, tipo: String, nome: String, detalhe: String, botoes: Array, destaque := false) -> void:
	var h := Estilo.caixa_horizontal(8)
	var foto := TextureRect.new()
	foto.texture = icones[tipo]
	foto.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	foto.custom_minimum_size = Vector2(44, 44)
	foto.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(foto)
	var t := Estilo.caixa_vertical(-2)
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	t.size_flags_vertical = SIZE_SHRINK_CENTER
	t.add_child(Estilo.texto(nome, 17, Estilo.PAPEL, "600"))
	var l := Estilo.texto(detalhe, 13, Estilo.BRUMA)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", -2)
	t.add_child(l)
	h.add_child(t)
	var b := Estilo.caixa_vertical(3)
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	for k: Button in botoes:
		b.add_child(k)
	h.add_child(b)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Estilo.caixa(Color("#3a3521") if destaque else Estilo.LAMA, Color.TRANSPARENT, Vector2(6, 4), 4))
	p.add_child(h)
	v.add_child(p)

static func _quilos(v: float) -> String:
	return str(snappedf(v, 0.1)).trim_suffix(".0").replace(".", ",") + " kg"

static func _efeitos(i: Estado.Item) -> Array:
	var d: Dictionary = Itens.ITENS[i.tipo]
	if d.has("arma"):
		return ["Estado %d%%" % roundi(100.0 * i.usos / Itens.usos(i.tipo))]
	if d.tipo == "tiro":
		return ["%d de %d tiros" % [i.usos, Tiro.arma(i.tipo).pente] if Tiro.arma(i.tipo).has("pente") else "Estado %d%%" % roundi(100.0 * i.usos / Itens.usos(i.tipo)), d.nota]
	if d.tipo == "municao" and Itens.usos(i.tipo) > 1:
		return ["%d tiros" % i.usos]
	if i.tipo == "lanterna":
		return ["Bateria %d%%" % i.usos, d.nota]
	if i.tipo == "pregos":
		return ["%d pregos" % i.usos]
	var l := []
	if d.has("comida"): l.append("Comida %+d" % d.comida)
	if d.has("agua"): l.append("Água %+d" % d.agua)
	if d.has("vida"): l.append("Vida +%d" % d.vida)
	if Itens.usos(i.tipo) > 1: l.append("%d de %d usos" % [i.usos, Itens.usos(i.tipo)])
	if d.has("nota"): l.append(d.nota)
	return l
