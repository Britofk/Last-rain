# Última Chuva

Sobrevivência zumbi isométrica para 1 a 4 jogadores, feita no **Godot 4.8**. Etapa atual: **5, arte**.

## Jogar

1. Abra o Godot 4.8, escolha **Importar** e aponte para o `project.godot` desta pasta. Na primeira vez ele leva um instante preparando os modelos.
2. Aperte **F5**.
3. Escolha Dandara ou Caio e escreva seu nome. Mais de uma pessoa pode usar o mesmo personagem. É com ele que você volta ao seu personagem.
4. Quem cria o mundo vê um código no alto da tela. Os outros digitam esse código no menu.

O computador de quem cria o mundo é o servidor: se essa pessoa sair, o mundo fecha. O código funciona entre computadores **na mesma rede**. O Windows pode pedir permissão na primeira vez; aceite para redes privadas. Para jogar pela internet, use uma rede virtual como o Tailscale e digite o endereço IP no lugar do código, ou libere a porta 2567 (UDP) no roteador.

**Testar com dois jogadores num computador só:** no Godot, menu *Depurar → Personalizar Instâncias de Execução*, ative várias instâncias, deixe 2 e aperte F5. Crie o mundo numa janela e use o código na outra.

| Tecla | Ação |
| --- | --- |
| WASD ou setas | andar |
| Shift | correr (gasta fôlego) |
| C | agachar e levantar; agachado os passos quase não fazem barulho |
| Espaço | passar por cima de cerca ou janela; longe delas, pular |
| Espaço duas vezes, Q ou botão direito (sem arma de tiro apontada) | esquivar: andando, rola; parado, recua; logo depois de um golpe, desvia de lado. No começo da esquiva a mordida erra |
| E | abrir e fechar porta ou janela, vasculhar móvel, pegar o que está no chão |
| Tab ou I | mochila: comer, beber, tratar, empunhar, largar e fabricar (Esc fecha) |
| R | trocar de arma; depois da última, mãos livres |
| L | acender e apagar a lanterna |
| B | pregar uma tábua na porta ou janela à frente: gasta 1 madeira e 2 pregos, com martelo |
| X | tirar uma tábua, ou desmontar um baú ou fogueira |
| Clique | bater na direção do ponteiro; o terceiro golpe seguido empurra e derruba. Também quebra janela e porta |
| Segurar o clique, com arco, besta ou arma de fogo | apontar. No arco, puxa a corda: quanto mais força, mais longe e mais forte. A linha pontilhada mostra o caminho e fica laranja e vermelha onde o tiro perde força |
| Soltar o clique | atirar; botão direito ou Esc desiste sem gastar munição |
| T | recarregar a besta ou a arma de fogo |
| F | bater no zumbi mais próximo ou na janela ao lado |
| Roda do mouse | zoom; segurando e arrastando, move a câmera (volta quando você anda) |
| M | ligar e desligar o som (o volume fica na barra do alto) |
| F11 | tela cheia |

## Mundos guardados

O mundo é salvo a cada minuto e ao sair, no computador de quem o criou. No menu, **Seus mundos** mostra os guardados: *Continuar* abre no ponto em que parou, e cada pessoa volta ao próprio personagem usando o mesmo nome. *Apagar* manda o arquivo para a lixeira do Windows.

Os arquivos ficam em `%APPDATA%\Godot\app_userdata\Última Chuva\mundos`. Ao lado de cada um há um `.antes`, com a gravação anterior: se o arquivo estragar, o jogo usa esse.

## Pastas

- `jogo/regras`: movimento, mapa, móveis e itens. Vale igual para servidor e jogador.
- `jogo/servidor`: o mundo, os zumbis e o caminho deles. Só o servidor decide.
- `jogo/cena` e `jogo/telas`: o que se vê. `jogo/rede.gd`: conexão. `jogo/som.gd`: sons e o nível de cada um.
- `arte`, `mapas`: modelos, texturas, sons e o mapa.
- `docs`: especificação, decisões, mecânicas e licenças.
- `versao-web`: a primeira versão, em Three.js e Colyseus, guardada como referência. Também é ela que prepara a arte.

Peso, efeito, dano, receitas e o que cada móvel guarda estão em `jogo/regras/itens.gd`. Relógio, chuva, hordas e tábuas estão em `jogo/regras/regras.gd`. O ritmo da fome e da sede está em `CORPO`, em `jogo/regras/regras.gd`.

## Editar o mapa

O jogo novo abre em `mapas/vila.tmj`, a Vila do Calado; `mapas/teste.tmj` é o mapa pequeno das primeiras etapas. Abra um deles no Tiled, desenhe nas camadas `chao`, `paredes`, `moveis` e `natureza`, salve e abra o jogo de novo. As zonas e propriedades estão explicadas em `versao-web/README.md`.

A Vila também pode ser refeita do zero, com `npm run vila -- --refazer` em `versao-web`: isso apaga o que foi desenhado à mão. As plantas das casas estão em `versao-web/maps/gerar-vila.ts`, e o corte dos prédios em `versao-web/assets/predios.mjs`.

## Testes e servidor sem janela

Troque `godot` pelo caminho do executável `..._console.exe`.

```
godot --headless --path . -s testes/rodar.gd
godot --path . res://testes/robo.tscn --windowed -- PASTA_DAS_FOTOS combate
godot --headless --path . -- --servidor
```

O primeiro confere as regras. O segundo abre o jogo e joga sozinho; `lugares` tira fotos, e `anfitriao` com `visita`, abertos juntos, testam dois jogadores; `base_a` com `base_b` testam fechar e reabrir o mundo; `noite` mostra chuva, luzes e construções; `tiro` e `fogo` comem, bebem e atiram; `tiro_a` com `tiro_b` conferem isso a dois; `vila` e `vila_casas` fotografam a Vila, `vila_corrida` mede os quadros por segundo nela, e `vila_a` com `visita_vila` a testam a dois. `godot --path . -s testes/poses.gd -- FOTO.png arco` fotografa as mãos (também `armas`, `comida` e `recarga`). O terceiro abre só o servidor, que continua sempre o mesmo mundo (`servidor.mundo`) e o salva a cada minuto.

## Licenças

Veja `docs/licencas.md`.
