class_name Salvos
## Mundos guardados neste computador, um arquivo para cada.

static var pasta := "user://mundos"

static func _caminho(arquivo: String) -> String:
	return pasta.path_join(arquivo + ".mundo")

static func novo_nome() -> String:
	return "%d_%d" % [Time.get_unix_time_from_system(), randi() % 1000]

## Grava ao lado e só então troca: se faltar luz no meio, o anterior continua inteiro.
static func gravar(arquivo: String, dados: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(pasta)
	var c := _caminho(arquivo)
	var f := FileAccess.open(c + ".novo", FileAccess.WRITE)
	if not f:
		return false
	f.store_var(dados)
	f.close()
	if f.get_error() != OK or _abrir(c + ".novo").is_empty():
		return false
	if FileAccess.file_exists(c):
		DirAccess.rename_absolute(c, c + ".antes")
	return DirAccess.rename_absolute(c + ".novo", c) == OK

static func existe(arquivo: String) -> bool:
	return FileAccess.file_exists(_caminho(arquivo))

## O mundo guardado, ou {}. Se o arquivo estragou, usa a gravação anterior.
static func ler(arquivo: String) -> Dictionary:
	var d := _abrir(_caminho(arquivo))
	return d if d else _abrir(_caminho(arquivo) + ".antes")

static func _abrir(c: String) -> Dictionary:
	if not FileAccess.file_exists(c):
		return {}
	var f := FileAccess.open(c, FileAccess.READ)
	if not f or f.get_length() < 8:
		return {}
	var d: Variant = f.get_var()
	return d if d is Dictionary and d.get("mundo") is Dictionary and d.mundo.get("versao") == Mundo.VERSAO_SALVA else {}

## Do mais recente ao mais antigo: { arquivo, nome, minutos, salvo_em }.
static func listar() -> Array[Dictionary]:
	var r: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(pasta):
		return r
	for n in DirAccess.get_files_at(pasta):
		if n.get_extension() != "mundo":
			continue
		var d := ler(n.get_basename())
		if d:
			r.append({ arquivo = n.get_basename(), nome = d.nome, minutos = d.mundo.minutos, salvo_em = d.salvo_em, mortos = d.mundo.mortos, donos = _donos(d.mundo) })
	r.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.salvo_em > b.salvo_em)
	return r

## Nome da pessoa -> personagem que é dela.
static func _donos(m: Dictionary) -> Dictionary:
	var r := {}
	for dono: String in m.ausentes:
		r[dono] = m.ausentes[dono].jogador.personagem
	return r

## Manda para a lixeira do computador.
static func apagar(arquivo: String) -> void:
	for fim: String in ["", ".antes"]:
		if FileAccess.file_exists(_caminho(arquivo) + fim):
			OS.move_to_trash(ProjectSettings.globalize_path(_caminho(arquivo) + fim))
