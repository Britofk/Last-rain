extends SceneTree
## Fotos das poses de mirar, recarregar, comer e beber, para conferir de perto. Uso: godot --path . -s testes/poses.gd -- ARQUIVO.png [armas | comida | recarga]

func _init() -> void:
	rodar.call_deferred()

func rodar() -> void:
	var a := OS.get_cmdline_user_args()
	var qual: String = a[1] if a.size() > 1 else "armas"
	var nos := []
	var colunas := 5
	if qual == "comida":
		colunas = 6
		for tipo: String in ["maca", "pao", "feijao", "agua", "refrigerante"]:
			for f: float in [0.05, 0.15, 0.17, 0.5, 0.7, 0.8] if tipo != "agua" else [0.03, 0.15, 0.3, 0.5, 0.75, 0.95]:
				nos.append(_corpo("dandara", func(b: Boneco) -> void: b.consumir(tipo, f)))
				nos[-1].get_child(0).rotation.y = 0.75
	elif qual == "recarga":
		colunas = 6
		for tipo: String in ["besta", "pistola", "espingarda", "rifle"]:
			for i in 6:
				nos.append(_corpo("caio", func(b: Boneco) -> void:
					b.segurar(tipo)
					b.bracos.recarga = i / 5.0
					b.bracos.carregada = false))
	elif qual == "arco":
		colunas = 5
		for lado: float in [0.6, 1.4, -0.9]:
			for f: float in [-1.0, 0.0, 0.4, 0.75, 1.0]:
				nos.append(_corpo("dandara", func(b: Boneco) -> void:
					b.segurar("arco")
					b.bracos.mirando = f >= 0
					b.bracos.forca = maxf(0, f)))
				nos[-1].get_child(0).rotation.y = lado
	else:
		for modo in 4:
			for tipo: String in ["arco", "besta", "pistola", "espingarda", "rifle"]:
				nos.append(_corpo("dandara" if tipo == "arco" else "caio", func(b: Boneco) -> void:
					b.segurar(tipo)
					b.acao(Regras.Acao.CORRER if modo == 1 else Regras.Acao.PARADO)
					b.bracos.mirando = modo > 1
					b.bracos.forca = 1.0))
				nos[-1].get_child(0).rotation.y = [0.5, 0.5, 0.5, 1.6][modo]
	var foto := await Fotos.new()._revelar(root, nos, colunas, 300, 1.9, Vector3(0.2, 0.55, 1).normalized(), 0.75)
	var img := foto.get_image()
	var fundo := Image.create(img.get_width(), img.get_height(), false, img.get_format())
	fundo.fill(Color("#7d8a80"))
	fundo.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	fundo.save_png(a[0])
	quit()

## Os ossos só obedecem dentro da cena: cada corpo posa nela antes da foto.
func _corpo(quem: String, pose: Callable) -> Node3D:
	var b := Boneco.new(Boneco.de_jogador(quem))
	root.add_child(b)
	pose.call(b)
	for i in 12:
		b.animar(0.05)
	b.rotation.y = 0.35
	root.remove_child(b)
	var n := Node3D.new()
	n.add_child(b)
	return n
