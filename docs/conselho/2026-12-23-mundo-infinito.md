# Conselho: como levar o jogo a um mundo infinito

Cinco conselheiros independentes. A revisão cruzada foi dispensada porque a resposta principal foi unânime.

**Veredito: estender a simulação em grade (opção A).** Reescrever sobre a física da Godot joga fora o que funciona; o híbrido cria duas verdades sobre onde está uma parede.

**Correção ao desenho original:** nada de janela circular na memória (falha apontada por três dos cinco). O número do bloco era endereço, posição na memória e chave de salvamento ao mesmo tempo. Na janela circular, um baú já saqueado reapareceria noutra casa. Fica uma janela contínua que desliza, e o que se salva usa coordenada global.

**Riscos aceitos e resposta:**
- Objetos presos ao número do bloco: tudo o que persiste é guardado por pedaço do mundo.
- Travada ao gerar: thread entrega vetores prontos; a cena recebe poucos pedaços por quadro.
- Relevo contaminando tudo: uma altura por ponto da grade, terreno plano sob casas e ruas, encosta forte intransponível, sem cavernas.
- Zumbis fora da janela: guardados como dados do pedaço.
- Testes só de mapa fixo dão falsa segurança: entram testes de sair da janela, voltar e recarregar.

**Sugeriram cortar e NÃO cortamos, porque o usuário pediu:** rios com correnteza, clima por bioma, peixes e pássaros, fome e sede dos animais, reação em cadeia das bombas. Entram em versão simples.

**Aceito:** Terrain3D, malha de navegação e VehicleBody3D ficam de fora; os scripts de `ia/` são portados para a grade, com uma tabela do que foi para onde.
