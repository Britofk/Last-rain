class_name Opcoes
## Preferências guardadas neste computador.

const ARQUIVO := "user://opcoes.cfg"

static func ler(nome: String, padrao: Variant) -> Variant:
	var c := ConfigFile.new()
	c.load(ARQUIVO)
	return c.get_value("jogo", nome, padrao)

static func guardar(nome: String, valor: Variant) -> void:
	var c := ConfigFile.new()
	c.load(ARQUIVO)
	c.set_value("jogo", nome, valor)
	c.save(ARQUIVO)
