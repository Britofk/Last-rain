extends Node
## Conexão entre os jogadores. Quem cria o mundo é também o servidor; os outros mandam só intenções e recebem o que mudou.

## O personagem deste jogador entrou no mundo.
signal entrou
## O estado do mundo avançou um passo.
signal passou
## Só para quem está no menu: quantos jogam neste mundo.
signal soube(quantos: int)
signal recusou(motivo: String)
signal conexao_caiu
signal conexao_voltou
## O mundo acabou para este jogador.
signal terminou(motivo: String)
## Só para quem abriu o mundo.
signal salvou(certo: bool)

## Muda quando servidor e jogador deixam de se entender.
const VERSAO := 5
## Segundos entre um salvamento e outro.
const SALVAR_A_CADA := 60.0
const LETRAS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const TAMANHO_CODIGO := 7
const ESPERA := 6.0
const PEDIDOS_POR_SEGUNDO := 80

## O mundo como este jogador o vê.
var estado := Estado.new()
## Número do personagem deste jogador, ou vazio fora do jogo.
var eu := ""
## Mapa em que se joga, dito por quem abriu o mundo.
var mapa := ""
## Mapa dos mundos novos. Os testes usam o pequeno.
var mapa_novo := "vila"
## Código do mundo aberto.
var codigo := ""

# Só no servidor.
var _mundo: Mundo
var _donos := {} ## conexão -> jogador
var _chaves := {} ## chave secreta -> jogador
var _retrato := {}
var _pedidos := {} ## conexão -> pedidos neste segundo

## Arquivo do mundo aberto e o nome que aparece na lista.
var _arquivo := ""
var _nome_do_mundo := ""
var _salvar_em := 0.0

# Só em quem entra.
var _chave := ""
var _endereco := ""
## Os testes usam outra porta, para rodar com o jogo aberto.
var porta_padrao := Regras.PORTA_PADRAO
var _porta := Regras.PORTA_PADRAO
## Espera a conexão até este instante; 0 quando não há tentativa.
var _prazo := 0.0
## Tentando voltar até este instante.
var _volta_ate := 0.0
var _ao_conectar := Callable()

func _ready() -> void:
	multiplayer.peer_disconnected.connect(_saiu)
	multiplayer.connected_to_server.connect(_conectou)
	multiplayer.connection_failed.connect(_falhou)
	multiplayer.server_disconnected.connect(_perdeu)
	_chave = Crypto.new().generate_random_bytes(16).hex_encode()

func conectado() -> bool:
	return multiplayer.multiplayer_peer is ENetMultiplayerPeer and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

static func agora() -> float:
	return Time.get_ticks_msec() / 1000.0

# ---------- código do mundo ----------

## O código leva o endereço de quem criou, mais uma conferência contra erro de digitação.
static func codigo_de(ip: String) -> String:
	var n := 0
	for p in ip.split("."):
		n = n * 256 + int(p)
	n = n * 8 + _conferir(n)
	var r := ""
	for i in TAMANHO_CODIGO:
		r = LETRAS[n % 32] + r
		n /= 32
	return r

## Endereço de um código, ou vazio se ele não existe.
static func endereco_de(texto: String) -> String:
	if texto.is_valid_ip_address():
		return texto
	if texto.length() != TAMANHO_CODIGO:
		return ""
	var n := 0
	for l in texto.to_upper():
		var i := LETRAS.find(l)
		if i < 0:
			return ""
		n = n * 32 + i
	var ip := n / 8
	if ip > 0xffffffff or _conferir(ip) != n % 8:
		return ""
	return "%d.%d.%d.%d" % [ip >> 24, ip >> 16 & 255, ip >> 8 & 255, ip & 255]

static func _conferir(n: int) -> int:
	return (n * 2654435761 >> 13) % 8 & 7

## O endereço deste computador na rede local.
static func meu_endereco() -> String:
	for comeco: String in ["192.168.", "10.", "172."]:
		for ip in IP.get_local_addresses():
			if ip.begins_with(comeco):
				return ip
	return "127.0.0.1"

# ---------- abrir e entrar ----------

## Abre um mundo neste computador: um novo ou, com "arquivo", um guardado. Devolve vazio, ou o motivo de não abrir.
func criar(porta := porta_padrao, arquivo := "", nome := "Mundo") -> String:
	fechar()
	var guardado := Salvos.ler(arquivo) if arquivo else {}
	if arquivo and guardado.is_empty() and Salvos.existe(arquivo):
		return "Não consegui abrir esse mundo: o arquivo está estragado ou é de outra versão do jogo."
	var p := ENetMultiplayerPeer.new()
	if p.create_server(porta, 16) != OK:
		return "Já existe um mundo aberto neste computador."
	p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = p
	var qual: String = guardado.mundo.get("mapa", "teste") if guardado else mapa_novo
	_mundo = Mundo.new(Mapa.abrir(qual if qual in Mapa.NOMES else "vila"))
	if guardado:
		_mundo.restaurar(guardado.mundo)
	_arquivo = arquivo if arquivo else Salvos.novo_nome()
	_nome_do_mundo = guardado.get("nome", nome)
	_salvar_em = agora() + SALVAR_A_CADA
	_retrato = _mundo.estado.retrato()
	codigo = codigo_de(meu_endereco())
	return ""

## Este jogador abriu o mundo?
func dono() -> bool:
	return _mundo != null

func salvar() -> bool:
	if not _mundo or not _mundo.habitado:
		return false
	var certo := Salvos.gravar(_arquivo, { nome = _nome_do_mundo, salvo_em = Time.get_unix_time_from_system(), mundo = _mundo.guardar() })
	_salvar_em = agora() + SALVAR_A_CADA
	if not certo:
		push_warning("O mundo não foi salvo em " + ProjectSettings.globalize_path(Salvos.pasta))
	salvou.emit(certo)
	return certo

## Liga-se a um mundo, por código ou endereço, e então chama "depois".
func ligar(texto: String, depois: Callable, porta := porta_padrao) -> void:
	var ip := endereco_de(texto)
	if not ip:
		recusou.emit("Esse código não existe. Confira as letras.")
		return
	if conectado() and not _mundo and ip == _endereco:
		depois.call()
		return
	fechar()
	codigo = texto.to_upper()
	_endereco = ip
	_porta = porta
	_ao_conectar = depois
	_tentar()

func _tentar() -> void:
	var p := ENetMultiplayerPeer.new()
	if p.create_client(_endereco, _porta) != OK:
		_falhou()
		return
	p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = p
	_prazo = agora() + ESPERA

## Pergunta quem está no mundo, para o menu.
func consultar(nome: String) -> void:
	_consulta.rpc_id(1, VERSAO, nome)

func entrar(nome: String, personagem: String) -> void:
	_quer_entrar.rpc_id(1, VERSAO, _chave, nome, personagem)

## Sai do mundo por vontade própria e fecha a conexão assim que o aviso tiver chegado.
func sair() -> void:
	if not conectado():
		fechar()
		return
	if _mundo:
		salvar()
		_fim.rpc()
	else:
		_quer_sair.rpc_id(1)
	eu = ""
	_endereco = ""
	_mundo = null
	var conexao := multiplayer.multiplayer_peer
	await get_tree().create_timer(0.3).timeout
	if multiplayer.multiplayer_peer == conexao: # senão, já abriu outra
		fechar()

func fechar() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	estado = Estado.new()
	eu = ""
	_mundo = null
	_donos.clear()
	_chaves.clear()
	_pedidos.clear()
	_prazo = 0.0
	_volta_ate = 0.0
	_ao_conectar = Callable()

## Pede algo ao servidor (ver Mundo.PEDIDOS).
func pedir(pedido: String, dados := {}) -> void:
	if eu and conectado():
		_pedido.rpc_id(1, pedido, dados)

func _conectou() -> void:
	_prazo = 0.0
	if _volta_ate:
		_volta_ate = 0.0
		_quer_voltar.rpc_id(1, VERSAO, _chave)
	elif _ao_conectar.is_valid():
		_ao_conectar.call()

func _falhou() -> void:
	_prazo = 0.0
	if _volta_ate:
		return # nova tentativa em _process
	fechar()
	recusou.emit("Ninguém respondeu nesse código. Confira se o mundo está aberto e se vocês estão na mesma rede.")

func _perdeu() -> void:
	if not eu:
		fechar()
		recusou.emit("Esse mundo não está mais aberto.")
		return
	_volta_ate = agora() + Regras.SEGUNDOS_PARA_RECONECTAR
	conexao_caiu.emit()

func _process(_dt: float) -> void:
	if _prazo and agora() > _prazo:
		multiplayer.multiplayer_peer.close()
		_falhou()
	elif _volta_ate and not _prazo:
		if agora() > _volta_ate:
			fechar()
			terminou.emit("A conexão com o mundo terminou.")
		else:
			_tentar()

# ---------- do jogador para o servidor ----------

@rpc("any_peer", "call_remote", "reliable")
func _consulta(versao: Variant, _nome: Variant) -> void:
	if not _mundo:
		return
	var quem := multiplayer.get_remote_sender_id()
	if versao != VERSAO:
		_recusa.rpc_id(quem, "Vocês estão com versões diferentes do jogo.")
	else:
		_resposta.rpc_id(quem, _mundo.estado.jogadores.size())

@rpc("any_peer", "call_local", "reliable")
func _quer_entrar(versao: Variant, chave: Variant, nome: Variant, personagem: Variant) -> void:
	var quem := multiplayer.get_remote_sender_id()
	if not _mundo or _donos.has(quem):
		return
	if versao != VERSAO:
		_recusa.rpc_id(quem, "Vocês estão com versões diferentes do jogo.")
		return
	if not chave is String or chave.length() != 32 or (_chaves.has(chave) and _mundo.estado.jogadores.has(_chaves[chave])):
		_recusa.rpc_id(quem, "Este jogador já está no mundo.")
		return
	var id := _mundo.entrar(nome, personagem)
	if id.begins_with("!"):
		_recusa.rpc_id(quem, id.substr(1))
		return
	_chaves[chave] = id
	_acolher(quem, id)

@rpc("any_peer", "call_remote", "reliable")
func _quer_voltar(versao: Variant, chave: Variant) -> void:
	if not _mundo:
		return
	var quem := multiplayer.get_remote_sender_id()
	var id: String = _chaves.get(chave, "")
	if versao != VERSAO or not _mundo.estado.jogadores.has(id):
		_fim.rpc_id(quem)
		return
	for outro: int in _donos.keys():
		if _donos[outro] == id: # a conexão antiga ainda não tinha caído
			_donos.erase(outro)
			multiplayer.multiplayer_peer.disconnect_peer(outro)
	_mundo.voltou(id)
	_acolher(quem, id)

## Entrega o mundo inteiro; daí em diante o jogador recebe só as diferenças.
func _acolher(quem: int, id: String) -> void:
	_retrato_ate_agora()
	_donos[quem] = id
	_bem_vindo.rpc_id(quem, _mundo.mapa.nome, id, _mundo.estado.tick, Estado.diferenca({}, _retrato))

@rpc("any_peer", "call_local", "reliable")
func _pedido(pedido: Variant, dados: Variant) -> void:
	var quem := multiplayer.get_remote_sender_id()
	if not _mundo or not _donos.has(quem) or not pedido is String:
		return
	_pedidos[quem] = _pedidos.get(quem, 0) + 1
	if _pedidos[quem] <= PEDIDOS_POR_SEGUNDO:
		_mundo.receber(_donos[quem], pedido, dados)

@rpc("any_peer", "call_remote", "reliable")
func _quer_sair() -> void:
	var quem := multiplayer.get_remote_sender_id()
	if _mundo and _donos.has(quem):
		_mundo.sair(_donos[quem])
		_donos.erase(quem)

func _saiu(quem: int) -> void:
	if _mundo and _donos.has(quem):
		_mundo.caiu(_donos[quem])
		_donos.erase(quem)

# ---------- do servidor para o jogador ----------

func _physics_process(_dt: float) -> void:
	if not _mundo:
		return
	_mundo.passo()
	if _mundo.estado.tick % Regras.TPS == 0:
		_pedidos.clear()
	if agora() > _salvar_em and not _mundo.alguem_caindo():
		salvar()
	_retrato_ate_agora()

func _conexao(quem: int) -> ENetPacketPeer:
	return (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(quem)

## Manda a todos o que mudou desde o último envio.
func _retrato_ate_agora() -> void:
	var novo := _mundo.estado.retrato()
	var d := Estado.diferenca(_retrato, novo)
	_retrato = novo
	for quem: int in _donos:
		if quem != 1 and _conexao(quem).get_state() != ENetPacketPeer.STATE_CONNECTED:
			continue # caindo; peer_disconnected vem em seguida
		_passo.rpc_id(quem, _mundo.estado.tick, d)

@rpc("authority", "call_local", "reliable")
func _passo(tick: int, d: Dictionary) -> void:
	estado.aplicar(tick, d)
	passou.emit()

@rpc("authority", "call_local", "reliable")
func _bem_vindo(qual_mapa: String, id: String, tick: int, tudo: Dictionary) -> void:
	if not qual_mapa in Mapa.NOMES:
		fechar.call_deferred()
		recusou.emit("Este mundo usa um mapa que esta versão do jogo não tem.")
		return
	mapa = qual_mapa
	var voltando := eu != ""
	eu = id
	if voltando: # o mesmo objeto, para quem já o está lendo
		for nome: String in Estado.COLECOES:
			estado.get(nome).clear()
	else:
		estado = Estado.new()
	estado.aplicar(tick, tudo)
	if voltando:
		conexao_voltou.emit()
	else:
		entrou.emit()
	passou.emit()

@rpc("authority", "call_remote", "reliable")
func _resposta(quantos: int) -> void:
	soube.emit(quantos)

@rpc("authority", "call_local", "reliable")
func _recusa(motivo: String) -> void:
	recusou.emit(motivo)

@rpc("authority", "call_remote", "reliable")
func _fim() -> void:
	fechar.call_deferred()
	terminou.emit.call_deferred("Quem abriu o mundo saiu.")
