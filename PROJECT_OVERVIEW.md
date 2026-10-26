# Bean Trigger — Overview do Projeto

> Reescrito de raiz em 2026-10-12 a partir da leitura direta do código. Sem secção de "pacotes"
> antigos: o que está aqui é o estado atual. Valores = omissos no código salvo indicação.

## O que é

Jogo de ação 2.5D para Android, feito em **Godot 4.6.1 (GDScript, renderer Mobile)**.
Referências: **Killer Bean Unleashed** (shooter de plataforma, salto duplo, armas com
munição) + **Johnny Trigger** (pulso elétrico, explosivos, reféns). Estética noir:
silhuetas simples sobre fundos coloridos.

**Mecânica principal (1 frase):** tiro 100 % manual por arrasto.

**Formato técnico:** nós 3D reais (`Node3D`, `CharacterBody3D`), câmara lateral, eixo Z
travado (`locked_z = 0.0`). Sem auto-mira no player: a direção do tiro vem do arrasto no
botão TIRO, da última direção memorizada (1,5 s) ou da horizontal. Inimigos mantêm mira
assistida (IA). Física: Jolt Physics.

**Mecânicas trancadas** (não adicionar nem mudar; ver `GAME_DESIGN.md`): mira manual,
5 armas, pulso elétrico, explosivos com mira, refém = derrota, knockback, combo/fúria,
pente+recarga, golpe corpo a corpo, abismo = morte.

## Estado dos testes

- Core testado em Android pelo autor (Galaxy A10, Android 11, 2 GB RAM): **0 erros**.
  ~45 fps → qualidade adaptativa (níveis q1/q2, ver "Performance").
- Deploy direto no telemóvel via `adb` + remote deploy do editor (sem export manual).
- Ponte MCP com o editor funcional (`godot_mcp_call.py`, ver "Workflow dev").
- Lote novo aprovado no A10 pelo autor (magazines/recarga, combo/fúria, controlos de PC,
  catálogo KIT, botão ATK + anel, pulso vs explosões): tudo OK.
- Se algo não se comportar como descrito, conferir o painel Output do Godot.

## Controlos

| Ação | PC (teclado/rato) | Touch |
|---|---|---|
| Mover | A/D ou setas | botões `<` e `>` |
| Pular (duplo) | W, seta cima ou espaço | botão `SALTO` |
| Atirar | **LMB segurado + mira no cursor**, ou tecla **J** (o clique só dispara se começar fora da UI) | botão `TIRO` + arrasto (sem arrasto = horizontal/memória; sniper dispara sempre ao soltar) |
| Especial (pulso, um toque) | tecla **Q** ou botão direito do rato | botão `ESPECIAL` |
| Trocar de arma | **scroll**, teclas **1–5** ou **E** | tocar no círculo da arma |
| Recarregar | tecla **R** | botão `R` pequeno à esquerda do círculo da arma |
| Ataque rápido (dano 2, alcance 1,6 m, recarga 3 s) | tecla **V** | botão `ATK` pequeno à esquerda do SALTO (cinzento + anel a recarregar) |
| Lançar explosivo | tecla **G** ou **F** | botão do explosivo: toque rápido = automático; arrastar = mira manual (voltar ao centro cancela) |
| Trocar de explosivo | tecla **X** | chip `<>` ao lado do botão (só com 2+ tipos) |

Ações no `project.godot`: `move_left` (A/seta), `move_right` (D/seta), `jump`
(W/seta/espaço), `shoot` (J). Por código (`_ensure_actions`): `special` (botão
direito/Q), `grenade` (G/F), `next_explosive` (X), `next_weapon` (E), `reload` (R),
`melee` (V). Scroll e teclas 1–5 tratados no `_input` do player.
`emulate_touch_from_mouse = true`, `emulate_mouse_from_touch = false`.

## Player (`scripts/player/player.gd`, `scenes/player/player.tscn`)

Exports: `speed = 7.5`, `jump_velocity = 9.0`, `max_jumps = 2`, `gravity = 20.0`,
`locked_z = 0.0`, `kill_y = -10.0` (abismo = morte direta via `take_damage`), 
`max_health = 5`. Grupos de exports: Corpo a corpo (`melee_range = 1.6`,
`melee_damage = 2`, `melee_cooldown = 3.0`, `melee_knockback = 6.0`, ...),
Explosivos (`default_explosive` vazio = `grenade.tres`, `starting_extra_explosives`,
`explosive_aim_time_scale = 0.3`), Armas (`default_weapon` vazio = `pistol.tres`,
`starting_extra_weapons`), Especial Pulso Elétrico (`special_max = 100`,
`special_cost = 50`, `special_regen_per_second = 1.0`, `pulse_radius = 3.5`,
`pulse_expand_time = 0.4`, `pulse_duration = 2.5`, `pulse_stun_time = 1.0`,
`bullet_time_transition_speed = 6.0`), Mira manual do tiro (`fire_first_shot_delay = 0.08`,
`fire_aim_memory_time = 1.5`).

- **Tiro normal:** segurar dispara em rajada (`fire_cooldown`); toque novo espera 0,08 s;
  toque curto dispara 1× ao soltar. Direção: arrasto > memória (renova 1,5 s) > horizontal.
- **Sniper (`manual_aim`):** segura = mira (câmara + linha), soltar = hitscan (sem arrasto
  vai na horizontal) ou automática ao puxar até ao limite do arrasto (1× por dedo, só com
  cooldown pronto). Raycast do `Muzzle` até `aim_range` cortado no ecrã
   (`AimMath.scope_end`); atravessa inimigos/barris até `pierces`; para em paredes e no
  refém; traçador 0,09 s (forte até ao 1.º alvo, fraco depois). A linha nunca some: mira
estável, **flash branco + tremor que estabiliza (0,45 s) no disparo**, esmaecida em cooldown.
- **Shotgun:** `pellets` projéteis em leque `spread_deg`; gasta 1 do pente por disparo.
- **Pente/reserva:** `mag` (o que dispara) + `ammo` (reserva, teto `max_ammo`); pistola
  ilimitada (`-1`, sem recarga). Pente a zero com reserva = recarga automática
  (`reload_time`); sem reserva a arma sai e volta a pistola. `R` força; trocar de arma ou
  morrer cancela. HUD mostra `pente/reserva`, `...` a recarregar, `INF` na pistola.
- **Melee (`request_melee`, V/ATK):** arco à frente (`facing`), grupos `enemy`+`explosive`
  (não mortos, `|dx| <= 1.6`, `|dy| <= 1.5`): dano 2 + knockback `(facing, 0.35)` força 6 +
  faísca; arco branco 0,08 s; som `swing`.
- **Explosivos:** arsenal separado, índice 0 = padrão (nunca sai). Automático
  (`dir*throw_speed + velocity.x*0.5`, `throw_up`) ou manual (velocidade do arrasto).
  Mira manual = bullet time 0,3x. Tipos não-padrão esgotados saem do arsenal.
- **Vida:** `take_damage` (som+tremor, morte emite `died`); `heal` devolve `false` se
  cheia/morto (o item não é gasto). Sem dano de queda, por decisão.

Sinais do player: `health_changed(current, max)`, `special_changed(current, max)`,
`weapon_changed(weapon, mag, reserve, reloading)`,
`explosives_changed(data, count, max_count, types)`, `died`.

## Armas (`scripts/weapons/weapon_data.gd` + `resources/weapons/*.tres`)

`WeaponData`: `display_name`, `icon`, `max_ammo` (= teto da **reserva**; `< 0` =
ilimitada), `fire_cooldown`, `damage`, `bullet_speed`, `pierces`, `pellets` (1),
`spread_deg` (0), `knockback_force` (0), `mag_size` (-1 = sem pente),
`reload_time` (1,2), `manual_aim` (false), `aim_range` (25), `aim_snap_deg` (8),
`scope_look_ahead` (4), `scope_zoom` (1,3; a sniper usa 2,0). `is_unlimited()`.

| Arma | Pente / Reserva | Cooldown | Dano (KB) | Vel. bala | Atravessa | Notas |
|---|---|---|---|---|---|---|
| Pistol | — (ilimitada) | 0.28 s | 1 (KB 1) | 26 | 0 | padrão, índice 0, nunca sai |
| SMG | 30 / 90 | 0.07 s | 1 (KB 0.5) | 30 | 0 | recarga 1.1 s |
| Magnum | 6 / 18 | 0.45 s | 3 (KB 5) | 36 | 1 | recarga 1.4 s |
| Sniper | 5 / 10 | 1.0 s | 4 (KB 8) | 60 (hitscan, não usa) | 2 | manual ao soltar, recarga 1.8 s |
| Shotgun | 4 / 12 | 0.9 s | 1 × 6 (KB 7) | 22 | 0 | leque 24°, recarga 1.5 s |

Ícones: `resources/weapons/icons/*.svg` (pistol, smg, magnum, sniper, shotgun).
`weapon_pickup.tscn` (`weapon_pickup.gd`, `weapon` export) + 4 cenas pré-configuradas
em `scenes/pickups/` (`smg/magnum/shotgun/sniper_pickup.tscn`).

## Balas

- `bullet.gd` (`Area3D`, `bullet.tscn` esfera r0.1): `bullet_speed/damage/knockback/
  max_bounces/max_pierces`, `lifetime = 3.0`, grupo `player_bullet`. RayCast anti-túnel;
  refém = dano e some; parede = quica (se `bounces_left`) senão some; inimigo/barril =
  dano + knockback + faísca, atravessa até `pierces`.

## Inimigos (`scripts/enemy/enemy.gd`, `scenes/enemy/`)

`CharacterBody3D`, grupo `enemy`. IA por estados:
- **IDLE:** parado (ou patrulha `patrol_distance` a meio gás). Vê o player → ALERT.
- **ALERT:** parado 0,45 s virado para o player (`!` amarelo). → COMBAT.
- **COMBAT:** mantém `preferred_range ± tolerance`; atira em rajadas se vê e está no
  `attack_range`; granadeiro atira granadas no intervalo configurado.
- **SEARCH:** vai à última posição vista (`?` azul); chega → IDLE.

Levar tiro alerta mesmo fora da visão. Knockback com hit-stun 0,18 s
(`apply_knockback`: empurra + pop-up + congela). `stun()` do pulso: para, azul com
emissão, cancela rajada, acorda com cooldown de reação. Cair abaixo de `kill_y = -10`
elimina em silêncio (conta para limpar o nível, sem recompensa). Ao morrer: partículas,
som, tremor, hit-stop 0,05 s, `+special_reward` de especial, drop possível (diferido).

Exports base: `max_health = 3`, `vision_range = 10`, `attack_range = 9`,
`preferred_range = 6`, `range_tolerance = 1.5`, `move_speed = 2.5`, `patrol_distance = 0`,
`reaction_time = 0.45`, `fire_cooldown = 1.5`, `burst_count = 1`, `burst_interval = 0.18`,
`lose_sight_time = 2.0`, `special_reward = 25`, `bullet_damage = 1`, `bullet_speed = 17`,
`hitscan = false`, `hitscan_pierces = 0`, `aim_warn_time = 0.8`, granada `0 / 4–10 m`,
`drop_chance = 0.35` (vida + munição), `aim_at_player`, `aim_max_angle = 35`, `tint`.

Feedback visual: flash vermelho 0,15 s; barra de vida (só após dano; verde→amarelo→
vermelho); `"!"/"?"` (`Label3D`, na cabeça); telegraph vermelho da sniper só na janela
de perigo (`cooldown <= aim_warn_time` ou rajada em curso).

**Variantes** (herdam `enemy.tscn`; só a sniper é hitscan; tactician, ramrunner, detonator,
bomber e showman têm script próprio):

| Variante | Comportamento | Vida | Cor |
|---|---|---|---|
| gunner (Atirador) | parado, rajada de 3, alcance 11 | 2 | vermelho escuro |
| rusher (Perseguidor) | rápido (4.5), cola a 2,5 m, reação 0.25 | 2 | azul escuro |
| sentinel (Sentinela) | patrulha 4 m, rajada de 2 | 4 | verde escuro |
| grenadier (Granadeiro) | granada a cada 4 s (4–10 m) + tiro fraco | 3 | laranja escuro |
| sniper | ninho, hitscan dano 4 pierce 2 a cada 3 s, alcance 27 | 2 | roxo escuro |
| tactician (Tático, elite, `enemy_tactician.gd`) | strafe com saltos, cobertura com espreita, desvia de balas, foge de granadas, mira com antecipação, fúria a meia-vida, chama o esquadrão; rajada de 4 + granadas | 5 | teal escuro |
| ramrunner (Carneiro, `enemy_ramrunner.gd`) | pressão com tiro simples + investida telegrafada (windup 0.72 s, dash 12 m/s × 6.8 m, dano 1 + KB 8); salto/esquiva lateral e pulso interrompem | 4 | vermelho-tijolo |
| detonator (Detonador, `enemy_detonator.gd`) | **sem arma** (cooldown 99): corre ao player, arma pavio de 0.85 s a 2.2 m e explode NEUTRAL (raio 2.7, dano 3, fere todos); knockback muda ONDE explode; pulso pausa o pavio; abismo não explode | 4 | laranja vivo |
| bomber (Dinamiteiro, `enemy_bomber.gd`) | corre com dinamite, acende pavio de 1.1 s a 2.6 m (pisca + mostra o raio) e rebenta; morte explode NEUTRAL após 0.1 s; salta muros; dropa dynamite (chance alta) | 2 | laranja queimado |
| showman (Fanfarrão, `enemy_showman.gd`) | anuncia salva em leque de 5 balas (54°, 1 a cada 0.13 s) com linhas de aviso 0.75 s; cancela se perder a visão | 3 | laranja claro |

`enemy_bullet.gd` (`Area3D`, grupo `enemy_bullet`): `bullet_speed = 17`, `damage = 1`
(definidos pelo inimigo), `lifetime = 3.0`. **Para em `StaticBody3D`** (raycast +
reserva) e **detona barris** (a explosão `NEUTRAL` pode apanhar o próprio atirador).

## Explosivos (`scripts/explosives/`, `grenade.gd`, `barrel.tscn`)

`ExplosiveData`: `display_name`, `icon` (ainda não usado na HUD), `color`,
`projectile_scene` (vazio = `grenade.tscn`); quantidade (`max_count`, `start_count`,
`pickup_amount`, `cooldown`); arremesso (`throw_speed/throw_up`, `min/max_aim_speed`,
`gravity_scale`); explosão (`fuse_time`, `blast_radius`, `blast_damage`,
`impact_detonate`, `friendly_fire`).

| Explosivo | Máx. | Cooldown | Auto | Mira | Pavio | Raio | Dano | Impacto | Fogo amigo |
|---|---|---|---|---|---|---|---|---|---|
| Grenade | 3 | 0,6 s | 12 / 8 | 6.5–19 | 1,5 s | 3 | 3 | sim | sim |
| Dynamite | 2 | 1,0 s | 9 / 6 | 5–16 | 2,5 s | 4,5 | 5 | não | sim |
| Barrel (`barrel.tres`, não se atira) | — | — | — | — | — | 3,5 | 4 | sim | sim |

`grenade.gd` (`RigidBody3D`): lê `data` no `_ready` (sem `data` = granadeiro, usa
exports); ignora colisão com o lançador; detona por pavio ou impacto conforme o tipo.
**Barril** (`explosive_barrel.gd`): lê raio/dano do `barrel.tres`; `health = 1`,
`chain_delay = 0.12`; **pisca em branco** antes de explodir (cadeia visível).

`Explosion.detonate(tree, pos, radius, damage, source, ignore = [])`: fonte `PLAYER` 0
(inimigos+barris), `ENEMY` 1 (player+barris), `NEUTRAL` 2 (todos). **Reféns entram
sempre. Linha de visão**: tapado = sem dano (quem explode exclui-se via `ignore`).
Queda 100 % (centro) → 50 % (borda), mínimo 1. **Pulso ativo imuniza o player.**

Botão do explosivo (`explosive_hud.gd`, criado por código, `anchor = (0.745, 0.62)`):
toque = automático; arrasto = mira com bullet time 0,3x, trajetória (40 passos) e disco
do raio; magnetismo 14°; voltar ao centro cancela. Chip `<>` troca o tipo (2+ tipos).

## Refém (`scripts/hostage/`, `scenes/hostage/hostage.tscn`)

`StaticBody3D` branco parado, grupo `hostage`. Qualquer dano (bala, sniper, explosão)
mata → `died` → derrota imediata ("Refém atingido!"). Balas e linhas param nele.
Matar tudo com ele vivo = "Vitória! Refém salvo!". Limites v1: não se mexe; fogo
inimigo ignora-o.

## Especial: pulso elétrico (`scripts/player/electric_pulse.gd`)

Um toque com barra ≥ 50 abre um **domo** à volta do player: expande em 0,4 s, bloqueia
2,5 s, desvanece em 0,35 s (tempo real). Apaga balas inimigas no raio, desarma granadas
inimigas que entram (as tuas saem à vontade), trava o hitscan da sniper no domo, atordoa
1 s quem o anel alcança (com empurrão para fora) e imuniza contra explosões. Não trava o
tiro nem usa bullet time. Barra 100, regen 1,0/s + kills.

## HUD e touch

- `hud.tscn` (`hud.gd`): barra/número de vida, contador de inimigos, painel de fim
  (derrota/vitória/refém) com reiniciar (repõe `time_scale`/`physics_ticks`), label
  `COMBO xN` (criada por código, fade 1,5 s).
- `touch_controls.tscn` (8 botões, posicionados por código em `_layout()`; arrastar no
  editor não fixa nada): setas, SALTO, TIRO (1.25×), ESPECIAL, R (0.7×, recarga),
  ATK (0.7×, melee + `CooldownRing` com anel + botão cinzento a recarregar) e
  pausa "II" (0.7×, topo-centro, abre `PauseLayer.open_pause()`; fixa, fora do
  modo de edição).
  `claims_point()` diz se um clique PC começou na UI (para o LMB não disparar junto).
  **Modo de edição no telemóvel:** botão `EDIT` (canto superior esquerdo) liga o arrasto
  dos 7 botões com o dedo; `RST` ao lado repõe as omissas. Grava em
  `user://touch_layout.cfg` (por aparelho). Os botões são visuais com toque tratado à mão
  (`Button` não recebe toque no Android). Círculo da arma e botão do explosivo fixos.
- `weapon_hud.tscn`: círculo toável (troca de arma) com anel do pente + barra do especial.
- `fire_aim_hud.gd` (criado por código): reivindica o dedo do TIRO; direção do arrasto
  (zona morta 14 px, arma aos 20 px); preview tracejado (60 pontos) ou linha sólida da
  sniper; magnetismo 10°/20 m (sniper: `aim_snap_deg`/`aim_range`); memória curta da
  direção. No PC mostra o preview da mira de cursor (J/LMB + rato).
- Label de FPS em builds debug (`60 fps [qN]`); qualidade adaptativa só no Android.

## Câmara (`scripts/player/camera_follow.gd`)

Segue o player (altura 1,8, distância 7, `follow_speed = 6`, delta real). Sniper:
`look_ahead` (limite 4; 2, suavizado a 5/s) + `distance_offset = distance × (scope_zoom − 1)`
(sniper: 2× = distância 14). Tremor por trauma (`add_shake`, máx 0,4, decay 3).

`AimMath` (`scripts/player/aim_math.gd`): só helpers de geometria de mira, sem
auto-mira — `aim_point`, `gameplay_camera`, `clamp_to_view`/`scope_end` (corta a
mira da sniper na borda do ecrã).

## Sistemas

- **Combo/fúria** (`game_manager.gd`): kills com < 2,5 s encadeiam (`+10×N` especial,
  hit-stop maior); cada baixa acelera o tiro dos sobreviventes ×0.9 (mín. 0,5 s).
- **Drops:** 35 % (vida ou munição), só se o player aproveitar.
- **Abismo:** `kill_y = -10` mata player (caminho normal) e elimina inimigos em silêncio
  (conta para limpar, sem recompensa).
- **Vitória/derrota:** inimigos a zero = vitória; player/refém mortos = derrota;
  `restart_level()` recarrega a cena.
- **Menu e pausa** (`main_menu.tscn` é a cena principal; `game_flow.gd` autoload com
  catálogo de níveis, progresso/best times em `user://progress.cfg`, opções e pausa
  injetada em qualquer cena com grupo `player`): botão de pausa "II" (TouchScreenButton
  do `TouchControls`, topo-centro); menu com CONTINUAR/REINICIAR/OPÇÕES/SAIR; retomar
  com contagem 3-2-1; pausa automática ao perder o foco no Android.
  `TEST_UNLOCK_ALL = true` abre tudo (pôr a `false` antes de publicar).
- **Vibração** (`GameFlow.haptic(ms)`, só no telemóvel, com interrutor "Vibração" nas
  Opções; sem vibração no tiro normal): melee a acertar 25 ms, dano 40 ms, pulso
  50 ms, explosão perto (≤ 2× o raio) 80 ms, vitória 80 ms, morte 100 ms,
  derrota 120 ms.
- **Performance:** 3D a 70 % + sem sombras direcionais + metade das partículas no Android
  (nível 1); média de 4 s < 50 fps desce ao nível 2 (3D a 55 %, 1/4 partículas; nunca
  sobe). Física com teto de 120 ticks/s em slow-motion.
- **Warmup** (`warmup.gd`, 1×/sessão, cortina 0,35 s): instancia balas/pickups e os 6 SFX
  antes do jogo para o 1.º tiro não engasgar no Android.
- **Sons sintetizados** (10, `fx.gd`, 22050 Hz): shot, heavy, special, hit, death, hurt,
  pickup, boom, reload, swing. `AudioStreamPlayer` por toque; timers ignoram `time_scale`.
- **Sinais:** `health_changed`, `special_changed`, `weapon_changed(weapon, mag, reserve,
  reloading)`, `explosives_changed(data, count, max, types)`, `died` (player e refém,
  separados), `enemy_count_changed`, `combo_changed`, `game_over`, `game_won`.
- **Grupos:** `player`, `enemy`, `explosive` (barris), `hostage`, `camera_rig`,
  `player_bullet`, `enemy_bullet`.

## Níveis

`main.tscn`: WorldEnvironment (roxo 0.35,0.25,0.45 + ambiente 0.6), DirectionalLight
(com sombra), Floor 40×1×6, **Player** (-5,1,0; **override de teste:
`max_health = 100`** e arsenal inicial com sniper+magnum+SMG+shotgun), CameraRig,
Enemy base (6,1,0), TouchControls, GameManager, HUD, WeaponHUD, Barrel (4.5,1,0),
**TestArena** instanciada, Warmup.

`test_arena.tscn` (pista de teste, não nível): plataformas P1 (-8, topo 1.2), P2 (-2,
topo 2.6), P3 (4, topo 4.0); muros laterais; muro de cobertura; teto(s); ninho alto;
**11 inimigos** (gunner P2, grenadier P3, rusher, sentinel, gunner atrás do muro,
2 snipers, **4 tacticians**); 3 barris; 7 pickups (vida, munição, dynamite, magnum,
SMG, sniper na P3, shotgun); 1 refém no fogo cruzado.

`level_1.tscn` (**base do nível 1 definitivo**, sem inimigos): chão plano único
(x −20..60, topo y = 0), muros nas pontas, spawn (−13,1,0) e `ExitDoor` em x = 55.
Andar até à porta com 0 inimigos = vitória ("Nível 1 completo!"). Conteúdo anterior
completo preservado em `scenes/levels/level_1_original.tscn` (n.º 4 "Contacto Original"
no seletor).

`level_brutal_complex.tscn` (**cena principal atual**): 6 chãos por zonas (Start, Bridge,
Gauntlet, Prison com refém, Vertical, Final), spawn em (-20,1,0). **30 inimigos das 10
variantes** (5 snipers, 4 ramrunners, 4 gunners, 4 grenadiers, 3 tacticians, 3 detonators,
2 showmen, 2 bombers, 1 sentinel, 1 rusher); 11 barris; 1 refém; pickups (4 munição,
3 vida, 2 dynamite, 1 grenade, shotgun, SMG, magnum, sniper). `main.tscn` e `test_arena`
ficam como pistas de teste (abrir à mão).

## KITs (etapa 3 do plano, só editor)

**Armadilhas (2026-10-25)** — fileira `Traps` do `kit_catalog.tscn`: `kit_trap_spikes/flame/laser.tscn` (`trap_hazard.gd`; as variantes `...VsEnemies` do catálogo têm `hurt_enemies = true`), `kit_trap_mine.tscn` (`trap_mine.gd`: pisca 0,45 s e explode NEUTRAL, dispara com player ou inimigo) e `kit_trap_tripwire_barrels.tscn` (`trap_tripwire.gd` + 2 barris, `targets` relativos ao fio). Pickup **Titan** na fileira `Pickups` (`titan_pickup.tscn`).

**Bateria Tripla (2026-10-26)** — `kit_trap_launcher.tscn` (`scripts/props/trap_launcher.gd` + `trap_arrow.gd`; fileira `Traps` do catálogo, com variante `LauncherVsEnemies`). Bunker de 3 canos que dispara em ciclo **flechas → granadas → míssil**, sempre com aviso, e depois "sobreaquece" (luzes azuis, `rest_time` 2,6 s = janela para avançar). A mira segue o player e trava nos últimos `lock_time` 0,4 s (linha laranja → vermelha, como a sniper). Só acorda com o player a menos de `wake_range` 16 m e do lado para onde aponta (`facing`). **Flechas:** leque de 5 (7° entre elas, 15 de dano, a varredura alterna baixo-cima / cima-baixo, ficam espetadas nas paredes). **Granadas:** 3 faixas no chão (raio 2,2, 35 de dano, `grenade_spacing` 6 deixa bolsas seguras entre elas), arco balístico sem amortecimento que rebenta onde a faixa mostra (usa `grenade.tscn`, grupo `grenade`: o pulso desarma). **Míssil:** 60 de dano, raio 2,8, reta travada (usa `enemy_missile.tscn`, que ganhou `blast_source`/`hit_enemies`, por omissão iguais ao antigo). Cobertura baixa trava flechas e míssil; as granadas passam por cima. Barris detonam com qualquer um dos três. `hurt_enemies = true` = fogo cruzado (flechas, míssil e granadas também ferem inimigos). Nível 8: `Final_TrapLauncher` à direita da `ExitDoor`, `Final_Cover` (cobertura baixa, x 155) e `Health_F`.

**Titan** (`scripts/player/titan_suit.gd`, `titan_missile.gd`, `resources/weapons/titan_minigun.tres`, `activate_titan()` no player): traje filho do Player; `take_damage` vai para `titan.absorb()` (vida do Titan, `max_titan_health = 400`), abismo tira o traje em silêncio. Minigun equipada no arsenal (pente 60, 8 de dano, 0,08 s, desvio 2,5°; trocar de arma bloqueado); botão do explosivo (G/F) lança salva de 2 mísseis (cooldown 4 s, 55 de dano, raio 2,6; arrastar mira). Fim: knockback 14 num raio de 7 m (sem dano), invulnerável 2 s. Barra de vida do Titan + barra de recarga dos mísseis criadas por código (topo-centro).

`scenes/kit/`: `kit_catalog.tscn` (nunca instanciar: fileiras de inimigos, pickups e
props com tudo configurado — arrastar de lá para montar fases) + peças grey-box
(`kit_block/platform/wall/cover/roof`) + `kit_exit_door.tscn` (**porta de fim de
nível**, `ExitDoor`: pilares + viga + lâmpada; vermelha = trancada, verde = aberta;
`require_clear = true` exige 0 inimigos, trancada vibra 30 ms + rosna; aberta chama
`GameManager.finish_at_door(win_message)`; também na fileira `Doors` do catálogo).
+`kit_checkpoint_booth.tscn` (**cabine telefónica**, `CheckpointBooth`: cilindro + telhado
+ lâmpada; amarelo = pronto, guarda = fixa verde 1,5 s; jogador entra na área e carrega
em Interagir (tecla E) para gravar vida, munições, posição e nível atual em
`user://progress.cfg`; vibração 40 ms + som ao guardar). Também na fileira `Checkpoints`
do catálogo).
Pickups de arma pré-configurados em `scenes/pickups/`
(`smg/magnum/shotgun/sniper_pickup.tscn`).

## Nivel 11 — fase final dos helicopteros (2026-10-26)

`scenes/levels/level11.tscn` + `scripts/game/horde_director.gd` + `scripts/enemy/heli_dropper.gd`.
- **Fase 1:** 2 helicopteros largam 25 inimigos (filas A=13, B=12).
- **Fase final** (ao morrerem os 25): helicopteros descem (`attack_hover_y`), mostram barra de vida (3 segmentos) e atacam o player: rajada de metralhadora (maioria) ou missil (`missile_chance` 0.25, luz da barriga pisca antes). Largam os 5 finais (`FINAL_POOL`); 2 ao acaso viram **portador** (`enemy_carrier.gd`: sem arma, foge com a caixa, salta cobertura, salta por cima do player se encurralado; larga `missile_pickup.tscn`).
- **Missil** (`resources/weapons/missile.tres`, `scripts/weapons/player_missile.gd`): `WeaponData` com `projectile_scene` + `pickup_amount = 4` (soma ao pente, max 8, sem reserva); mira manual por arrasto como a sniper; unico que acerta helicopteros (corpo na layer 8 `HitBody`; balas normais atravessam-no e o hitscan da sniper para nele sem dano); explode inimigos/barris (raio 3, dano 80).
- **Helicoptero abatido:** 3 acertos -> cai a arder (rodopia, rasto de fogo) e explode no chao (`Explosion.NEUTRAL`, raio 5, dano 70: fere player/inimigos/barris).
- **Vitoria:** o diretor liga os 2 helicopteros ao GameManager (quota = 25 + 5 + 2 = 32); o contador do HUD inclui-os.

## Workflow dev

- **MCP ligado:** plugin `Godot MCP Bridge` no editor (autoload `McpRuntimeAutoload`,
  WS `127.0.0.1:49631`) + `opencode.json` (servidor `godot` via `godot_mcp_server.py`).
  `godot_mcp_call.py` chama ferramentas pela ponte (foi assim que se validou o catálogo).
- **Android:** `adb` sem fios (`ligar_android.ps1`), remote deploy do editor (build debug).
  Tráfego local, sem dados móveis.
- **Scripts `.ps1` na raiz:** histórico de aplicação de pacotes (não reexecutar) + utilitários
  (`ligar_android.ps1`). Encoding: UTF-8 sem BOM, fins de linha LF nos `.gd`.
- `class_name` globais: `WeaponData`, `ExplosiveData`, `AimMath`, `Fx`, `Explosion`. Se o
  editor disser "Identifier not declared": fechar, apagar
  `.godot/global_script_class_cache.cfg`, reabrir.

## Equilíbrio provisório (afinar a jogar)

Vida 5, dano próprio de barril (4) e dynamite no centro (5 = morte), regen do especial,
drops 35 %, valores das variantes, knockbacks, cooldowns, janela de combo 2,5 s.
Arsenal inicial de teste no `main.tscn` (4 armas + vida 100) facilita demais — rever
antes de qualquer nível real.

## O que NÃO existe (próximos passos)

- **Níveis 3+** (o catálogo já prevê 2 "em breve") + transição com vitória seguida.
- Reféns v2 (seguir o player, vários por nível, escudos humanos).
- Superfícies metálicas que devolvem balas (máquina existe em `bullet.gd`, falta a regra).
- Companheiros (pós-níveis/missões; IA aliada é projeto próprio).
- Modelos 3D, animações, texturas e áudio final; história; Level design além do Nível 1.

## Convenções de código

Tabs (GDScript). `snake_case` (vars/funcs), `PascalCase` (nós/classes). Comentários em
português sem acentos nos `.gd`. Sinais para notificar, grupos para referências
pontuais. Dados em `Resource` (`.tres`), nunca em código. Quem lança projétil configura
**antes** do `add_child`, posição/velocidade **depois**. Efeitos em callbacks de física
com `call_deferred`. O que não deve desacelerar usa delta real ou `ignore_time_scale`.
