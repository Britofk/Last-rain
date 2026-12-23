class_name Estilo
## Cores, letras e botões de todas as telas.

const NOITE := Color("#121b1c")
const LAMA := Color("#1c2829")
const LINHA := Color("#3a4b4b")
const PAPEL := Color("#ece6d6")
const BRUMA := Color("#a9b6b0")
const CAPA := Color("#e8b93c")
const ALERTA := Color("#f0907a")

static var _tema: Theme

static func fonte(nome: String) -> Font:
	return load("res://arte/fontes/barlow-%s-normal.woff2" % nome)

static func caixa(fundo: Color, borda := Color.TRANSPARENT, margem := Vector2(12, 8), raio := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fundo
	s.border_color = borda
	s.set_border_width_all(2 if borda.a > 0 else 0)
	s.set_corner_radius_all(raio)
	s.content_margin_left = margem.x
	s.content_margin_right = margem.x
	s.content_margin_top = margem.y
	s.content_margin_bottom = margem.y
	return s

static func tema() -> Theme:
	if _tema:
		return _tema
	var t := Theme.new()
	_tema = t
	t.default_font = fonte("latin-400")
	t.default_font_size = 16
	t.set_color("font_color", "Label", PAPEL)
	t.set_font("font", "Button", fonte("condensed-latin-600"))
	t.set_font_size("font_size", "Button", 20)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", PAPEL)
	t.set_color("font_disabled_color", "Button", Color(PAPEL, 0.5))
	var foco := caixa(Color.TRANSPARENT, CAPA)
	t.set_stylebox("focus", "Button", foco)
	_botao(t, "Button", Color.TRANSPARENT, LINHA, Vector2(18, 9))
	# Botões menores sobre o jogo e dentro da mochila.
	t.set_type_variation("Pequeno", "Button")
	t.set_font_size("font_size", "Pequeno", 16)
	_botao(t, "Pequeno", Color(NOITE, 0.6), LINHA, Vector2(12, 3))
	t.set_type_variation("Item", "Button")
	t.set_font_size("font_size", "Item", 15)
	_botao(t, "Item", Color("#2f3f3f"), Color("#2f3f3f"), Vector2(9, 1))
	t.set_type_variation("ItemLeve", "Button")
	t.set_font_size("font_size", "ItemLeve", 15)
	_botao(t, "ItemLeve", Color.TRANSPARENT, LINHA, Vector2(9, 1))
	t.set_type_variation("Principal", "Button")
	_botao(t, "Principal", CAPA, CAPA, Vector2(18, 9))
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Principal", NOITE)
	t.set_color("font_disabled_color", "Principal", Color(NOITE, 0.6))
	t.set_font_size("font_size", "LineEdit", 18)
	t.set_font("font", "LineEdit", fonte("latin-500"))
	t.set_color("font_color", "LineEdit", PAPEL)
	t.set_color("font_placeholder_color", "LineEdit", Color("#84938e"))
	t.set_color("caret_color", "LineEdit", PAPEL)
	t.set_stylebox("normal", "LineEdit", caixa(LAMA, LINHA, Vector2(12, 9)))
	t.set_stylebox("focus", "LineEdit", foco)
	t.set_stylebox("panel", "PanelContainer", caixa(Color(NOITE, 0.82)))
	return t

static func _botao(t: Theme, tipo: String, fundo: Color, borda: Color, margem: Vector2) -> void:
	t.set_stylebox("normal", tipo, caixa(fundo, borda, margem))
	t.set_stylebox("hover", tipo, caixa(fundo, PAPEL, margem))
	t.set_stylebox("pressed", tipo, caixa(fundo.darkened(0.2), PAPEL, margem))
	t.set_stylebox("disabled", tipo, caixa(Color(fundo, fundo.a * 0.5), Color(borda, 0.5), margem))

static func texto(s: String, tamanho := 16, cor := PAPEL, titulo := "") -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", tamanho)
	l.add_theme_color_override("font_color", cor)
	if titulo:
		l.add_theme_font_override("font", fonte("condensed-latin-" + titulo))
	return l

static func botao(s: String, f: Callable, tipo := "") -> Button:
	var b := Button.new()
	b.text = s
	b.theme_type_variation = tipo
	if f.is_valid():
		b.pressed.connect(f)
	return b

## Texto legível sobre o mundo.
static func sombra(l: Label) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 5)
	return l

static func limpar(c: Node) -> void:
	for f in c.get_children():
		c.remove_child(f)
		f.queue_free()

static func caixa_vertical(espaco: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", espaco)
	return v

static func caixa_horizontal(espaco: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", espaco)
	return h

## Retrato com nome e papel. "f" é chamada ao escolher.
static func carta(p: Dictionary, foto: Texture2D, detalhe: bool, f: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = detalhe
	b.custom_minimum_size = Vector2(157, 252 if detalhe else 214)
	b.add_theme_stylebox_override("normal", caixa(LAMA, LINHA))
	b.add_theme_stylebox_override("hover", caixa(LAMA, BRUMA))
	b.add_theme_stylebox_override("pressed", caixa(Color("#2b2f22"), CAPA))
	b.add_theme_stylebox_override("hover_pressed", caixa(Color("#2b2f22"), CAPA))
	b.add_theme_stylebox_override("disabled", caixa(LAMA, LINHA))
	b.pressed.connect(f)
	var v := caixa_vertical(0)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	v.offset_top = 2
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var i := TextureRect.new()
	i.texture = foto
	i.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	i.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	i.custom_minimum_size = Vector2(0, 142)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(i)
	v.add_child(texto(p.nome, 21, PAPEL, "600"))
	for s: String in ([p.papel, p.detalhe] if detalhe else [p.papel]):
		var l := texto(s, 14, BRUMA)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_constant_override("line_spacing", -1)
		v.add_child(l)
	b.add_child(v)
	return b
