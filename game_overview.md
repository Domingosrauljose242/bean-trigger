# Bean Trigger — Visão Geral do Jogo (Game Overview)

> **Documento Oficial de Engenharia e Design**  
> *Versão:* 2.0 (Atualizado e reescrito de raiz a partir da análise direta do código-fonte)  
> *Motor:* **Godot Engine 4.6.1 (Renderer Mobile, Jolt Physics 3D)**  
> *Plataforma Alvo:* **Android** (otimizado para dispositivos de entrada a 60 FPS) e **PC (Windows/Linux)**

---

## 1. O Que É o Bean Trigger

**Bean Trigger** é um shooter de plataforma e ação tática 2.5D frenético com perspetiva lateral fixa. O projeto une a fluidez de plataformas, saltos duplos e tiroteios intensos inspirados em *Killer Bean Unleashed* com as decisões cirúrgicas de combate, bullet time, gestão de reféns e explosões em cadeia inspiradas em *Johnny Trigger*.

Visualmente, o jogo aposta numa estética **noir minimalista de silhuetas contrastantes**: personagens e cenários estruturados em formas puras escuras sob fundos coloridos vibrantes e iluminação atmosférica, priorizando legibilidade máxima e alta taxa de quadros (60 FPS) em dispositivos móveis.

### A Mecânica Central
> **Tiro com Mira 100% Manual por Arrasto (Zero Auto-Mira)**  
> A mira do jogador é orientada por gestos manuais: ao premir o botão de disparo e arrastar o dedo (ou apontar o rato no PC), define-se livremente a trajetória angular do projétil. Se o disparo for premido sem arrasto, o tiro segue na horizontal ou aproveita a memória de mira dos últimos 1,5 segundos. A habilidade e o ritmo do jogo nascem da velocidade de posicionamento, pontaria sob pressão extrema e antecipação de ameaças.

---

## 2. Esquema de Controlos e Input

O jogo suporta tanto ecrãs táteis (Android) como periféricos de PC (teclado e rato), com deteção automática de cliques fora da área de interface para impedir disparos acidentais.

### Tabela de Mapeamento

| Ação | PC (Teclado / Rato) | Mobile Touch (Ecrã Tátil) |
|---|---|---|
| **Mover (Esquerda / Direita)** | Teclas `A` / `D` ou Setas `<` / `>` | Botões virtuais `<` e `>` no canto inferior esquerdo |
| **Pular / Salto Duplo** | Tecla `W`, Seta Cima ou `Espaço` | Botão virtual `SALTO` |
| **Atirar (Rajada / Tiro Simples)** | `Botão Esquerdo do Rato (LMB)` segurado + mira no cursor, ou tecla `J` | Botão `TIRO` premido + arrasto vetorial para apontar |
| **Mira de Precisão (Sniper / Míssil)** | `LMB` segurado mira; soltar dispara | Segurar `TIRO` mira com zoom/linha; soltar botão dispara |
| **Especial (Pulso Elétrico)** | `Botão Direito do Rato (RMB)` ou tecla `Q` | Botão `ESPECIAL` (requer $\ge 50$ de barra) |
| **Ataque Rápido Corpo a Corpo (Melee)**| Tecla `V` | Botão `ATK` (com anel radial de recarga) |
| **Trocar de Arma** | `Roda do Rato (Scroll)`, teclas `1` a `6` ou `E` | Toque direto no círculo indicador da arma ativa |
| **Recarregar Pente (Manual)** | Tecla `R` | Botão `R` pequeno à esquerda do anel de arma |
| **Lançar Explosivo** | Tecla `G` ou `F` | Toque rápido no botão do explosivo (lançamento automático) |
| **Mirar Explosivo (Manual)** | Tecla `G`/`F` segurada | Arrastar botão do explosivo (bullet time com arco e disco de raio) |
| **Trocar Tipo de Explosivo** | Tecla `X` | Chip seletor `<>` (visível quando há múltiplos tipos) |
| **Interagir (Checkpoints / Cabines)** | Tecla `E` ou física `26` | Proximidade interativa com a cabine telefónica |
| **Menu de Pausa** | Tecla `Esc` | Botão `II` central superior |

### Particularidades do Toque e HUD Customizável
- **Modo de Edição Tátil (`touch_layout.cfg`):** O jogador pode carregar em `EDIT` no canto superior esquerdo para reposicionar livremente os 7 botões táteis no ecrã e gravar a disposição do aparelho. O botão `RST` restaura as posições padrão de fábrica.
- **Memória de Mira (`fire_aim_memory_time = 1.5s`):** Se o jogador estiver a atirar numa diagonal e soltar brevemente o botão para esquivar, o toque seguinte preserva a última inclinação memorizada.
- **Zona Morta e Delay:** Uma zona morta de 14 px evita desvios involuntários ao carregar no botão; um atraso de 0,08 s no primeiro disparo permite que o arrasto do dedo registe a direção antes do tiro sair.

---

## 3. O Jogador (Player)

O protagonista opera sob a física cinemática de `CharacterBody3D`, com movimento bloqueado estritamente no eixo $Z = 0$ (`locked_z = 0.0`).

### Atributos Base
- **Pontos de Vida:** `max_health = 200`.
- **Velocidade de Corrida:** `speed = 7.5 m/s`.
- **Salto e Gravidade:** `jump_velocity = 9.0 m/s`, `gravity = 20.0 m/s²`, suportando até 2 saltos consecutivos (`max_jumps = 2`).
- **Sem Dano de Queda:** Quedas de qualquer altura não causam dano físico.
- **Abismo Mortal (`kill_y = -10.0 m`):** Cair no vazio elimina a chance atual imediatamente.
- **Sistema de Chances (Vidas):** O jogador inicia com 3 chances (`max_chances = 3`). Ao morrer ou cair no abismo, renasce com 2,0 segundos de invulnerabilidade (`respawn_invulnerability = 2.0s`) no último chão firme seguro (`last_safe_pos`) ou na cabine de checkpoint ativada.
- **Checkpoints Telefónicos (`CheckpointBooth`):** Cabines amarelas distribuídas nas fases. Ao aproximar-se e interagir (`E`), a luz passa a verde e grava imediatamente posição, vida, arsenal e munições em `user://progress.cfg`.

### Ataque Corpo a Corpo (Melee)
- **Acionamento:** Tecla `V` no PC ou botão `ATK` no Android.
- **Estatísticas:** Alcance `1.6 m`, Dano `20`, Cooldown `3.0 s`, Knockback `6.0` na direção que o jogador encara.
- **Aplicação:** Permite repelir inimigos e detonar barris sem gastar munição. Possui arco visual cortante (0,08 s), feedback sonoro de lâmina (`swing`) e vibração tátil de 25 ms. Enquanto recarrega, o botão fica cinzento e o `CooldownRing` preenche o anel circular.

### Habilidade Especial: Pulso Elétrico
- **Acionamento:** Tecla `Q`, `RMB` ou botão `ESPECIAL`.
- **Custo e Recarga:** Custa 50 pontos de uma barra máxima de 100 (`special_max = 100`). A barra possui regeneração passiva de 1,0/s, mas enche primariamente ao abater inimigos (+25 por baixa base, ampliado pelo multiplicador de combo).
- **Efeitos do Domo Protetor:**
  - Expande-se em 0,4 s até um raio esférico de 3,5 metros (`pulse_radius = 3.5m`) e permanece ativo por 2,5 segundos (`pulse_duration = 2.5s`).
  - **Destruição de Balas:** Desintegra instantaneamente todas as balas inimigas (`enemy_bullet`) que tocam no campo.
  - **Desarme de Granadas:** Anula o perigo de explosivos inimigos em voo.
  - **Bloqueio de Sniper:** O raio laser da sniper inimiga é barrado no perímetro do domo.
  - **Atordoamento (Stun):** Inimigos atingidos pelo anel em expansão sofrem repulsão para fora e ficam paralisados por 1,0 segundo (`pulse_stun_time = 1.0s`).
  - **Imunidade a Explosões:** Enquanto o escudo estiver erguido (`is_shield_blocking`), o jogador fica imune a dano de barris, granadas, dinamites e detonações no cenário.
  - **Liberdade de Ação:** O jogador pode continuar a movimentar-se, disparar as suas próprias armas e arremessar explosivos normalmente de dentro do domo.

---

## 4. Arsenal de Armas e Balística

O arsenal é orientado a dados através da classe `WeaponData` (`resources/weapons/*.tres`). As armas utilizam um sistema duplo de carregador: **pente ativo** (`mag`) e **reserva de munição** (`ammo`). Quando o pente esgota, a recarga ocorre automaticamente (ou pode ser forçada com `R`). Se a reserva esgotar por completo, a arma é descartada do arsenal e o jogador regressa à pistola.

### Tabela Completa do Arsenal

| Arma | Pente / Reserva | Cooldown | Dano | Vel. Bala | Perfuração | Recarga | Comportamento Especial |
|---|---|---|---|---|---|---|---|
| **Pistol** | $\infty$ (Ilimitada) | 0.28 s | 10 | 26 m/s | 0 | — | Arma padrão (slot 0). Nunca é descartada. Disparo semi-automático ou contínuo. Knockback 1.0. |
| **SMG** | 30 / 90 | 0.07 s | 10 | 30 m/s | 0 | 1.1 s | Cadência altíssima para supressão rápida. Knockback 0.5. |
| **Magnum** | 6 / 18 | 0.45 s | 30 | 36 m/s | 1 alvo | 1.4 s | Tiro pesado com alto poder de parada. Atravessa o primeiro inimigo. Knockback 5.0. |
| **Sniper** | 5 / 10 | 1.00 s | 40 | 60 (Hitscan) | 2 alvos | 1.8 s | Mira manual ao segurar: câmara recua com zoom 2.0x e estende linha laser cortada na borda do ecrã. Dispara ao soltar ou ao esticar o arrasto ao limite. Knockback 8.0. |
| **Shotgun** | 4 / 12 | 0.90 s | 10 × 6 (60) | 22 m/s | 0 | 1.5 s | Dispara um leque simultâneo de 6 bagos (abertura 24°). Devastadora à queima-roupa. Knockback 7.0. |
| **Míssil** | 8 / 0 (Sem reserva) | 0.90 s | 80 (Área) | 40 m/s | 0 | 1.0 s | Mira manual como a sniper (zoom 1.8x, alcance 40 m, snap 6°). Dispara projétil explosivo de impacto (raio 3,0 m). Única arma capaz de danificar helicópteros de combate. Pickups entregam 4 mísseis direto ao pente. |
| **M134 Minigun (Titan)** | $\infty$ | 0.0167 s | 2 | 60 m/s | 0 | — | Exclusiva do traje robótico Titan. 3.600 tiros/min (60/s), seis canos rotativos, espalhamento de 4° e feixe contínuo que mostra a rajada. Substitui o arsenal temporariamente. |

### Física de Balas (`bullet.gd`)
- As balas do jogador pertencem ao grupo `player_bullet`.
- **RayCast Anti-Túnel:** Evita que balas rápidas atravessem paredes ou inimigos entre frames de física.
- **Colisão com Superfícies:** Balas convencionais que colidem com obstáculos sólidos desintegram-se, exceto se possuírem ricochetes disponíveis (`max_bounces`).
- **Reféns:** Qualquer projétil ou linha de hitscan que atinja um refém causa dano imediato e encerra a partida em derrota.
- **Bateria Tripla e Bunkers:** Balas causam dano ao casco estrutural do bunker (`trap_bunker`), produzindo faíscas e sons de impacto metálico.

---

## 5. Sistema de Explosivos e Reações em Cadeia

O manuseio de explosivos ocorre através da classe `ExplosiveData` (`resources/explosives/*.tres`) num compartimento tático independente das armas de fogo.

### Tabela de Explosivos

| Explosivo | Estoque Máx. | Cooldown | Pavio | Raio | Dano | Detonação Impacto | Fogo Amigo | Uso e Propósito |
|---|---|---|---|---|---|---|---|---|
| **Grenade** | 3 | 0.6 s | 1.5 s | 3.0 m | 30 | Sim | Sim | Arremesso rápido em arco ou manual com previsão da trajetória. Detona ao bater em inimigo/barril. |
| **Dynamite** | 2 | 1.0 s | 2.5 s | 4.5 m | 50 | Não | Sim | Explosão massiva de longo raio. Quica no solo e aguarda o pavio completo para estourar. |
| **Barril Explosivo** | — (Cenário) | — | 0.12 s | 3.5 m | 40 | Sim | Sim (Neutro) | Prop estático (1 HP). Ao levar tiro ou choque, pisca em branco e explode, desencadeando reações em cadeia. |

### Lançamento Rápido vs. Mira Manual com Trajetória
- **Toque Rápido:** Lança o explosivo automaticamente com velocidade e arco pré-definidos (`throw_speed = 9.0`, `throw_up = 6.0`).
- **Arrasto Manual:** Ao segurar e arrastar o botão do explosivo, o tempo desacelera para um **bullet time de 0.3x**. O ecrã projeta uma linha de parábola tracejada de 40 passos com a física real de gravidade, culminando no disco circular do raio de explosão no solo. Se o dedo retornar ao centro do botão, o lançamento é cancelado sem gastar munição.

### Motor de Explosões (`Explosion.detonate`)
1. **Fontes de Dano (`source`):**
   - `PLAYER` (0): Fere inimigos, barris e bunkers da Bateria Tripla. Poupa o jogador.
   - `ENEMY` (1): Fere o jogador e barris. Poupa outros inimigos e bunkers.
   - `NEUTRAL` (2): Fere todas as entidades indistintamente (barris, minas, helicópteros despenhados).
2. **Reféns Sempre Afetados:** Qualquer explosão cujo raio alcance um refém elimina-o na hora.
3. **Atenuação por Distância (Falloff):** O dano decresce linearmente de 100% no epicentro até 50% na periferia do raio:
   $$\text{Dano} = \max\left(1, \text{round}\left(\text{DanoBase} \times \left(1.0 - 0.5 \times \frac{\text{distância}}{\text{raio}}\right)\right)\right)$$
4. **Verificação de Linha de Visão:** Um teste de raycast impede que explosões atravessem paredes, blocos ou caixas de cobertura baixa. Se o alvo estiver protegido por cobertura sólida, não sofre dano.
5. **Proteção por Pulso Elétrico:** Caso o pulso do jogador esteja ativo no momento do impacto, a explosão é inteiramente neutralizada sem ferir o protagonista.

---

## 6. Power-Up: Traje Robótico Titan

O **Titan Suit** (`scripts/player/titan_suit.gd` e `titan_pickup.tscn`) é uma mecânica destrutiva em que o jogador se acopla temporariamente a um exoesqueleto robótico blindado gigante.

### Funcionamento do Traje
- **Coleta:** Adquirido ao passar pelo pickup do Titan no cenário (`titan_pickup.tscn`).
- **Blindagem Separada (`max_titan_health = 400`):** Todo e qualquer dano recebido pelo jogador durante o uso do traje é subtraído exclusivamente da vida do Titan. A vida biológica do jogador permanece intacta. A HUD superior exibe uma barra de vida ciano dedicada ao robô.
- **M134 Minigun Acoplada:** O Titan controla diretamente uma M134 de seis canos rotativos (dano 2, 60 tiros/s, 60 m/s e espalhamento de 4°). Os canos levam 0,8 s para ganhar velocidade; ao largar o gatilho, continuam a rodar durante 0,65 s. Uma barra **CALOR** enche durante o fogo contínuo; ao chegar ao limite, a arma bloqueia e só volta depois de arrefecer. O dano por segundo permanece abaixo da SMG; a vantagem do Titan continua a ser a blindagem e os mísseis. A troca de armas fica bloqueada enquanto o traje estiver ativo.
- **Salva de Mísseis no Botão de Explosivo:** Pressionar o comando de explosivo (G/F ou botão na HUD) dispara uma salva de mísseis balísticos pesados (`missile_count = 1` a cada 0,25 s, pente de 3 mísseis com recarga de 2,0 s; dano 55, raio 2,6 m, velocidade 40 m/s).
- **Destruição e Saída do Traje:** Quando a vida do Titan chega a zero:
  - O robô detona com uma massiva onda de choque visual de **knockback 14 num raio de 7 metros** (afasta todos os inimigos sem causar dano acidental ao jogador).
  - O jogador recebe **2,0 segundos de invulnerabilidade total** (`end_invulnerability = 2.0s`).
  - As armas anteriores e a vida biológica original são restauradas.
- **Queda no Abismo:** Cair no abismo descarta o traje robótico silenciosamente, retornando o jogador à plataforma segura.

---

## 7. Catálogo Completo de Inimigos e Inteligência Artificial

Os inimigos derivam da base `CharacterBody3D` (`scripts/enemy/enemy.gd` ou `enemy_sentinel.gd`), geridos por uma máquina de estados:
- **`IDLE`:** Em repouso ou em patrulha ligeira de ida e volta (`patrol_distance`). Ao avistar o jogador, transita para `ALERT`.
- **`ALERT`:** Permanece imóvel virado para o jogador com um sinal gráfico de exclamação amarela (`"!"`) por 0,45 s antes de abrir fogo.
- **`COMBAT`:** Move-se para manter a sua distância tática preferida (`preferred_range \pm range_tolerance`) e descarrega rajadas de tiros ou habilidades.
- **`SEARCH`:** Ao perder a linha de visão do jogador por tempo prolongado, caminha até ao último ponto visto com ponto de interrogação azul (`"?"`). Se não encontrar ninguém, regressa a `IDLE`.

Todos os inimigos sofrem **hit-stun de 0,18 s** e recuo quando atingidos por armas de alto impacto (`apply_knockback`), e entram em paralisia azul emissiva quando alcançados pelo Pulso Elétrico (`stun`). Ao cair abaixo de $Y = -10$, são expurgados do mundo sem trancar a vitória da fase.

### Tabela Exaustiva das 20 Variantes

| Inimigo | Arquivo Script | Vida | Estilo de Combate e Comportamento |
|---|---|---|---|
| **Gunner (Atirador)** | `enemy_gunner.gd` | 20 | Atirador de apoio fixo. Mantém distância e dispara rajadas ritmadas de 3 tiros (alcance 11 m). |
| **Rusher (Perseguidor)** | `enemy_rusher.gd` | 20 | Agressor veloz (velocidade 4.5 m/s). Encurta a distância para 2.5 m com tempo de reação relâmpago (0.25 s) e dispara em corrida. |
| **Sentinel (Sentinela)** | `enemy_sentinel.gd` | 40 | Guarda territorial autónomo. Não cai de bordas. Patrulha até uma distância limite do seu posto (`leash = 10m`) com rajadas de pistola ou escopeta. |
| **Grenadier (Granadeiro)** | `enemy_grenadier.gd` | 30 | Especialista em artilharia. Arremessa granadas em arco parabólico a cada 4 s (alcance 4–10 m), alternando com tiros de pistola. |
| **Sniper (Franco-Atirador)**| `enemy_sniper.gd` | 20 | Posicionado em ninhos altos. Dispara hitscan de 40 de dano a cada 3 s (alcance 27 m). Exibe uma linha laser vermelha telegrafada durante a janela de mira. |
| **Tactician (Tático de Elite)**| `enemy_tactician.gd` | 50 | IA avançada: esquiva-se de balas com saltos laterais, esconde-se atrás de coberturas, foge de granadas no solo, faz tiro preditivo e chama reforços de esquadrão. Entra em fúria a meia-vida. |
| **Ramrunner (Carneiro)** | `enemy_ramrunner.gd` | 40 | Realiza investidas diretas telegrafadas (windup de 0.72 s, dash a 12 m/s por 6.8 m com knockback 8.0 e dano de impacto). Interrompido por saltos ou pulso elétrico. |
| **Detonator (Kamikaze)** | `enemy_detonator.gd` | 40 | Desprovido de arma de fogo. Corre desesperadamente contra o jogador, acende um pavio de 0.85 s aos 2.2 m e explode como detonação NEUTRA (raio 2.7 m, dano 30). |
| **Bomber (Dinamiteiro)** | `enemy_bomber.gd` | 20 | Corre segurando uma dinamite acesa com raio visível no solo. Salta muros baixos. Ao morrer, deixa cair o explosivo que detona após 0.1 s. Alta chance de drop de dinamite. |
| **Showman (Fanfarrão)** | `enemy_showman.gd` | 30 | Artista de leque. Projeta linhas de telegraph de 0.75 s e descarrega uma salva ornamental de 5 balas em leque de 54° (uma a cada 0.13 s). Cancela se perder visão. |
| **Carrier (Portador)** | `enemy_carrier.gd` | 30 | Figura-chave no Nível 11. Sem armas, carrega uma caixa militar luminosa e foge do jogador a 6.2 m/s. Salta coberturas e salta sobre o jogador se encurralado na parede. Ao morrer, entrega garantidamente o pickup de Míssil. |
| **Medic (Enfermeiro)** | `enemy_medic.gd` | 20 | Inimigo covarde identificado por uma cruz verde sobre a cabeça. Foge para manter distância segura e dispara tiros isolados. Ao ser eliminado, dropa sempre kit médico de vida. |
| **Warden (Guardião)** | `enemy_warden.gd` | 50 | Mini-chefe do Nível 4. Sentinela blindada perigosa a curta distância. Emite aviso vermelho `"!!"` e dispara dois estampidos seguidos de escopeta com 5 balas cada. |
| **Brute (Bruto Blindado)** | `enemy_brute.gd` | 60 | Tanque com alta resistência a knockback (0.35). Dispara rajadas de 3 tiros em leque após aviso sonoro. Abaixo de 50% de vida, entra em fúria: acelera, encurta descanso e dispara leques de 5 tiros. |
| **Minigunner (Metralhadora Pesada)**| `enemy_minigun.gd`| 55 | Fixo no terreno com resistência a empurrão de 0.5. Aquece o cano com linha laranja telegrafada (0.8 s) e solta uma torrente de 1.6 s de tiros contínuos que rastreiam o jogador a 80°/s. |
| **Missileer (Lança-Mísseis)**| `enemy_missileer.gd` | 45 | Mantém distância e dispara foguetes retos de alta velocidade que detonam por impacto. A curta distância (< 5 m), o tempo de recarga cai e a explosão fica mais potente. |
| **Flamethrower (Lança-Chamas)**| `enemy_flamethrower.gd`| 50 | Inimigo de média distância. Acende chama-piloto (0.4 s) e projeta um jato cónico de fogo por 1.5 s (dano periódico por tick e detonação de barris). O pulso elétrico bloqueia o fogo. |
| **AK Soldier (Fuzileiro AK)**| `enemy_ak.gd` | 35 | Soldado móvel com recuo dinâmico. Dispara rajadas de 5 a 8 tiros enquanto avança ou recua. Conforme a rajada progride, o recuo da arma aumenta o espalhamento dos tiros. |
| **Titan Robot (Chefe Robô)**| `enemy_titan.gd` | 180 | Robô de 3.6 m de altura. Alterna entre rajadas densas de minigun e salvas duplas de mísseis com telegraph de luz nos ombros. Resistente a knockback. |
| **Heli Dropper (Helicóptero)**| `heli_dropper.gd` | 3 Acertos | Aeronaves de combate do Nível 11. Patrulham o espaço aéreo e largam vagas de paraquedistas. Na fase final, descem para combater com metralhadoras e mísseis. Destruídos exclusivamente por 3 impactos de Míssil, despenhando-se com explosão massiva (raio 5 m, dano 70). |

---

## 8. Sistemas Centrais de Jogo e Regras de Vitória

### O Sistema de Reféns (`scripts/hostage/hostage.gd`)
- Modelado como um corpo estático neutro (`StaticBody3D`, grupo `hostage`) com silhueta amarrada.
- **Fogo Amigo Proibido:** O refém é vulnerável a balas do jogador, ricochetes, perfurações de sniper e ondas de choque de qualquer explosão.
- **Condição de Derrota:** Sofrer qualquer ponto de dano resulta em falha imediata da missão com a mensagem `"Refém atingido!"`.
- **Condição de Vitória:** Concluir a fase eliminando os inimigos com todos os reféns intactos exibe o anúncio especial `"Vitória! Refém salvo!"`.

### Combo de Adrenalina e Fúria Inimiga (`game_manager.gd`)
- **Combo xN:** Eliminações efetuadas num intervalo inferior a 2,5 segundos encadeiam-se (`COMBO x2`, `COMBO x3`, etc.), concedendo bónus progressivo de energia especial (`+10 × combo_count`) e congelamentos temporais cinematográficos de impacto (`hit_stop`).
- **Fúria dos Sobreviventes:** Sempre que um inimigo do nível tomba, o `GameManager` notifica os sobreviventes, reduzindo o seu tempo de recarga entre disparos em 10% (`fire_cooldown = max(fire_cooldown * 0.9, 0.5)`). Menos inimigos em campo traduzem-se em atiradores muito mais agressivos.

### Porta de Saída (`ExitDoor`) e Chefes Finais
- **ExitDoor (`kit_exit_door.tscn`):** Estrutura de portal com vigas e sinalizador luminoso. Permanece trancada e vermelha enquanto houver ameaças ativas. Se o jogador tocar na porta trancada, o jogo emite um aviso tátil (vibração de 30 ms). Ao abater o último inimigo, a luz passa a verde e a passagem é liberada.
- **Chefe Final Vivo (`_final_boss_alive`):** Em fases onde há um chefe cadastrado no grupo `final_boss` (como o bunker da Bateria Tripla no Nível 8 ou os Helicópteros no Nível 11), a derrota dos soldados comuns não encerra a fase; a vitória só é concedida após a destruição do chefe principal.

---

## 9. Armadilhas Ambientais e Kit Modular de Level Design

A montagem dos níveis assenta numa biblioteca modular grey-box no diretório `scenes/kit/` e no catálogo central `kit_catalog.tscn`:

### Componentes de Estrutura
- **Blocos e Plataformas (`kit_block`, `kit_platform`, `kit_roof`, `kit_wall`):** Geometria com colisão 3D precisa para piso, tetos e paredes.
- **Cobertura Baixa (`kit_cover`):** Muros à altura da cintura que absorvem tiros horizontais e mísseis retos. Granadas arremessadas em arco conseguem ultrapassar a barreira.

### Armadilhas Interativas
- **Espetos Retráteis (`kit_trap_spikes.tscn`):** Lâminas que emergem periodicamente do solo.
- **Labareda Contínua (`kit_trap_flame.tscn`):** Colunas de fogo intermitentes que aplicam dano contínuo.
- **Feixe Laser (`kit_trap_laser.tscn`):** Barreiras óticas que cortam passagens críticas.
- **Mina de Proximidade (`kit_trap_mine.tscn`):** Detetora de pressão para jogador e inimigos; pisca 0,45 s e detona com explosão NEUTRA.
- **Fio de Detonação (Tripwire, `kit_trap_tripwire_barrels.tscn`):** Fio laser esticado ligado a barris explosivos. Cruzar o fio ativa imediatamente a reação em cadeia dos barris.

### Bateria Tripla: Bunker de Lançamento Triplo (`trap_launcher.gd`)
Um bunker blindado composto por 3 canos independentes que atua como obstáculo tático avançado ou chefe de fase:
1. **Ciclo de Ataque Tríplice:**
   - **Flechas:** Salva de 5 flechas em leque (7° entre si, 15 de dano) que varrem a linha de visada e cravam nas paredes.
   - **Granadas:** 3 arcos balísticos que atingem faixas demarcadas no solo com 35 de dano, deixando bolsas de ar seguras entre elas.
   - **Míssil:** 1 míssil potente de 60 de dano que percorre a linha travada.
2. **Aviso e Travamento:** A mira laser acompanha o jogador e trava nos últimos 0,4 s (linha muda de laranja para vermelho fixo).
3. **Janela de Sobreaquecimento:** Após o ciclo, o bunker entra em repouso por 2,6 s com luzes azuis radiantes.
4. **Casco Destrutível (`trap_bunker_hull.gd`):** Possui 600 HP com barra de vida sobre o topo. Fora do sobreaquecimento, a carcaça reflete quase todo o impacto (absorve apenas 10% de dano). Durante o sobreaquecimento de luzes azuis, recebe 100% de todo o dano infligido. Destruído, converte-se em escombros metálicos baixos.

---

## 10. Catálogo e Progressão de Níveis

A progressão de fases é gerida pelo autoload `GameFlow` (`scripts/ui/game_flow.gd`). A tabela abaixo reflete as 13 fases integradas:

| N.º | ID | Nome da Fase | Zonas | Inimigos | Reféns | Foco de Design e Proposta |
|---|---|---|---|---|---|---|
| **0** | `test` | **Teste** | 1 | 1 | 0 | Arena de calibragem: combate direto contra lançador de mísseis. |
| **1** | `level_1` | **Primeiro Contacto** | 3 | 6 | 0 | Introdução às mecânicas de movimento, mira manual por arrasto e saída pela porta trancada. |
| **2** | `level_2` | **Abismo** | 5 | 7 | 0 | Plataformas sobre o abismo sem fundo, uso de barris explosivos e introdução ao mini-chefe Brute. |
| **3** | `level_3` | **Explosivos** | 4 | 12 | 0 | Desníveis verticais acentuados, uso intensivo de granadas e reações em cadeia de barris. |
| **4** | `level_rooftops`| **Telhados** | 4 | 13 | 0 | Combate urbano em telhados com grande variedade de arquétipos e introdução ao mini-chefe Warden. |
| **5** | `level_5` | **Protocolo de Choque**| 4 | 10 | 0 | Ninho de snipers e atiradores coordenados; exige uso cirúrgico do Pulso Elétrico. |
| **6** | `level_6` | **Combate Próximo** | 4 | 8 | 0 | Corredores estreitos, ênfase no golpe corpo a corpo (Melee), knockback e pacotes múltiplos de itens (`PackPickup`). |
| **7** | `level_7` | **Alturas Mortais** | 4 | 8 | 0 | Torres elevadas, snipers cruzados e exigência de domínio do salto duplo entre plataformas curtas. |
| **8** | `level_8` | **Terreno Armadilhado** | 4 | 9 | 1 | Percurso repleto de espetos, lasers e fogo; salvamento obrigatório de refém e confronto final contra a Bateria Tripla como chefe. |
| **9** | `level_9` | **Território Inimigo** | 4 | 14 | 0 | Desafio tático contra esquadrões pesados (Tacticians, Minigunners e Flamethrowers). |
| **10**| `level_10` | **Reação em Cadeia** | 4 | 14 | 0 | Cenário denso em barris de combustível, kamikazes Detonators e Bombers. |
| **11**| `level_11` | **A Execução** | 1 | 32 | 0 | **Batalha de Horda e Helicópteros:** Dois helicópteros lançam 25 inimigos em 3 escalões de dificuldade. Ao finalizá-los, surgem 5 inimigos de elite (com 2 portadores de mísseis) e os 2 helicópteros baixam à arena para combate antiaéreo direto. |
| **12**| `level_brutal`| **Complexo Brutal** | 6 | 30 | 1 | A prova mestra do jogo: 30 inimigos combinando todas as variantes em 6 zonas (Start, Bridge, Gauntlet, Prison com refém, Vertical e Final). |

---

## 11. Otimização Mobile, Áudio e Game Feel

Para garantir execução estável a 60 FPS no hardware de referência (Samsung Galaxy A10, 2 GB RAM, Android 11), a infraestrutura técnica integra salvaguardas rigorosas:

### Qualidade Adaptativa Automática (`game_manager.gd`)
- **Tier 0 (PC / Emulador):** Resolução 3D a 100%, sombras direcionais completas ativadas e emissão integral de partículas.
- **Tier 1 (Padrão no Android):** Resolução 3D a 70% com escala bilinear, sombras direcionais desligadas e partículas reduzidas a 50% (`Fx.low_quality = true`).
- **Tier 2 (Fallback de Emergência):** Se a média de quadros cair abaixo de 50 FPS durante uma janela de 4 segundos, o motor desce ao Tier 2: resolução 3D a 55% e partículas reduzidas a 25% (`Fx.tiny = true`). O nível apenas decresce, impedindo oscilações visuais incómodas.

### Rotina de Pré-Aquecimento (`warmup.gd`)
Ao iniciar a sessão de jogo, uma cortina preta de 0,35 s instancia em background modelos de projéteis, pickups e compila os sintetizadores de áudio. Isto elimina por completo o clássico micro-congelamento (stuttering) no primeiro tiro efetuado pelo utilizador no telemóvel.

### Síntese Procedural de Áudio (`fx.gd`)
Todos os 10 efeitos sonoros do projeto são sintetizados matematicamente em tempo real via código a 22.050 Hz, dispensando arquivos externos pesados de áudio:
- `shot` (tiro comum), `heavy` (tiro pesado/magnum), `special` (pulso elétrico), `hit` (impacto em carne/parede), `death` (morte de inimigo), `hurt` (dano sofrido), `pickup` (coleta de item), `boom` (detonação de explosão), `reload` (encaixe de pente) e `swing` (corte corpo a corpo).

### Motor Háptico / Vibração
Feedback tátil configurável através de `GameFlow.haptic(ms)` com interrutor nas Opções:
- **Melee a acertar:** 25 ms
- **Dano sofrido:** 40 ms
- **Salvar Checkpoint:** 40 ms
- **Pulso Elétrico ativado:** 50 ms
- **Explosão nas proximidades:** 80 ms
- **Vitória de Fase:** 80 ms
- **Morte do Jogador:** 100 ms
- **Derrota / Falha de Missão:** 120 ms

---

## 12. Arquitetura Técnica e Convenções de Código

### Estrutura de Diretórios
```
bean-trigger/
├── addons/godot_mcp/       # Plugin Godot MCP Bridge para automação e testes
├── resources/
│   ├── explosives/         # Definições Resource de granadas, dinamite e barril
│   ├── titan/              # Configurações do traje robótico Titan
│   └── weapons/            # Definições Resource das armas e ícones SVG
├── scenes/
│   ├── bullet/             # Cenas de projéteis
│   ├── enemy/              # Cena base e variantes de inimigos
│   ├── hostage/            # Cena do refém
│   ├── kit/                # Componentes modulares (flow, structure, traps)
│   ├── levels/             # Níveis jogáveis (level01 a level11, brutal, test)
│   ├── pickups/            # Itens coletáveis de vida, munição, armas e packs
│   ├── player/             # Jogador, traje Titan e mísseis
│   ├── props/              # Barris explosivos e elementos interativos
│   ├── ui/                 # HUDs, menus, controlos táteis e barras
│   └── weapons/            # Granadas e mísseis balísticos
├── scripts/                # Scripts GDScript correspondentes às cenas
└── project.godot           # Configurações globais do projeto
```

### Convenções de Engenharia
1. **Dados em Recursos:** Todas as armas (`WeaponData`), explosivos (`ExplosiveData`) e trajes (`TitanConfig`) são armazenados em ficheiros `.tres` desacoplados, nunca com valores fixos em código rígido.
2. **Separação por Sinais:** Nós de jogabilidade emitem sinais (`health_changed`, `weapon_changed`, `combo_changed`) para comunicar com a HUD e o `GameManager`, assegurando baixo acoplamento.
3. **Física Segura no Tempo:** Projéteis e físicas que devem reagir a desacelerações obedecem à escala global `Engine.time_scale`, enquanto timers de interface e de áudio consultam o delta de tempo real ou ativam `ignore_time_scale`.
4. **Instanciação Prévia:** Qualquer projétil ou efeito gerado em tempo de execução tem as suas variáveis de orientação e dano configuradas **antes** da inserção na árvore de cena (`add_child`).
