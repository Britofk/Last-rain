# Última Chuva (nome provisório): especificação do jogo

Versão de 22/12/2026. Os números deste documento são valores iniciais, para ajustar nos testes.

## 1. Visão

Jogo original de sobrevivência zumbi, em visão isométrica, para amigos dividirem o mesmo mundo. Um jogador hospeda e os outros entram por link.

- **Jogadores:** 1 a 4 na primeira versão.
- **Plataforma:** navegador, no computador.
- **Ciclo:** explorar, coletar, fortificar a base e sobreviver à noite.
- **Tom:** tenso e silencioso. Barulho atrai perigo e a morte do personagem é permanente.
- **Referência de gênero:** Project Zomboid. Seguimos o modelo (mundo em grade, personagens 3D vistos em isométrico, sobrevivência). Nomes, mapa, arte, sons e textos são próprios. Nada é extraído do outro jogo.

## 2. Lore

Depois de três anos de seca, choveu 19 dias sem parar no Vale do Calado, um vale fictício no interior do Brasil. A água revirou o fundo da represa e trouxe à tona um fungo desconhecido. Quem bebeu da torneira naquela semana adoeceu e voltou diferente.

Os infectados são os **Ocos**. Enxergam mal e ouvem muito bem. Na chuva, ficam mais rápidos e andam em bando. O exército fechou as duas estradas do vale e não voltou.

**Mistério central:** a companhia da represa sabia do fungo antes da chuva. Os jogadores descobrem isso por bilhetes, gravações de rádio e documentos.

## 3. Tecnologia e visual

O mundo é uma grade de blocos. Personagens, Ocos e objetos são modelos 3D low poly. A câmera é ortográfica em ângulo isométrico.

| Parte | Escolha | Motivo |
| --- | --- | --- |
| Linguagem | TypeScript | Mesma linguagem no servidor e no navegador |
| Renderização | Three.js com câmera ortográfica | Personagens 3D, luz e troca de roupas |
| Servidor | Node.js com Colyseus | Salas e sincronização prontas |
| Editor de mapa | Tiled (exporta JSON) | Gratuito e visual |
| Modelagem | Blender com scripts em Python | O agente consegue automatizar |
| Salvamento | SQLite no computador do anfitrião | Simples, sem serviço externo |
| Interface | HTML e CSS | Inventário e menus fáceis de ajustar |
| Acesso dos amigos | Cloudflare Tunnel | Gratuito para começar |

**Câmera:** rotação de 45° no eixo vertical, inclinação de 30° para baixo, sem rotação pelo jogador. Zoom em 3 níveis.

**Regra de ouro:** o servidor decide movimento, zumbis, dano e itens. O navegador só envia comandos e desenha. O servidor atualiza 20 vezes por segundo e o navegador interpola.

## 4. Mapa

### 4.1 Medidas

| Item | Valor |
| --- | --- |
| 1 bloco | 1 × 1 metro |
| Altura de um andar | 3 metros |
| Chunk (pedaço carregado) | 16 × 16 blocos |
| Mapa de teste | 64 × 64 blocos |
| Primeira versão (Vila do Calado) | 192 × 192 blocos |
| Mapa completo | 512 × 512 blocos |
| Andares | Térreo na primeira versão; depois, até 3 |

O navegador carrega apenas os chunks ao redor do jogador.

### 4.2 Camadas no Tiled

| Camada | Conteúdo |
| --- | --- |
| chao | Terra, asfalto, piso, água |
| paredes | Paredes, janelas, portas e cercas |
| moveis | Armários, camas, geladeiras, prateleiras |
| natureza | Árvores, arbustos, pedras |
| zonas | Áreas de saque, de surgimento de Ocos e interiores |

Cada peça tem propriedades: `bloqueia`, `bloqueia_visao`, `destrutivel`, `vida`, `interacao` (abrir, vasculhar, barricar) e `tabela_de_saque`.

O Tiled é a planta baixa. O jogo troca cada peça da planta pelo modelo 3D correspondente. Paredes e telhados entre a câmera e o jogador ficam transparentes.

### 4.3 Regiões

| Região | Posição | Locais | Perigo |
| --- | --- | --- | --- |
| Sítios da Baixada (início) | Sul | 6 casas, poços, galpões, horta | Baixo |
| Vila do Calado | Centro | Mercado, farmácia, escola, igreja, 20 casas | Médio |
| Rodovia e posto | Leste | Posto, oficina, veículos abandonados | Médio |
| Hospital Regional | Oeste | Recepção, enfermarias, arquivo | Alto |
| Represa | Norte | Barragem, casa de máquinas, escritório | Muito alto |

A estrada principal liga o sul ao norte. Um rio desce da represa e tem duas pontes.

## 5. Personagens

### 5.1 Sobreviventes

Cada jogador escolhe um, sem repetir na partida. Base: vida 100, peso máximo 15 kg, andar 1,6 m/s, correr 4 m/s.

| Personagem | Antes da chuva | Vantagem | Fraqueza | Visual |
| --- | --- | --- | --- | --- |
| Dandara, 29 | Enfermeira | Cura 40% mais rápido | Peso máximo 11 kg | Uniforme verde, cabelo preso, mochila de primeiros socorros |
| Tonho, 54 | Pedreiro | Barricadas com +50% de vida | Corre a 3,4 m/s | Boné, camisa de botão, cinto de ferramentas |
| Jade, 19 | Entregadora de moto | Corre a 4,6 m/s e faz menos barulho | Vida 75 | Jaqueta amarela, capacete pendurado |
| Seu Ananias, 67 | Caçador e pescador | Acha o dobro de comida na mata e rastreia | Cansa 30% mais rápido | Chapéu de palha, colete, barba branca |
| Caio, 33 | Mecânico | Conserta veículos e geradores | Trabalho com +40% de barulho | Macacão azul manchado de graxa |
| Lívia, 41 | Professora de química | Fabrica itens e lê documentos técnicos | Dano corpo a corpo 25% menor | Óculos, cardigã vinho, caderno no bolso |

O jogador pode trocar o nome e as cores da roupa.

### 5.2 Formato dos modelos

| Item | Especificação |
| --- | --- |
| Arquivo | `.glb` (glTF binário) |
| Escala | 1 unidade = 1 metro; altura entre 1,60 e 1,85 m |
| Origem | No chão, entre os pés |
| Orientação | Frente para -Y no Blender |
| Triângulos | 1.500 a 3.000 por personagem |
| Textura | Uma por personagem, 512 × 512 |
| Esqueleto | Um único, humanoide, com cerca de 25 ossos, para todos |
| Partes trocáveis | cabeça, cabelo, tronco, pernas, pés, mochila, chapéu |
| Item na mão | Preso a um osso chamado `mao_d` |

Animações (30 quadros por segundo, sem deslocar a origem): `parado`, `andar`, `correr`, `agachar`, `atacar`, `empurrar`, `vasculhar`, `ferido`, `cair`.

### 5.3 Ocos

| Tipo | Vida | Velocidade | Característica |
| --- | --- | --- | --- |
| Comum | 60 | 0,9 m/s | Anda devagar |
| Encharcado | 90 | 0,8 m/s | Aguenta mais; aparece perto da água |
| Gritador | 40 | 1,2 m/s | Grita e chama os outros |

Na chuva, a velocidade sobe 40%. Usam o mesmo esqueleto, com animações próprias e roupas variadas.

## 6. Jogabilidade

- **Medidores:** vida, fome, sede, cansaço e infecção.
- **Tempo:** 1 dia do jogo = 40 minutos reais.
- **Raio do barulho:** agachado 2 m, andando 5 m, correndo 12 m, quebrando janela 20 m, tiro 60 m.
- **Combate:** armas improvisadas que quebram; armas de fogo raras.
- **Itens:** inventário por peso, saque em móveis e receitas simples.
- **Base:** portas, janelas com tábuas, baús e fogueira.
- **Infecção:** mordida infecta; arranhão tem 15% de chance.
- **Morte:** o corpo vira um Oco com os itens. O jogador volta com outro personagem.

## 7. Multiplayer

1. O anfitrião cria um mundo e recebe um código de sala e um link.
2. Os amigos abrem o link e escolhem personagens.
3. O servidor no computador do anfitrião controla o mundo.
4. O mundo é salvo a cada minuto e ao sair.
5. Quem cair pode reconectar com o mesmo personagem.

## 8. Melhor ferramenta para cada coisa

| O que criar | Como fazer | Alternativa |
| --- | --- | --- |
| Mapa | Você desenha no Tiled; o agente cria o leitor e um primeiro rascunho por script | Gerar tudo por script |
| Paredes, pisos, móveis | Blender com scripts em Python, peças modulares | Pacotes CC0 da Kenney ou Quaternius |
| Personagens | Um corpo base no Blender, com variações de roupa | Modelos CC0 adaptados |
| Animações | Esqueleto único; fazer no Blender | Mixamo (conferir os termos de uso) |
| Texturas | Cores chapadas geradas no Blender | Krita ou GIMP |
| Sons | Bibliotecas livres (conferir a licença de cada som) | Gravar os próprios |
| Interface | HTML e CSS | |
| História | Textos curtos em arquivos JSON | |

O agente consegue gerar geometria simples por código. Personagens e animações costumam exigir vários ajustes, então revise as imagens renderizadas antes de aprovar.

## 9. Pastas do projeto

```text
ultima-chuva/
  client/     navegador (Three.js, interface)
  server/     Node.js e Colyseus
  shared/     tipos e regras usados pelos dois
  assets/     modelos .glb, texturas, sons
  maps/       arquivos do Tiled
  blender/    scripts em Python
  docs/       este documento
```

## 10. Etapas

Cada etapa só começa depois que a anterior funcionar com dois jogadores.

| Etapa | Entrega | Pronta quando |
| --- | --- | --- |
| 1. Movimento | Sala, código e mapa de teste | Duas abas veem uma à outra andar |
| 2. Ocos | Perseguição, audição, dano, morte | 30 Ocos sem travar |
| 3. Itens | Saque, inventário, fome e sede | Os dois veem os mesmos itens |
| 4. Base e tempo | Barricadas, noite, chuva, salvamento | O mundo volta igual após reiniciar |
| 5. Arte | Modelos do Blender na Vila | Seis personagens com animações |
| 6. História | Outras regiões, documentos, final | Dá para chegar ao fim na represa |
| 7. Acesso externo | Túnel e, se precisar, VPS | Um amigo entra de outra casa |

## 11. Instruções para o agente

```text
Leia este documento inteiro antes de programar.
Construa em etapas, na ordem da seção 10.
O servidor decide movimento, zumbis, dano e itens.
Primeiro me mostre o plano da etapa 1 e a estrutura de pastas.
Verifique se Node.js, Git e Blender estão instalados antes de usar.
Ao fim de cada etapa, explique como testar com duas abas e espere minha aprovação.
Use formas simples até a etapa de arte.
Não copie nomes, arte, mapas, sons ou textos de outros jogos.
Registre a licença de todo material de terceiros em docs/licencas.md.
```
