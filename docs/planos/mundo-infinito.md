# Etapa 1: mundo procedural por pedaços

## Ideia
A simulação continua numa grade contínua, a **janela**, com o jogador perto do meio. O resto do mundo é gerado por semente ou lido do que foi guardado. Quando o jogador se afasta do meio, a janela **desliza** um número inteiro de pedaços e todas as coordenadas locais mudam junto. Assim colisão, visão, caminhos, tiros, escadas e salvamento de mapas fixos seguem com as mesmas contas.

- Pedaço: 32 x 32 blocos. Janela: 8 x 8 pedaços (256 x 256), `fundo_andar` = 256, `fundo` = 512.
- `Mapa.origem: Vector2i`, em pedaços: bloco global = local + origem * 32. Global nunca vira número de bloco único; a chave persistente é (pedaço, andar, bloco dentro do pedaço).
- Desliza quando o jogador sai dos 2 pedaços centrais. O deslocamento soma-se, no mesmo tique, a jogador, Ocos, destinos e memórias, itens, tiros, construções, portas, recipientes, sons e cheiros; o cliente desloca trilhas, câmera, malhas e efeitos no mesmo quadro. Nada pode piscar.
- Mapas fixos ("teste" e a "vila" dos mundos salvos antes) continuam: janela do tamanho do mapa, origem 0, nunca desliza. Mundo novo usa o mapa "mundo".

## Gerador (`jogo/mundo/`)
- Função pura: (semente, pedaço) -> dados do pedaço: chao, paredes, moveis, natureza, andar de cima, alturas (33 x 33 cantos), zonas, bioma. Mesma semente, mesmo mundo. Roda em `WorkerThreadPool`, sem tocar na cena.
- Ruído com `FastNoiseLite`: altura, umidade, temperatura e rios (|ruído| perto de zero).
- Biomas: campo, mata, brejo, sertão, serra (com neve nos altos), à beira de lagos e rios. Cada um com chão, plantas, animais, Ocos e clima (sol, chuva, neblina, neve).
- Estradas numa malha larga, com curvas suaves pelo ruído, terreno aplainado e pontes ou vau sobre a água. Povoados nos cruzamentos sorteados: casas, posto, mercado etc. tirados das mesmas plantas da Vila, em lotes planos. Sítios isolados fora deles.
- A Vila do Calado é um lugar fixo do mundo, perto da origem, e é onde se começa. As estradas dela emendam nas do mundo.
- Construção que cruza a borda de um pedaço: decidida por região maior e recortada em cada pedaço, sempre igual, não importa a ordem de geração.

## Relevo
- `alturas`: uma por canto de bloco; dentro do bloco, interpolação. `Mapa.altura` soma relevo + andar/escada. Plano sob construção e rua.
- Encosta com mais de ~45° bloqueia (jogador, Oco, animal); as menores mudam um pouco o ritmo. Morro no meio do caminho tapa a visão. Tiros seguem o terreno como já fazem na escada.
- Desenho: malha do chão por pedaço com as alturas; plantas, móveis de rua e corpos assentados nela. Montanha entre a câmera e o jogador não o esconde (mesmo recorte das árvores).

## Persistência
Ao sair da janela, o pedaço guarda só o que mudou: portas, janelas, tábuas, recipientes já vasculhados, itens no chão, construções, árvores cortadas, Ocos e animais (vivos, com vida e origem). Ao voltar, gera de novo e aplica a diferença. O arquivo do mundo guarda semente, origem, pedaços mudados e o que está na janela. Pedaço visitado e limpo volta a ter Ocos devagar, com os dias.

## Pronto quando
- Robô corre 10 minutos numa direção (e uma vez em cada um dos quatro sentidos, mais curto): sem buraco, sem fim, pior quadro < 33 ms fora o carregamento inicial, memória estável.
- Quebra uma porta, saqueia, larga um item, constrói um baú com coisas, anda 600 m, volta: tudo igual. O mesmo salvando e reabrindo no meio.
- Mesma semente, pedaços gerados em ordens diferentes: iguais byte a byte.
- Todos os testes anteriores passam.
