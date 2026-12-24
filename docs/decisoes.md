# Decisões depois da especificação

Quando este arquivo e a especificação discordarem, vale este.

| Data | Decisão |
| --- | --- |
| 22/12/2026 | Personagens no estilo do Zombie Apocalypse Kit (corpo baixo, cabeça grande), em vez de proporção humana. Todos usam o esqueleto de 43 ossos do kit. |
| 22/12/2026 | Aproveitar material livre sempre que possível, em vez de criar do zero. |
| 22/12/2026 | Sem Unity nem Godot: Three.js no navegador e Colyseus no servidor. |
| 22/12/2026 | O jogo deve poder ser baixado no computador (Electron), depois da etapa 7. Por isso não depende de sites externos e o endereço do servidor é configurável. |
| 22/12/2026 | Os quatro modelos do kit entram já na etapa 1, como versões provisórias de Dandara, Tonho, Jade e Caio. |
| 22/12/2026 | Os zumbis e o combate básico (etapa 2) entram junto com a melhoria visual. |
| 22/12/2026 | Espaço diante de cerca, caixa, pedra ou janela aberta: o personagem apoia as mãos e passa por cima. Longe delas, é só um pulo no lugar. Os Ocos também passam, mas caem. |
| 22/12/2026 | Casas no estilo de subúrbio americano, com portas e janelas que abrem e quebram. |
| 22/12/2026 | Regras de percepção, barulho e cansaço inspiradas no Project Zomboid (ver `mecanicas-zomboid.md`). |
| 22/12/2026 | Braços dos personagens no mesmo tamanho e com o mesmo movimento dos dois lados. |
| 22/12/2026 | Sons baixos, e vozes dos zumbis discretas: raras, sem agudos e ouvidas só de perto. |
| 22/12/2026 | Combate, esquiva e travessia usam a Universal Animation Library 2; objetos vêm de Kenney, itch.io e Quaternius. |
| 22/12/2026 | Espaço duas vezes esquiva. Porta abre e fecha dos dois lados. Agachado bem visível. |
| 22/12/2026 | Sons escolhidos pelo usuário entre cinco opções: pulo (salto curto), golpe (pesado), acerto (soco seco), ataque do zumbi (rosnado curto), mordida (mastigada). |
| 22/12/2026 | Continuar sem engine pronta: Three.js e Colyseus. |
| 22/12/2026 | **Mudar para o Godot 4.8**, a pedido de quem dirige o projeto. Substitui as duas decisões anteriores sobre engine. As etapas 1 a 3 foram refeitas em GDScript com as mesmas regras e números; a versão web fica em `versao-web`. |
| 22/12/2026 | Quem cria o mundo é o servidor (ENet, porta 2567 UDP). O código do mundo é o endereço dessa pessoa na rede local; também dá para digitar um IP. |
| 22/12/2026 | Etapa 3: vasculhar, inventário por peso, comida, água, curativos, armas improvisadas e receitas. |
| 22/12/2026 | Comer e beber mostram o personagem segurando o item e levando à boca. Entram arco, besta e armas de fogo, com medidor de força e mira pontilhada. |
| 22/12/2026 | **Só dois personagens, um homem e uma mulher: Caio e Dandara.** Substitui os seis da especificação e as provisórias Jade e Tonho. Até quatro pessoas jogam juntas, então o mesmo personagem pode ser usado por mais de uma. |

Ajustes técnicos da etapa 1:

- O mapa fica em `.tmj` e `.tsj`, as extensões atuais do Tiled para JSON.
- Quem cai tem 60 segundos para voltar com o mesmo personagem.
- O personagem contorna quinas sozinho, para não prender em portas.

Ajustes técnicos da etapa 2:

- Paredes, portas, janelas e cercas ocupam só 20 cm no meio do bloco. O mapa continua em blocos de 1 m.
- Cada mundo guarda o estado das próprias portas e janelas; o mapa em disco não muda.
- A cena de passar por cima e o deslocamento no servidor usam a mesma curva (`TRANSPOR`, em `jogo/regras/movimento.gd`), para as mãos caírem na cerca.
- Sem arma na mão, o ataque é um soco.
- Quem morre volta como uma pessoa nova, sem os itens. É provisório, até existir o fim de partida.
- O jogo reduz a nitidez sozinho quando fica abaixo de 40 quadros por segundo.
- Os originais ficam em `versao-web/assets/originais` e não vão para o jogo. Em `versao-web`, `npm run arte` prepara a arte e `npm run arte:godot` a leva para `arte/`.
- A versão gratuita da Universal Animation Library 2 não traz esquiva nem travessia prontas. A travessia junta a subida de 1 m com a queda. O rolamento vem da biblioteca 1, e o recuo e os desvios, do KayKit.
- No espaço duplo, o primeiro toque já pula; o segundo troca o pulo pela esquiva e devolve o fôlego do pulo.
- Portas alcançam 2,1 m, nunca através da parede. Quem está no vão dá um passo para o lado quando a porta fecha; um Oco no vão não deixa fechar.
- Dois socos e um empurrão formam a sequência. O empurrão derruba o Oco por 2,4 s.
- O nível de cada som está em `NIVEL`, no arquivo `jogo/som.gd`.

Ajustes técnicos da etapa 3:

- O conteúdo de um móvel é sorteado quando alguém o vasculha pela primeira vez, e só então vai para os jogadores. Depois disso é o mesmo para todos.
- Vasculhar, comer, beber, tratar e fabricar levam alguns segundos. Andar, brigar ou apanhar interrompe, sem gastar o item.
- Comida e água vão de 100 a 0: a água acaba em 35 minutos e a comida em 55. Abaixo de 25, o fôlego volta mais devagar; no zero, perde-se vida.
- A vida só volta sozinha com comida e água acima de 50, um ponto a cada 8 s. Curativos recuperam mais e estancam o sangue.
- Água da torneira adoece, por causa do fungo. Ferver num fogão ou numa fogueira resolve.
- A mochila aumenta a carga em 6 kg. Não dá para passar do peso máximo.
- Com arma, o terceiro golpe seguido continua sendo o empurrão.
- Quem morre leva os itens para o Oco em que se transforma; derrubado, ele os deixa no chão. Um Oco comum às vezes tem algo no bolso.
- Armas de fogo, cansaço (sono) e infecção ficaram de fora.

Ajustes técnicos da etapa 4:

- O mundo começa às 8h do dia 1. Um dia são 40 minutos reais; escurece entre 18h e 20h e clareia entre 5h e 7h30.
- À noite os Ocos enxergam pouco mais da metade, ouvem 20% melhor e andam 10% mais rápido. Lanterna, poste e fogueira anulam a vantagem do escuro: quem está na luz é visto de longe.
- Às 21h, 0h e 3h um bando procura alguém: 4 Ocos no dia 1, mais 2 por dia, até 12.
- A chuva vem depois de 5 a 14 horas secas e dura de 2 a 6 horas do jogo. Os Ocos ficam 40% mais rápidos, andam mais juntos e ouvem menos.
- A luz da rua e das casas acaba no fim do dia 3.
- Porta e janela recebem até 4 tábuas, de 80 de vida cada (120 as do Caio, que também prega mais depressa). Com 3 não se vê através da janela. Os Ocos precisam derrubar todas antes da porta ou do vidro, e preferem a entrada mais fraca.
- Baú (4 madeiras, 4 pregos) e fogueira (3 madeiras) vão no bloco à frente, nunca ao lado de porta nem na água. Os Ocos podem quebrá-los, para ninguém se trancar num cercado de baús.
- Madeira também sai de árvore, com machado, e pregos saem de sucata, com martelo.
- O personagem de quem sai fica guardado, com o que carrega, e ninguém mais pode usá-lo. A pessoa é reconhecida pelo nome.
- O mundo salvo traz tudo: hora, chuva, Ocos, portas, tábuas, móveis, chão e personagens. Só as ações em andamento recomeçam.
- O salvamento usa arquivos do próprio Godot em vez de SQLite: um por mundo, sem instalar nada.

Ajustes técnicos da etapa 5:

- Caio ficou com a habilidade de construir melhor, que era do Tonho. Dandara cura mais rápido e carrega menos.
- Mundos salvos antes continuam abrindo: quem era Jade vira Dandara, quem era Tonho vira Caio.
- As mãos são calculadas em cima da animação: a palma encosta no objeto e os dedos fecham conforme a grossura dele (`jogo/cena/bracos.gd`).
- A força do arco muda alcance e dano. O servidor calcula o voo da flecha e quem ela acerta; a linha pontilhada usa a mesma conta.
- Flechas e virotes que não quebram podem ser recolhidos.
- A planta aprovada da Vila está em `docs/vila-planta.png` e, em números, em `docs/vila-planta.json`.
- As casas seguem o interior do Brasil, com os modelos do Kit Prédios Brasil Low Poly. Isso substitui o estilo de subúrbio americano, que ficou só no mapa de teste.
- Mundo novo abre na Vila do Calado (192 × 192). Mundo salvo antes continua no mapa de teste em que nasceu.
- Entra-se nas 20 casas, na igreja, na escola, no mercado, na farmácia, no posto e na prefeitura. A prefeitura e os sobrados têm escada e andar de cima; nas casas 7 e 19 a escada é por fora e leva à laje.
- No mercado, só uma parte das prateleiras tem o que pegar.
- O Oco comum pode ter sido um de quatro moradores, ou o zumbi do kit. A aparência não muda a força e é igual para todos os jogadores.
- Além da borda do mapa há mata só para os olhos.
