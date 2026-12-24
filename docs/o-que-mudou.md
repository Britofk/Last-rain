# O que mudou no Última Chuva

Cada item mostra como era, como ficou, as vantagens e as desvantagens. É preenchido ao fim de cada etapa. Só entra como **pronto** o que foi testado; o que depende dos seus olhos ou ouvidos fica marcado como **para você conferir**.

## Resumo

| Etapa | Situação |
|---|---|
| Escadas e interiores | Implementado; o conselho pediu retoques |
| 1. Mundo sem fim | Em construção |
| 2. Água e natação | A fazer |
| 3. Gráficos, vegetação e animais | A fazer |
| 4. Inteligência dos zumbis | A fazer |
| 5 e 6. Personagem, sujeira e cheiro | A fazer |
| 7. Carros | A fazer |
| 8. Armas e posto | A fazer |
| 9. Interface | A fazer |
| 10. Validação final | A fazer |

## Desempenho

Medido no seu computador (RTX 4060 Ti). O passo do servidor é a conta de zumbis, movimento e itens, feita 20 vezes por segundo; o limite é 50 ms.

| Medida | Antes das etapas | Agora |
|---|---|---|
| Quadros por segundo na rua, sem limite do monitor | cerca de 630 | a medir |
| Quadros por segundo dentro de casa, sem limite do monitor | cerca de 390 | a medir |
| Passo do servidor, média | 4,2 ms | a medir |
| Passo do servidor, pior caso | 10,5 ms | a medir |
| Tamanho do mundo | 192 x 192 m | a medir |

## Escadas e interiores

**Situação:** implementado; o conselho pediu retoques.

| | Antes | Agora |
|---|---|---|
| Prefeitura e posto | Só fachada | Têm interior, com móveis |
| Sobrados | Sem acesso ao andar de cima | Escada que funciona e andar de cima mobiliado |
| Subir escada | Não existia | Animação própria, com o pé acompanhando o degrau |
| Zumbis | Só no térreo | Também sobem e descem escadas |
| Cobertura da garagem | Tapava a escada vista de dentro | Some quando você está no térreo da casa |
| Zumbis presos em cercas (teste) | 3 de 38 | 0 de 321 |

**Vantagens:** mais lugares para explorar e se abrigar; o andar de cima usa as mesmas regras de porta, móvel e visão do térreo.

**Desvantagens:**
- No canto da casa 13, o zumbi não alcança o jogador. Em correção.
- Na casa 15, a porta aberta no alto da escada esconde parte do personagem.
- Uma flecha atirada pela janela de cima cai do lado de dentro.

## Modelo para as próximas etapas

**Situação** · tabela **Antes / Agora** · **Vantagens** · **Desvantagens** · **Como foi testado** · **Para você conferir**
