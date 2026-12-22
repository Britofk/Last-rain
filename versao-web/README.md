# Última Chuva, versão web

**Guardada como referência.** O jogo continua no Godot; veja o `README.md` da pasta acima.

Sobrevivência zumbi isométrica para 1 a 4 jogadores, no navegador. Etapa atual: **3, itens, fome e sede**.

## Jogar

Precisa do Node.js 22 ou mais novo. Na primeira vez, `npm install`.

- `npm run jogar`: monta o jogo e abre o servidor em http://localhost:2567
- `npm run dev`: modo de desenvolvimento, em http://localhost:5173

| Tecla | Ação |
| --- | --- |
| WASD ou setas | andar |
| Shift | correr (gasta fôlego) |
| C | agachar e levantar; agachado os passos quase não fazem barulho |
| Espaço | passar por cima de cerca ou janela; longe delas, pular |
| Espaço duas vezes, Q ou botão direito | esquivar: andando, rola; parado, recua; logo depois de um golpe, desvia de lado. No começo da esquiva a mordida erra |
| E | abrir e fechar porta ou janela, vasculhar móvel, pegar o que está no chão |
| Tab ou I | mochila: comer, beber, tratar, empunhar, largar e fabricar (Esc fecha) |
| R | trocar de arma; depois da última, mãos livres |
| Clique | bater na direção do ponteiro; o terceiro golpe seguido empurra e derruba. Também quebra janela e porta |
| F | bater no zumbi mais próximo ou na janela ao lado |
| Roda do mouse | zoom; segurando e arrastando, move a câmera (volta quando você anda) |
| M | ligar e desligar o som (o volume fica na barra do alto) |

## Comandos

- `npm test`: testes de movimento, pulo, zumbis, mapa, sala e itens
- `npm run tipos`: confere os tipos
- `npm run mapa`: cria o mapa de teste se ele não existir. Com `-- --refazer`, apaga o que foi editado e gera de novo.
- `npm run arte`: refaz modelos, texturas e sons a partir de `assets/originais` (os sons precisam do ffmpeg). Com `-- objetos sons`, refaz só essas partes.
- `npm run arte:godot`: leva a arte pronta para a pasta `arte` do projeto Godot

## Mexer nos itens

Tudo em `shared/src/itens.ts`: peso e efeito de cada item, dano e duração das armas, receitas, o que cada tipo de móvel pode ter (`SAQUE`) e o ritmo da fome e da sede (`CORPO`). O modelo de cada item está em `ITENS`, em `assets/preparar.mjs`.

## Editar o mapa

Abra `maps/teste.tmj` no Tiled, desenhe nas camadas `chao`, `paredes`, `moveis` e `natureza`, salve e reinicie o servidor. Na camada `zonas`, um retângulo do tipo `interior` ganha telhado, `inicio` marca onde os jogadores surgem e `ocos` espalha zumbis (propriedade `quantidade`). Um `interior` aceita `cor` (paredes), `porta`, `telha`, `chamine_x` e `chamine_z`. Uma zona `varanda` encostada numa casa ganha cobertura e colunas. Uma zona `enfeite` põe um objeto que não barra ninguém (`modelo`, `giro` em graus, `altura` em metros). Portas e janelas precisam de parede dos dois lados. Um móvel com `interacao` = `vasculhar` e uma `tabela_de_saque` guarda itens.

## Configuração

- `PORT`: porta do servidor (padrão 2567)
- `PASTA_CLIENTE`: pasta do jogo montado
- `VITE_SERVIDOR`: endereço do servidor usado pelo navegador, definido na hora de montar
