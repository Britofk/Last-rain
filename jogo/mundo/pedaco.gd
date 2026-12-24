class_name Pedaco
extends RefCounted
## Um quadrado de 32 x 32 blocos do mundo sem fim, só com dados. Quem faz é o Gerador; ninguém muda depois.
## Bloco (x, z) do pedaço: índice z * LADO + x. Canto: z * (LADO + 1) + x.

const LADO := 32

## Posição em pedaços: o bloco global é lugar * LADO + bloco.
var lugar := Vector2i.ZERO
## O bioma do meio do pedaço e o de cada bloco (posição em Gerador.BIOMAS).
var bioma := ""
var biomas := PackedByteArray()
## Camada -> número da peça por bloco, com os números de mapas/vila.tsj (os 50 primeiros são os de pecas.tsj).
var camadas := {}
## O mesmo, no andar de cima; {} quando não há nada lá.
var cima := {}
## Altura do terreno em cada canto, em metros. Na água é a da margem: a superfície fica Chao.NIVEL_AGUA abaixo dela.
## Ponte e vau seguem esta altura.
var alturas := PackedFloat32Array()
## Profundidade em metros, 0 no seco. Continua valendo embaixo da ponte.
var agua := PackedFloat32Array()
## Direção e velocidade da correnteza, em m/s. Zero em lago.
var correnteza := PackedVector2Array()
## 1 onde se passa por cima da água numa ponte. Água sem ponte e sem a peça "agua" é vau.
var ponte := PackedByteArray()
## Como as de Mapa.zonas, com x e z a partir do canto do pedaço, mais "andar" (0 ou 1): a do andar de cima não soma nada em z.
var zonas: Array[Dictionary] = []

static func que_tem(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / LADO), floori(z / LADO))

## Índice, no pedaço dele, de um bloco global.
static func bloco(x: int, z: int) -> int:
	return posmod(z, LADO) * LADO + posmod(x, LADO)

func altura_no_bloco(i: int) -> float:
	var c := i + i / LADO
	return (alturas[c] + alturas[c + 1] + alturas[c + LADO + 1] + alturas[c + LADO + 2]) / 4

func em_bytes() -> PackedByteArray:
	return var_to_bytes([lugar, bioma, biomas, camadas, cima, alturas, agua, correnteza, ponte, zonas])
