# Interiores, andares e escadas: contrato entre os agentes

## Pedido do usuário
> "Vamos resolver isso aqui ''A prefeitura e o posto de combustível são só fachada'' leve a prefeitura e o posto para o godot ou blender e modele eles de uma forma que tenha interior e as escadas funcione cria a animação de subir escadas para o personagem subi escadas e adicione Os sobrados têm que te escada para o andar de cima. procure esse assets"

## Como o andar de cima existe
- Mesma grade, mais ao sul: o bloco (x, z) do andar de cima é (x, z + `fundo_andar`). A Vila passa a ter 192 de largura e **384 de fundo**, com a propriedade de mapa do Tiled `andar` = 192 (int). A largura não muda, para os índices dos mundos salvos continuarem valendo. O mapa de teste não tem andares.
- Camada `chao` = 0 no andar de cima quer dizer vazio: não se pisa. Só há piso dentro das casas que têm andar.
- Escada: blocos da camada `moveis` com os tipos `escada_l`, `escada_o`, `escada_s`, `escada_n` (leste +x, oeste -x, sul +z, norte -z = para onde SOBE). Não têm `bloqueia`. Uma escada é uma fileira reta de **4 blocos** na direção da subida, com 1 ou 2 de largura. **Os mesmos 4 blocos com o mesmo tipo existem no andar de cima** e ali são o vão. Antes do pé (térreo) e depois do alto (andar de cima) precisa haver um bloco livre, com piso, da largura da escada.
- Os lados da escada e do vão barram sem precisar de parede.
- `Mapa` (jogo/regras/mapa.gd) já tem: `degrau`, `andar(z)`, `na_escada`, `subida` (0..1), `altura` (0..2.7), `no_mundo(x,z)` -> Vector3 da cena, `rumo`, `juntar`, `troca_de_andar`, `cabe`, `visao_livre` e `linha_livre` com andares; `Movimento.levar`; `Caminhos` com ligações. Testes em testes/andares.gd.
- Zonas do andar de cima: `interior` com o mesmo `grupo` da casa, em z + 192, e a propriedade `andar` = 1. As do térreo não têm a propriedade. Zonas `ocos` podem ficar no andar de cima. Só existe a zona `predio` do térreo.

## Peças e animações
- `objetos.glb`: peça `escada`: um lance de 4 blocos de comprimento e 1 de largura (~0,96 × 2,7 × 4 m), origem no centro da base, subindo para **-z** (como `escada_n`). E os móveis novos.
- `predios.glb`: continua `<nome>_cima`, `_cor`, `_fora`. "cima" some quando o jogador entra.
- Personagens e Ocos: clipes `SubirEscada` e `DescerEscada`, em ciclo, sem deslocar a raiz. Um ciclo = dois passos (pé esquerdo e direito) = 1/4 da escada em cada passo de dois degraus; o modelador escreve na entrega quantos metros de subida (y) um ciclo cobre. O cliente avança o clipe pela altura já subida, não pelo relógio.

## Velocidade na escada
0,6 × a normal, para todos (constante em Regras).

## Donos dos arquivos
| Etapa | Agente | Pode alterar |
|---|---|---|
| 1 | programador (servidor) | `jogo/regras/*.gd`, `jogo/servidor/*.gd`, `jogo/rede.gd`, `testes/andares.gd`, `testes/ocos.gd`, `testes/mundo.gd`, `testes/tiro.gd`, `testes/regras.gd`, `testes/base.gd` |
| 1 | modelador | `versao-web/assets/**`, `versao-web/maps/**`, `versao-web/client/public/**` (gerados), `arte/**`, `mapas/vila.*`, `jogo/cena/pecas.gd`, `testes/vila.gd`, `docs/licencas.md` |
| 2 | programador (cliente) | `jogo/cena/*`, `jogo/partida.gd`, `jogo/principal.gd`, `jogo/som.gd`, `jogo/trilha.gd`, `jogo/telas/*`, `project.godot` |
| 3 | testador | `testes/robo.gd`, `testes/poses.gd` |

`jogo/regras/itens.gd` (nomes de móveis e tabelas de saque) é do servidor; o modelador diz na entrega quais tipos novos com saque criou. Para não travar, os combinados são: `escrivaninha` (tabela `escritorio`), `arquivo` (tabela `escritorio`), `estante` (já existe).
