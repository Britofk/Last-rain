class_name Regras
## Medidas e números do jogo. 1 bloco = 1 metro.

const TPS := 20
const PASSO := 1.0 / TPS
const TAMANHO_CHUNK := 16
const ALTURA_ANDAR := 2.7
const RAIO_CORPO := 0.3
const MAX_JOGADORES := 4
const PORTA_PADRAO := 2567
const SEGUNDOS_PARA_RECONECTAR := 60
const MAX_NOME := 16

enum Acao { PARADO, ANDAR, CORRER, PULAR, AGACHADO, ANDAR_AGACHADO, TRANSPOR, CAIDO, ESQUIVAR, DERRUBADO }
enum Tarefa { NENHUMA, VASCULHAR, COMER, BEBER, CURAR, FABRICAR, PREGAR, DESPREGAR, CONSTRUIR }
enum Desvio { ROLAR, RECUO, ESQUERDA, DIREITA }
enum Oco { COMUM, ENCHARCADO, GRITADOR }
## Estado de porta e janela. Janela quebrada tem cacos presos na moldura: passar corta.
const PORTA := { fechada = 0, aberta = 1, arrombada = 2 }
const JANELA := { fechada = 0, aberta = 1, quebrada = 2, limpa = 3 }
const VIDA_OBJETO := { bau = 150.0, fogueira = 60.0, porta = 100.0, janela = 20.0 }

## Tábuas em portas e janelas. "vida" de cada uma; "tapa": a partir de quantas não se vê através da janela.
const TABUAS := { maximo = 4, vida = 80.0, pregos = 2, tapa = 3 }

## Um dia do jogo dura "dia" segundos. O mundo começa às "comeca" minutos do dia 1.
const RELOGIO := { dia = 40 * 60, comeca = 8 * 60 }
const MINUTOS_POR_SEGUNDO := 1440.0 / (40 * 60)
## A luz dos postes acaba no fim deste dia.
const DIAS_DE_ENERGIA := 3
## Horas seguidas de tempo seco e de chuva; "vira": segundos para a chuva chegar à força máxima.
const CLIMA := { seco = [5.0, 14.0], chuva = [2.0, 6.0], vira = 40.0 }
## O que muda nos Ocos com chuva forte e na noite fechada.
const NA_CHUVA := { velocidade = 1.4, ouvidos = 0.65, bando = 0.8 }
const NA_NOITE := { velocidade = 1.1, ouvidos = 1.2, visao = 0.55 }
## Hordas: a que horas vêm, de quantos Ocos no dia 1, quantos a mais por dia e o máximo.
const HORDA := { horas = [21, 0, 3], comeca = 4, por_dia = 2, maximo = 12, populacao = 50 }
## Segundos por ponto de bateria da lanterna, e metros em volta de um poste ou fogueira em que se é visto de longe.
const LUZ := { bateria = 9.0, poste = 4.5 }

## Raio, em metros, em que os Ocos escutam cada ação.
const BARULHO := { agachado = 1.2, andar = 5.0, correr = 12.0, pular = 6.0, transpor = 5.0, moita = 3.5, porta = 4.0, golpe = 7.0, esquiva = 5.0, batida = 10.0, vidro = 20.0, vasculhar = 2.5, martelo = 12.0, machado = 12.0, cacos = 6.0, grito = 25.0 }
## Quanto do alcance da visão dos Ocos vale contra o jogador. Na moita, só quem está colado percebe.
const VISIVEL := { em_pe = 1.0, agachado = 0.55, na_moita = 0.13 }

## A posição na lista é o "tipo" enviado aos jogadores (ver Oco).
const OCOS := [
	{ nome = "Comum", modelo = "OcoComum", vida = 60.0, velocidade = 0.9, dano = 10, grita = false },
	{ nome = "Encharcado", modelo = "OcoEncharcado", vida = 90.0, velocidade = 0.8, dano = 15, grita = false },
	{ nome = "Gritador", modelo = "OcoComum", vida = 40.0, velocidade = 1.2, dano = 6, grita = true },
]

## Soco. Quem bate de novo dentro de "sequencia" segundos continua: soco, soco com a outra mão, empurrão.
const SOCO := { dano = 20.0, alcance = 1.5, meia_abertura = 0.95, atraso = 0.2, intervalo = 0.5, empurrao = 0.4, quebra = 25.0, sequencia = 1.1 }
## Terceiro golpe: fere pouco, mas joga os Ocos no chão. Voa "longe" metros em "voo" segundos e fica "caido" segundos.
const EMPURRAO := { dano = 8.0, alcance = 1.7, meia_abertura = 1.1, atraso = 0.25, intervalo = 0.9, empurrao = 0.0, longe = 1.5, voo = 0.45, caido = 2.4 }
## Enquanto dura "livre", nenhuma mordida acerta. Recuo e lados andam menos ("curta") que o rolamento.
## "briga": segundos depois de um golpe em que o corpo ainda encara o inimigo.
const ESQUIVA := { duracao = 0.7, livre = 0.5, velocidade = 5.2, intervalo = 0.9, curta = 0.65, briga = 1.2 }
const MORDIDA := { alcance = 1.05, alcance_final = 1.4, atraso = 0.4, intervalo = 1.5 }
## Pancada de um Oco em porta ou janela.
const BATIDA := { dano = 5.0, intervalo = 1.2 }
## Fôlego, de 0 a 100, por segundo ou por ação. Sem fôlego, só volta a correr a partir de "recuperado".
const FOLEGO := { correr = 6.0, pular = 5.0, transpor = 6.0, golpe = 4.0, esquiva = 10.0, parado = 9.0, andando = 5.0, recuperado = 25.0 }
const AGACHADO_VELOCIDADE := 0.95
## Cortes ao passar por uma janela com cacos. "sangra": pontos de vida perdidos, um por segundo.
const CACOS := { chance = 0.6, dano = 6, sangra = 8 }

## Fome e sede vão de 100 (satisfeito) a 0. Um dia do jogo tem 40 minutos.
const CORPO := {
	fome = 100.0 / (55 * 60), sede = 100.0 / (35 * 60), correndo = 1.8, # por segundo; correndo gasta mais
	baixo = 25, bem = 50, # abaixo de "baixo" cansa mais; acima de "bem" a vida volta
	volta = 8.0, sem_comida = 10.0, sem_agua = 6.0, doente = 4.0, cura = 0.4, # segundos por ponto de vida
}
## Segundos que cada coisa leva. Andar interrompe.
const DEMORA := { vasculhar = 1.6, comer = 2.0, beber = 1.6, curar = 3.0, pregar = 3.0, despregar = 2.0 }

## "constroi": multiplica a vida das tábuas. "carga": quilos sem mochila. "tratamento": multiplica o tempo dos curativos. "barulho": o raio dos passos.
const PERSONAGENS := [
	{ id = "dandara", nome = "Dandara", papel = "Enfermeira, 29", detalhe = "Cura mais rápido, carrega menos", modelo = "Sam", andar = 1.6, correr = 4.0, vida = 100, barulho = 1.0, carga = 11.0, tratamento = 0.6 },
	{ id = "tonho", nome = "Tonho", papel = "Pedreiro, 54", detalhe = "Corre menos, constrói melhor", modelo = "Shaun", andar = 1.6, correr = 3.4, vida = 100, barulho = 1.0, carga = 15.0, tratamento = 1.0, constroi = 1.5 },
	{ id = "jade", nome = "Jade", papel = "Entregadora, 19", detalhe = "Rápida e silenciosa, mas frágil", modelo = "Lis", andar = 1.6, correr = 4.6, vida = 75, barulho = 0.75, carga = 15.0, tratamento = 1.0 },
	{ id = "caio", nome = "Caio", papel = "Mecânico, 33", detalhe = "Vai consertar veículos", modelo = "Matt", andar = 1.6, correr = 4.0, vida = 100, barulho = 1.0, carga = 15.0, tratamento = 1.0 },
]

static func personagem(id: Variant) -> Dictionary:
	for p: Dictionary in PERSONAGENS:
		if id is String and p.id == id:
			return p
	return {}

static func dia(minutos: float) -> int:
	return int(minutos) / 1440 + 1

static func hora(minutos: float) -> float:
	return fmod(minutos, 1440.0) / 60

## 1 de dia, 0 na noite fechada.
static func claridade(minutos: float) -> float:
	var h := hora(minutos)
	return smoothstep(5.0, 7.5, h) * (1 - smoothstep(18.0, 20.3, h))

static func tem_energia(minutos: float) -> bool:
	return dia(minutos) <= DIAS_DE_ENERGIA

static func velocidade_esquiva(t: float, tipo: int) -> float:
	return ESQUIVA.velocidade * (1.0 if tipo == Desvio.ROLAR else ESQUIVA.curta) * (1.0 - 0.45 * t / ESQUIVA.duracao)

## Diferença entre dois ângulos, de 0 a PI.
static func entre_angulos(a: float, b: float) -> float:
	return absf(angle_difference(a, b))
