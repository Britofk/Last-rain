# Project Zomboid: o que estudamos e onde entra no nosso jogo

Usamos as **regras** como referência. Nomes, mapa, arte, sons e textos são nossos ou de bibliotecas livres. Os números são nossos.

## Já no jogo

| No Project Zomboid | Aqui |
| --- | --- |
| Zumbis se guiam pela visão e depois pelo som | Cada Oco tem alcance de visão e audição um pouco diferente. Quem é visto é perseguido; quem só é ouvido atrai para o lugar do barulho. |
| Agachar reduz ruído e chance de ser visto | C agacha: anda devagar, faz quase nenhum ruído e é visto de metade da distância. |
| Folhagem ajuda a se esconder | Moitas: parado ou agachado dentro delas, só um Oco colado percebe. Se ele viu você entrar, continua atrás. |
| Perder de vista não encerra a caçada | Vão ao último lugar em que viram você e procuram em volta. |
| Barulho atrai | Correr 12 m, porta batendo 10 m, vidro 20 m, Gritador 25 m. |
| Janelas abrem, quebram e podem ser puladas | E abre, golpe quebra, Espaço pula. Vale para os Ocos também. |
| Cacos cortam quem passa | 60% de chance de corte e sangramento. Um segundo golpe limpa a moldura. |
| Zumbis batem em portas e janelas até quebrar | Porta aguenta 100 de dano, janela 20. |
| Zumbis tropeçam ao passar cercas | Passam por cima, caem e ficam 1,6 s no chão, levando dano dobrado. |
| Cansaço limita corrida e luta | Fôlego: correr, pular e bater gastam. Sem ele não se corre, e o soco cai à metade. |
| Empurrar derruba o zumbi | O terceiro golpe seguido empurra; o Oco cai e leva 2,4 s para voltar. |
| Zumbis andam em bandos | Parados, tendem a andar na direção uns dos outros. |
| Não se vê atrás de paredes nem das costas | Ocos fora da vista do personagem somem da tela, mas continuam sendo ouvidos. |
| Paredes da frente baixam dentro de casa | Igual, seguindo o jogador de cômodo em cômodo. |
| Vasculhar móveis leva tempo e o saque depende do cômodo | Cozinha tem comida, banheiro tem curativo, bancada tem ferramenta. 1,6 s para abrir. |
| Inventário por peso, mochilas | 15 kg (Dandara 11), mais 6 com mochila. |
| Armas improvisadas gastam e quebram | 11 armas; cada golpe certeiro gasta uma. |
| Mirar parado acerta mais; o tiro chama os zumbis | Arco com força, besta, pistola, espingarda e rifle; a mira firma com o tempo, o arco é quase mudo e o tiro atrai de longe. |
| Fome e sede, com efeito no corpo | Ver `CORPO` em `jogo/regras/regras.gd`. |
| Bem alimentado, o corpo se recupera | Comida e água acima de 50. |
| Água contaminada, ferver | Torneira adoece; fogão ou fogueira purifica. |
| Fabricação | Curativo, lança, taco com serra. |
| Zumbis têm itens, e o morto carrega os seus | Caem no chão quando o Oco cai de vez. |
| Tábuas em portas e janelas | Até 4, com martelo, madeira e pregos. Os Ocos batem nelas primeiro. |
| Construção | Baú e fogueira. |
| Dia e noite | 40 minutos por dia. No escuro eles veem menos e ouvem mais; a luz denuncia. |
| Lanterna e pilhas | A bateria dura 15 minutos acesa. |
| Chuva | Abafa os sons. Aqui, também deixa os Ocos 40% mais rápidos e em bando. |
| A energia é cortada | No fim do dia 3 os postes e abajures se apagam. |
| O mundo e o personagem continuam salvos | A cada minuto e ao sair. |

## Ainda não está no jogo

| No Project Zomboid | Quando entra |
| --- | --- |
| Golpe próprio no zumbi caído | Etapa de combate |
| Comida que estraga, saque que reaparece, peso atrasando o passo | A decidir |
| Sono, frio, humor | Etapa de sobrevivência |
| Ferimento por parte do corpo, infecção pela mordida | Etapa de sobrevivência |
| Paredes, móveis e cercas construídos | A decidir |
| Água cortada, coleta de chuva | A decidir |
| Carros dirigíveis, alarmes | Etapa de veículos |
| Profissões, habilidades, leitura | Etapa de progressão |
| Horda que migra, helicóptero | Etapa de mundo |
| Cerca que cede com muitos zumbis, cortinas, trancas | A decidir |

Fontes: [Sneaking](https://pzwiki.net/wiki/Sneaking), [Zombie](https://pzwiki.net/wiki/Zombie), [Broken Glass](https://pzwiki.net/wiki/Broken_Glass) e o [diário de desenvolvimento sobre janelas](https://projectzomboid.com/blog/news/2012/01/update-news-windows-of-death-carpentry-and-content-lock/).
