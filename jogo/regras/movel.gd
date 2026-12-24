class_name Movel
extends RefCounted
## Porta ou janela: a parte do mapa que muda durante o jogo.

## Metros a que se alcança uma porta: dá para entrar, dar um passo e fechar atrás de si.
const ALCANCE_PORTA := 2.1
const ALCANCE := 1.35

var bloco: int
var x: int
var z: int
var tipo: String
## A parede corre no eixo x?
var em_x: bool
## Tábuas pregadas, de 0 a Regras.TABUAS.maximo.
var tabuas := 0

static func listar(m: Mapa) -> Array[Movel]:
	var l: Array[Movel] = []
	var paredes: PackedInt32Array = m.camadas.paredes
	for i in paredes.size():
		var t: String = m.pecas[paredes[i]].tipo if paredes[i] else ""
		if t != "porta" and t != "janela":
			continue
		var o := Movel.new()
		o.bloco = i
		o.x = i % m.largura
		o.z = i / m.largura
		o.tipo = t
		o.em_x = m.fina[i - 1] == 1 and m.fina[i + 1] == 1
		l.append(o)
	return l

func centro() -> Vector2:
	return Vector2(x + 0.5, z + 0.5)

## Ajusta passagem e visão do bloco conforme o estado e as tábuas.
func aplicar(t: Mapa, estado: int, com_tabuas := 0) -> void:
	tabuas = com_tabuas
	if tipo == "porta":
		t.solido[bloco] = 1 if estado == Regras.PORTA.fechada else 0
		t.opaco[bloco] = t.solido[bloco]
		t.pulavel[bloco] = 0
	else: # 2 em "opaco" não tapa a visão; só avisa que a travessia é pelo meio do vão.
		t.solido[bloco] = 1
		t.opaco[bloco] = 2
		t.pulavel[bloco] = 0 if estado == Regras.JANELA.fechada else 1
		t.vidro[bloco] = 1 if estado == Regras.JANELA.fechada and not tabuas else 0
	if tabuas:
		t.solido[bloco] = 1
		t.pulavel[bloco] = 0
		if tabuas >= Regras.TABUAS.tapa:
			t.opaco[bloco] = 1

## Dá para pregar mais uma tábua?
func aceita_tabua(estado: int) -> bool:
	return tabuas < Regras.TABUAS.maximo and estado != Regras.PORTA.aberta

## Lugar para onde vai quem está no vão quando a porta fecha: o lado em que já está ou, bem no meio, o lado para onde olha.
## Vector2.INF se não está no vão.
func sair_do_vao(px: float, pz: float, direcao: float) -> Vector2:
	var fora := pz - z - 0.5 if em_x else px - x - 0.5
	var ao := px - x - 0.5 if em_x else pz - z - 0.5
	if absf(fora) >= 0.42 or absf(ao) >= 0.8:
		return Vector2.INF
	var lado := signf(fora if absf(fora) > 0.12 else cos(direcao) if em_x else sin(direcao))
	if lado == 0.0:
		lado = 1.0
	return Vector2(px, z + 0.5 + lado * 0.43) if em_x else Vector2(x + 0.5 + lado * 0.43, pz)

## A mão chega neste objeto? Portas alcançam mais longe, mas nunca através da parede.
func alcanca(t: Mapa, px: float, pz: float, alcance := ALCANCE) -> bool:
	var d := centro().distance_to(Vector2(px, pz))
	if d <= ALCANCE_PORTA and not t.mesma_altura(px, pz, x + 0.5, z + 0.5): # do alto da escada não se alcança o térreo
		return false
	if d <= alcance:
		return true
	if tipo != "porta" or alcance < ALCANCE or d > ALCANCE_PORTA:
		return false
	# Ponto logo antes da folha, do lado de quem está em (px, pz).
	if em_x:
		return t.visao_livre(px, pz, x + 0.5, z + (-0.05 if pz < z + 0.5 else 1.05))
	return t.visao_livre(px, pz, x + (-0.05 if px < x + 0.5 else 1.05), z + 0.5)

## Quanto menor, mais à mão está um ponto a (dx, dz) de quem olha para "direcao".
static func nota(dx: float, dz: float, direcao: float) -> float:
	var h := Vector2(dx, dz).length()
	if h <= 0.3:
		return h
	return h + (1.0 - (dx * sin(direcao) + dz * cos(direcao)) / h) * 0.6

## Porta ou janela ao alcance da mão, de preferência a que está à frente.
static func perto(t: Mapa, objetos: Array[Movel], px: float, pz: float, direcao: float, alcance := ALCANCE) -> Movel:
	var melhor: Movel = null
	var melhor_nota := INF
	for o in objetos:
		var dx := o.x + 0.5 - px
		var dz := o.z + 0.5 - pz
		if absf(dx) > ALCANCE_PORTA or absf(dz) > ALCANCE_PORTA or Vector2(dx, dz).length() > ALCANCE_PORTA or not o.alcanca(t, px, pz, alcance):
			continue
		var n := nota(dx, dz, direcao)
		if n < melhor_nota:
			melhor_nota = n
			melhor = o
	return melhor
