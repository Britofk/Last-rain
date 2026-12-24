# O que mudou no Última Chuva

Cada item mostra como era, como ficou, as vantagens e as desvantagens. É preenchido ao fim de cada etapa. Só entra como **pronto** o que foi testado; o que depende dos seus olhos ou ouvidos fica marcado como **para você conferir**.

## Resumo

| Etapa | Situação |
|---|---|
| Escadas e interiores | Pronto |
| 1. Mundo sem fim | Regras prontas; desenho em construção |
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

**Situação:** pronto, para um jogador.

| | Antes | Agora |
|---|---|---|
| Prefeitura e posto | Só fachada | Têm interior, com móveis e itens para vasculhar |
| Janelas de cima da prefeitura | Blocos azuis, sem nada por dentro | Janelas de verdade, por dentro e por fora |
| Sobrados | Sem acesso ao andar de cima | Escada que funciona e andar de cima mobiliado |
| Subir escada | Não existia | Animação própria, com o pé acompanhando o degrau |
| Zumbis | Só no térreo | Sobem e descem escadas atrás de você |
| Lugares onde o zumbi não alcançava você na Vila | 20 frestas entre parede e muro | Nenhum na busca feita |
| Zumbis presos em cercas (teste) | 3 de 38 | 0 de 321 |
| O que tapa a vista dentro de casa | Garagem, árvores e portas | A garagem e as plantas somem; a porta fica transparente |
| Piso entre cômodos | Um vazava para o outro | Divisa reta, na linha da porta |

**Vantagens:** mais lugares para explorar e se abrigar; o andar de cima usa as mesmas regras de porta, móvel e visão do térreo; não há mais esconderijo perfeito conhecido.

**Desvantagens:**
- Do meio da escada, o zumbi que está no andar de cima ainda não aparece. O tiro acerta, mas às cegas.
- Casa 7: a escada fica atrás da casa, e você aparece por um buraco esfumado na laje.
- Casa 19: copas cobrem parte da escada. Casas 15 e 16: às vezes sobra só o tronco da árvore.
- Casa 4: o telhado do vizinho cobre um canto do térreo. Casa 15: o guarda-roupa tapa quem fica atrás dele.
- Perto de você, o zumbi na beira de uma laje fica quase transparente.
- Uma flecha atirada pela janela de cima cai do lado de dentro.

**Como foi testado:**
- Testes automáticos sem falha, repetidos depois da última mudança.
- 600 perseguições pelas 10 escadas: o zumbi chegou em todas.
- Robô correndo, pulando, esquivando e construindo nos cantos das 10 escadas, sem atravessar parede.
- Busca na Vila inteira por lugares seguros, com portas e janelas abertas. Com elas fechadas, não foi feita.
- Tiros de besta e pistola do meio da escada da casa 2, para cima e para baixo: os quatro acertaram.
- Subindo e descendo sem parar: 99% dos quadros em até 7,7 ms e o pior em 12,1 ms (o limite para 60 quadros por segundo é 16,7 ms).
- Aprovado pelo conselho na segunda rodada.

**Para você conferir:** se a animação de subir parece natural, se os sons estão bons e se a transparência agrada.

## Modelo para as próximas etapas

**Situação** · tabela **Antes / Agora** · **Vantagens** · **Desvantagens** · **Como foi testado** · **Para você conferir**
