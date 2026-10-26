# Bean Trigger — Documento de Design

## Nome
**Bean Trigger** — shooter de plataforma e ação 2.5D para Android (Godot 4.6, referência Killer Bean Unleashed + mecânicas Johnny Trigger).

## Mecânica principal
**Tiro com mira manual por arrasto (100 % manual, sem auto-mira).** Segurar o botão TIRO e arrastar define a direção do disparo; sem arrasto sai na horizontal ou na última direção memorizada (1,5 s). Tudo no combate nasce daqui: posicionar-se, mirar e disparar com intenção — a skill do jogo é apontar depressa sob pressão.

## Mecanicas
1. **Arsenal de armas** — 5 armas orientadas a dados (Pistol, SMG, Magnum, Sniper hitscan, Shotgun em leque), munição limitada (a pistola é infinita) e troca por toque no círculo.
2. **Especial: pulso elétrico** — um toque abre um domo que apaga balas inimigas, trava a sniper deles, atordoa quem chega perto e imuniza contra explosões. Custa barra, que recarrega a matar.
3. **Explosivos arremessáveis** — Grenade e Dynamite com lançamento automático (toque rápido) ou mira manual com preview de trajetória (arrasto); barris com reação em cadeia.
4. **Salto duplo + movimento manual** — deslocamento por botões, sem autorun.
5. **Refém e fogo amigo = derrota** — balas, sniper e explosões matam o refém; ganhar exige resgatá-lo vivo.
6. **Knockback com hit-stun** — armas pesadas empurram e atordoam inimigos, criando o ritmo de empurra-respira-atira.
7. **Titan (power-up)** — pickup que transforma o player num robô gigante com vida própria (dano vai só para ela), minigun + salva de mísseis (as armas do Titan inimigo). Só acaba quando a vida do Titan zera: explode (só visual + knockback, sem dano) e o player volta ao normal. Mecânica destrancada a pedido do autor (2026-10-25).

8. **Missil (nivel 11, a pedido do autor 2026-10-26)** — arma de projetil com mira manual por arrasto (como a sniper), 4 misseis por pickup (max. 8), unica arma que afeta os helicopteros (3 acertos cada); tambem explode inimigos e barris. Vem de inimigos portadores de caixa que fogem de ti.

## Sub-mecanicas
- Pierce (atravessar inimigos), spread da shotgun, falloff de explosão (100 % → 50 %).
- Memória de mira, magnetismo de 10° em inimigos/barris, linha de mira cortada na borda do ecrã.
- Bullet time do especial e da mira de explosivo; hit-stop ao matar; tremor de câmara.
- Ataque rápido corpo a corpo (dano 2, empurra forte): resposta quando te cercam, sem gastar munição.

## Combinações oficiais (mecânicas trancadas a partir daqui)

- **A. Knockback + cadeia** — atira o inimigo para cima do barril e foge do raio.
- **B. Refém + granada** — limpar o muro com arco sem apanhar o refém (linha de visão decide).
- **C. Pulso + duelo** — abre o domo e mira a sniper descansado 2,5 s.

Regra do plano (etapa 2 cumprida): não adicionar nem mudar mecânicas. Só level design, arte e polimento.
- Drops de vida/munição, pickups de arma/explosivo, recompensa de especial por kill.
- IA por estados (IDLE/ALERT/COMBAT/SEARCH) com "!" e "?", variantes (gunner/rusher/sentinel/grenadier/sniper) e barra de vida.
- Qualidade adaptativa no Android (níveis q1/q2) para 60 fps em telemóveis fracos.

## Qual o estilo e câmera do seu jogo
**Estilo:** noir de silhuetas — bonecos e cenário em formas primitivas escuras sobre fundos coloridos contrastantes, sem texturas nem modelos (placeholders primo, arte final depois).
**Câmera:** lateral fixa em 3D real (mundo 3D, jogabilidade travada no plano XY), que segue o player com look-ahead na direção da mira e recuo com a sniper (zoom 2x), mais tremor por impacto.

## Por que você PRECISA dessa câmera
1. **A mira é um gesto no espaço.** O arrasto só faz sentido se a direção no dedo for a direção no mundo — a lateral fixa garante isso; qualquer perspetiva ou rotação partia a correspondência e a linha de mira mentia.
2. **Ler arcos e linhas.** Granadas voam em arco e a sniper estende uma linha até à borda do ecrã: de lado, o jogador julga distâncias, alturas e trajetórias num relance; de cima ou em 1ª pessoa, plataformas em alturas diferentes tornavam-se ilegíveis.
3. **Plataforma legível.** Saltos de 1–2 m entre plataformas exigem ver onde se aterra — a lateral mostra sempre o chão, as bordas e o que está por cima/baixo.
4. **Ação enquadrada.** O look-ahead mete o alvo no ecrã antes do player lá chegar (essencial com alcance de 25 m) e o travamento em Z elimina uma dimensão inteira de falhanços de mira no touch.
