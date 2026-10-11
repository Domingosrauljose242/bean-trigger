# Bean Trigger — Overview do Projeto

## O que é

Jogo de ação 2.5D para Android, feito em **Godot 4.6 (GDScript)**. A jogabilidade geral segue o **Killer Bean Unleashed** (shooter de plataforma, só tiro, sem combate corpo a corpo, vários tipos de arma com munição limitada, salto duplo) e incorpora **algumas mecânicas do Johnny Trigger** (bullet time, ricochete e tiro em cadeia, explosivos e, no futuro, reféns). A estética é a de **Killer Bean**: silhuetas pretas estilizadas, visual noir.

**Formato técnico:** 2.5D "de verdade" — nós 3D reais (`Node3D`, `CharacterBody3D`), cenário 3D, câmara lateral, movimento travado no eixo Z (profundidade), jogabilidade e visual em 2D aparente. **Não há mira manual**: o tiro sai na direção em que o personagem está virado, com **auto-mira leve em altura** (ver abaixo).

**Plataforma alvo:** Android (controles touch), mas testado também no editor do Godot via teclado/mouse.

**Motor:** Godot Engine 4.6.1.stable, renderer Mobile (não Forward+, por performance em Android).

> **Estado dos testes:**
> - O jogo **já foi testado em Android** pelo autor (combate, armas, HUD, touch, IA, auto-mira): funcionou, com o bug conhecido do primeiro tiro (ver "Problemas em aberto").
> - Os pacotes mais recentes (câmara/pickups, game feel, granadas) **ainda não foram testados em dispositivo**. Foram validados num projeto mínimo com o Godot 4.6.1 sem interface (todos os `.gd` passam a análise de sintaxe e houve testes de execução de explosão, barris em cadeia, granada do player e granadeiro), mas isso não substitui testar no editor/telemóvel.
> - Se algo não se comportar como descrito, o primeiro passo é conferir o painel Output do Godot.

---

## Decisões de design já tomadas (e por quê)

1. **Referência de jogabilidade é o Killer Bean Unleashed, com apenas algumas mecânicas do Johnny Trigger** (não o contrário). Daí: tiro básico contínuo, salto duplo, armas com munição, HUD de arma. Não há combate corpo a corpo.
2. **Controle de movimento é MANUAL** (não autorun como no Johnny Trigger). WASD/setas no teclado, botões touch no Android.
3. **Sem mira manual, com auto-mira leve em altura.** O tiro vai para o inimigo vivo mais próximo que esteja à frente, dentro de um alcance (12 m) e de um cone (35°). Sem alvo, sai horizontal. Os inimigos também miram no player com altura, dentro de um cone.
4. **O Bullet Time com ricochete é um ATAQUE ESPECIAL**, não o tiro normal. Segurar o botão ativa o bullet time; soltar dispara um tiro que ricocheteia (até 2 vezes em paredes/chão) e atravessa até 2 inimigos. Consome uma barra (100 no máximo, custo 50), não consome munição. **A barra recarrega principalmente matando inimigos** (+20 por kill) e só um pouco com o tempo (0,5/s).
5. **Sistema de multi-armas faz parte do core.** Há um arsenal; cada arma (exceto a padrão) tem munição limitada e **some do arsenal quando a munição acaba**. A **pistola** é a arma padrão, tem munição ilimitada, ocupa sempre o índice 0 do arsenal e nunca sai.
6. **Nem todas as armas entram no core.** Só algumas, que cobrem tipos de comportamento diferentes (pistola, metralhadora, magnum). O sistema é orientado a dados: adicionar uma arma é criar um `.tres`. Foguetes, lasers e bombas incendiárias dependem de mecânicas ainda inexistentes (projétil propulsionado, raio, fogo).
7. **HUD de arma é um círculo** com o ícone da arma e uma **borda dinâmica** de 0 até a munição máxima. **Tocar/clicar no círculo troca de arma.**
8. **Identidade visual**: silhuetas pretas simples sobre fundos coloridos contrastantes. Geometria simples = baixo custo de performance em mobile.
9. **Placeholders atuais**: player, inimigo e balas usam formas primitivas do Godot. Os botões touch são círculos gerados por `GradientTexture2D` com texto, os ícones das armas são SVGs simples e **os sons são sintetizados por código** (provisórios). Nenhum modelo 3D, textura ou áudio final foi importado.
10. **Granadas e objetos especiais fazem parte do core (o mecanismo, não o conteúdo).** O que entrou: dano em área genérico com "equipa" (quem fere quem), projétil com arco, barril explosivo e um slot de item especial separado do arsenal. Variedade de itens (fumaça, flash, minas, incendiárias…) e inimigos específicos esperam. Cada novo objeto deve ser só um recurso/variação, não uma reescrita.
11. **Slot de granada é separado do arsenal.** Granadas são poucas unidades (máx. 3), têm botão próprio (tecla G / botão touch) e **não usam o círculo da arma**.
12. **Contrato de dano por "equipa" nas explosões:** `Explosion.PLAYER` fere inimigos e barris (não o player), `ENEMY` fere o player e barris (não inimigos), `NEUTRAL` fere todos (barris). O `take_damage(int)` continua com um só argumento; a equipa é decidida na explosão. É a base para fogo amigo e reféns.
13. **"Game feel" faz parte do core:** matar recarrega o especial, tremor de câmara, hit-stop ao matar, flash de cano, faíscas, explosão de partículas e sons por código.

---

## Estrutura de pastas

```
bean-trigger/
├── project.godot
├── PROJECT_OVERVIEW.md
├── (scripts .ps1 de setup/aplicacao, ver "Scripts PowerShell")
├── scenes/
│   ├── player/
│   │   └── player.tscn
│   ├── enemy/
│   │   ├── enemy.tscn               # raiz CharacterBody3D (precisa de move_and_slide)
│   │   ├── enemy_bullet.tscn
│   │   └── variants/                # cenas herdadas de enemy.tscn, so mudam valores
│   │       ├── enemy_gunner.tscn
│   │       ├── enemy_rusher.tscn
│   │       ├── enemy_sentinel.tscn
│   │       └── enemy_grenadier.tscn
│   ├── bullet/
│   │   └── bullet.tscn              # Area3D - bala do player
│   ├── weapons/
│   │   ├── weapon_pickup.tscn       # Area3D - cubo amarelo que entrega uma arma
│   │   └── grenade.tscn             # RigidBody3D - granada (player e inimigos)
│   ├── pickups/
│   │   ├── health_pickup.tscn       # esfera vermelha, cura 2
│   │   ├── ammo_pickup.tscn         # cilindro laranja, repoe 50% da municao
│   │   └── grenade_pickup.tscn      # esfera verde, +2 granadas
│   ├── props/
│   │   └── barrel.tscn              # barril explosivo (StaticBody3D)
│   ├── levels/
│   │   └── main.tscn                # Cena principal/nivel de teste
│   ├── ui/
│   │   ├── touch_controls.tscn      # CanvasLayer com 5 TouchScreenButton
│   │   ├── hud.tscn                 # barra de vida, contador, tela de fim
│   │   └── weapon_hud.tscn          # circulo da arma e barra do especial
│   └── game_manager.tscn
├── scripts/
│   ├── player/
│   │   ├── player.gd                # Movimento, salto duplo, arsenal, tiro, especial, granadas, vida
│   │   ├── camera_follow.gd         # Segue o player, zoom e tremor
│   │   └── auto_aim.gd              # class_name AutoAim (helper estatico)
│   ├── enemy/
│   │   ├── enemy.gd                 # IA por estados
│   │   └── enemy_bullet.gd
│   ├── bullet/
│   │   └── bullet.gd
│   ├── weapons/
│   │   ├── weapon_data.gd           # class_name WeaponData (Resource)
│   │   ├── weapon_pickup.gd
│   │   └── grenade.gd
│   ├── pickups/
│   │   └── pickup.gd                # vida, municao, granada
│   ├── combat/
│   │   └── explosion.gd             # class_name Explosion (dano em area)
│   ├── props/
│   │   └── explosive_barrel.gd
│   ├── fx/
│   │   └── fx.gd                    # class_name Fx (tremor, particulas, sons)
│   ├── ui/
│   │   ├── touch_controls.gd
│   │   ├── hud.gd
│   │   ├── weapon_hud.gd
│   │   ├── weapon_ring.gd
│   │   └── grenade_hud.gd           # botao + contador de granada (criado por codigo)
│   └── game/
│       └── game_manager.gd
├── resources/
│   └── weapons/
│       ├── pistol.tres              # padrao, municao ilimitada
│       ├── metralhadora.tres        # 60 balas, cadencia alta
│       ├── magnum.tres              # 12 balas, dano 3, atravessa 1 inimigo
│       └── icons/ (pistol.svg, smg.svg, magnum.svg)
├── models/          # VAZIO - reservado para .glb/.fbx
├── textures/        # VAZIO
└── audio/           # VAZIO (os sons atuais sao gerados por codigo em fx.gd)
```

Na cena `main.tscn` a árvore é: Main → WorldEnvironment, DirectionalLight3D, Floor, Player, CameraRig (Camera3D), Enemy, TouchControls, GameManager, HUD e **WeaponHUD**. Pickups, barris e variantes de inimigo **ainda não foram colocados** no `main.tscn`: arrastar as cenas para lá para testar.

---

## Controles

| Ação | Teclado / mouse | Touch |
|---|---|---|
| Mover | A/D ou setas | botões `<` e `>` (canto inferior esquerdo) |
| Pular (duplo) | W, seta cima ou espaço | botão `SALTO` |
| Atirar (segurar = rajada) | tecla **J** | botão `TIRO` |
| Especial (segurar = bullet time, soltar = disparo) | tecla **Q** ou botão direito do mouse | botão `ESPECIAL` |
| Trocar de arma | tecla **E** | tocar no círculo da arma (canto superior direito) |
| Lançar granada | tecla **G** | botão `GRANADA` (lado direito, a meia altura) |

- A ação `shoot` está mapeada **só para a tecla J** (o clique do mouse foi removido de propósito: com o toque emulado por mouse, clicar num botão touch também disparava o tiro).
- As ações `special` (Q / botão direito), `next_weapon` (E) e `grenade` (G) são **registradas por código** em `player.gd` (`_ensure_actions()`), não no `project.godot`.
- O botão de granada é criado por código (`grenade_hud.gd`) e a sua posição (`anchor`) **não foi conferida contra o layout do `touch_controls`**: se colidir com outro botão, ajustar o `anchor` no script.

---

## Arquitetura e fluxo de dados

### Grupos (Godot Groups)
- `"player"` — adicionado ao Player em `_ready()`
- `"enemy"` — adicionado ao Enemy em `_ready()`
- `"explosive"` — adicionado aos barris em `_ready()`; balas e explosões os tratam como alvo
- `"camera_rig"` — adicionado ao `camera_follow.gd`; o `Fx.shake` procura a câmara por aqui

Balas identificam alvo por `is_in_group(...)`. Pickups checam `is_in_group("player")`.

### Sinais — comunicação desacoplada
- `Player.health_changed(current, max)` → `hud.gd`
- `Player.special_changed(current, max)` → `weapon_hud.gd`
- `Player.weapon_changed(weapon: WeaponData, ammo: int)` → `weapon_hud.gd` (`ammo = -1` = ilimitada)
- `Player.grenades_changed(count, max_count)` → `grenade_hud.gd`
- `Player.died` → `game_manager.gd`
- `GameManager.enemy_count_changed(remaining)`, `game_over`, `game_won` → `hud.gd`
- Inimigos usam `tree_exited` para o `game_manager.gd` contar mortes.

**Detalhe importante:** os sinais iniciais do Player saem no `_ready()`, antes de a HUD se conectar. Por isso a HUD chama `player.emit_hud_state()` logo após conectar. A HUD de granada é diferente: é filha do Player (criada no `_ready` dele) e lê `grenade_count` ao nascer.

### Classes globais (`class_name`)
`WeaponData`, `AutoAim`, `Fx`, `Explosion`. Se o Godot disser "Identifier not declared", o registo de classes está desatualizado: fechar o editor, apagar `.godot/global_script_class_cache.cfg` (ou rodar `clean_godot_cache.ps1`) e reabrir.

### Input Actions (`project.godot`)
`move_left`, `move_right`, `jump`, `shoot` (tecla J). As ações `special`, `next_weapon` e `grenade` são criadas por código.

### Configurações de projeto relevantes (`project.godot`)
- `[display]`: janela 1152x648, `stretch/mode = canvas_items`, `stretch/aspect = expand`, `handheld/orientation = 4` (paisagem com sensor).
- `[input_devices]`: `emulate_touch_from_mouse = true` e `emulate_mouse_from_touch = false` (senão qualquer toque em botão disparava `shoot` no Android).

---

## Detalhamento por script

### `scripts/player/player.gd`
Controla: movimento horizontal (teclado + `touch_direction`), **salto duplo** (`max_jumps = 2`; cair de uma borda sem pular gasta o primeiro salto), gravidade, eixo Z travado (`locked_z`), vida, arsenal, tiro, especial e granadas.

**Exports no Inspector (nó `Player`):**
- grupo **Auto-mira**: `auto_aim_enabled` (true), `auto_aim_range` (12), `auto_aim_angle` (35)
- grupo **Granadas**: `grenade_scene`, `max_grenades` (3), `start_grenades` (3), `grenade_cooldown` (0,6), `grenade_throw_speed` (9), `grenade_throw_up` (6)
- grupo **Armas**: `default_weapon` (vazio carrega `pistol.tres`), `starting_extra_weapons` (**só para testes**: armas que o jogador já começa a ter, com munição cheia)
- grupo **Especial (Bullet Time)**: `bullet_time_scale`, `special_max`, `special_cost`, `special_regen_per_second` (0,5), `special_bounces` (2), `special_pierces` (2)

**Tiro básico:** segurar dispara em rajada respeitando o `fire_cooldown` da arma atual; bloqueado durante o especial. A direção vem de `AutoAim.get_direction(...)` a partir do `Muzzle`. A bala é configurada **antes** do `add_child` (velocidade, dano, ricochetes, atravessar) e recebe `set_aim_direction(Vector3)` depois.

**Arsenal:** `arsenal: Array[WeaponData]` e `ammo: Dictionary`. O índice 0 é sempre a pistola.
- `add_weapon(weapon, equip = true)`: adiciona e equipa; se já tem a arma, reabastece. Armas ilimitadas são ignoradas.
- `next_weapon()` / `request_next_weapon()`: próxima arma (tecla E ou toque no círculo).
- Ao chegar a 0 de munição, `_remove_weapon()` tira a arma e volta para a pistola.
- `add_ammo_fraction(fraction) -> bool`: reabastece uma fração da munição máxima de cada arma limitada; devolve `false` se nada mudou (o item não é gasto).

**Especial (Bullet Time):** segurar ativa via `Engine.time_scale` (interpolado em `_process()`, com `physics_ticks_per_second` compensado). Só ativa na transição "não pressionado → pressionado" e com barra suficiente. Soltar dispara o tiro especial (ricochete + atravessar, também com auto-mira) e gasta a barra. `add_special(amount)` é chamado pelo inimigo ao morrer. Morrer cancela o bullet time.

**Granadas:** `_handle_grenade()` (tecla G ou `request_grenade()` do botão touch) respeita `grenade_cooldown`. `throw_grenade()` instancia a granada, define `source = Explosion.PLAYER` e `thrower = self` antes do `add_child`, e a velocidade (arco) depois. `add_grenades(n) -> bool` devolve `false` se já está cheio. No `_ready`, o Player adiciona `grenade_hud.gd` como filho.

**Vida:** `take_damage(amount)` (som e tremor fortes), `heal(amount) -> bool` (devolve `false` se vida cheia ou morto).

**Game feel no player:** flash de cano, som e tremor a cada tiro (proporcional ao dano da arma), tremor e som no especial e ao levar dano; `hit_stop(duration)` congela o tempo por instantes (ver ponto de atenção).

**Ponto de atenção:** `Engine.time_scale` é global — afeta UI, inimigos, animações e timers. É intencional, mas qualquer sistema que não deva desacelerar precisa de tratamento (`process_mode = PROCESS_MODE_ALWAYS`, delta real como o `weapon_ring.gd` e o `camera_follow.gd`, ou timers com `ignore_time_scale` como o `Fx`). O hit-stop usa `time_scale = 0.05` por ~50 ms reais e **não** recalcula `physics_ticks_per_second` nesse intervalo.

### `scripts/player/auto_aim.gd` (`class_name AutoAim`)
- `get_direction(tree, origin, facing, max_range, max_angle_deg) -> Vector3`: escolhe o inimigo vivo mais próximo à frente, dentro do alcance e do cone; sem alvo devolve `(facing, 0, 0)`.
- `aim_point(body) -> Vector3`: centro do `CollisionShape3D` filho (ou 1 m acima da origem). Usado também pelo inimigo para mirar no player.

### `scripts/player/camera_follow.gd`
`extends Node3D` (serve para Camera3D ou rig). Exports: `target` (**setar no Inspector**; sem ele procura o grupo `player`), `camera_height` (1,8), `camera_distance` (**7**, antes 10; menor = mais perto), `follow_speed` (6), `shake_max_offset` (0,4), `shake_decay` (3). `add_shake(strength)` acumula "trauma" que decai; o seguimento usa delta real (não pesa no bullet time).

### `scripts/weapons/weapon_data.gd`
`class_name WeaponData`, um `Resource` com: `display_name`, `icon`, `max_ammo` (negativo = ilimitada), `fire_cooldown`, `damage`, `bullet_speed`, `pierces`. Método `is_unlimited()`.

| Arma | Munição | Cooldown | Dano | Vel. bala | Atravessa |
|---|---|---|---|---|---|
| Pistola | ilimitada | 0.35 s | 1 | 20 | 0 |
| Metralhadora | 60 | 0.09 s | 1 | 24 | 0 |
| Magnum | 12 | 0.55 s | 3 | 30 | 1 |

### `scripts/weapons/weapon_pickup.gd` e `scenes/weapons/weapon_pickup.tscn`
`Area3D` (cubo amarelo) com `@export var weapon: WeaponData`. Ao um corpo do grupo `player` entrar, chama `add_weapon(weapon)` e se remove. Não foi alterado.

### `scripts/weapons/grenade.gd` e `scenes/weapons/grenade.tscn`
`RigidBody3D` (esfera) com gravidade, ricochete (`PhysicsMaterial`: bounce 0,45, atrito 0,9), rotação só no plano 2D e eixo Z travado. Exports: `fuse_time` (1,5 s), `blast_radius` (3), `blast_damage` (3), `impact_detonate` (explode ao tocar num alvo do lado oposto ou num barril). `source` e `thrower` são definidos por quem lança **antes** do `add_child`; a granada ignora colisão com quem a lançou. Ao explodir chama `Explosion.detonate`.

### `scripts/combat/explosion.gd` (`class_name Explosion`)
`Explosion.detonate(tree, pos, radius, damage, source)`: efeito visual/sonoro (`Fx.explosion`) e dano a todos os alvos dentro do raio, com queda de 100 % (centro) a 50 % (borda). `source`: `PLAYER` (0), `ENEMY` (1), `NEUTRAL` (2). Alvos precisam de `take_damage(int)`.

### `scripts/props/explosive_barrel.gd` e `scenes/props/barrel.tscn`
`StaticBody3D` no grupo `explosive`. Exports: `health` (1), `blast_radius` (3,5), `blast_damage` (4), `chain_delay` (0,12 s, faz a reação em cadeia ser visível). Explode com bala, granada ou outra explosão (`NEUTRAL`: fere também o player).

### `scripts/pickups/pickup.gd` e cenas em `scenes/pickups/`
`Area3D` com `kind`: `HEALTH` (`amount` = pontos de vida, 2), `AMMO` (`amount` = fração da munição máxima, 0,5), `GRENADE` (`amount` = unidades, 2). Flutua e gira. Checa quem está dentro todo frame e **só é consumido se o player aproveitar** (vida cheia, só pistola ou granadas cheias deixam o item no chão). Toca som ao coletar.

### `scripts/bullet/bullet.gd`
Usa `Vector3` para direção e um `RayCast3D` filho para detectar superfícies antes de mover (ricochete via `direction.bounce(normal)`). Configurada pelo Player **antes do `add_child`**: `bullet_speed`, `damage`, `max_bounces`, `max_pierces` (contadores independentes). `set_initial_direction(float)` continua a existir; a auto-mira usa `set_aim_direction(Vector3)`. **Barris (`explosive`) são alvos**, não parede. Ao acertar: faísca e som.

### `scripts/enemy/enemy.gd`
`extends CharacterBody3D`, IA por estados (a raiz do `enemy.tscn` precisa ser `CharacterBody3D`):
- **IDLE:** parado, ou patrulha se `patrol_distance > 0`. Vê o player (distância + raycast de linha de visão) → ALERT.
- **ALERT:** pausa de reação (`reaction_time`) virado para o player.
- **COMBAT:** mantém distância (`preferred_range` ± `range_tolerance`), atira em rajadas, mira no player com altura (`aim_at_player`, `aim_max_angle`) e, se `grenade_cooldown > 0`, lança granadas entre `grenade_min_range` e `grenade_max_range` (arco calculado até o player; primeira granada com meio cooldown de atraso).
- **SEARCH:** perdeu o player de vista por `lose_sight_time`; vai à última posição conhecida e volta a IDLE.
- Levar tiro alerta o inimigo mesmo fora da visão. Tem gravidade e Z travado. A referência ao player é obtida de forma preguiçosa (resolve o problema de o player nascer depois).
- Valores base: `max_health` 3, `vision_range` 10, `attack_range` 9, `preferred_range` 6, `move_speed` 2,5, `reaction_time` 0,45, `fire_cooldown` 1,5, `burst_count` 1, `lose_sight_time` 2.
- `tint` (cor da variante), `special_reward` (**20**), `drop_chance` (0,3) e `drop_scenes` (vazio = vida e munição padrão). Ao morrer: explosão de partículas, som, tremor, hit-stop, recompensa de especial e possível drop (adicionado de forma diferida, pois a morte ocorre dentro de callback de física).
- Flash vermelho ao tomar dano (0,15 s). Morre com `queue_free()`. O código da bala assume `take_damage(int)`.

**Variantes** (cenas herdadas em `scenes/enemy/variants/`, só mudam valores):

| Variante | Comportamento | Vida | Cor |
|---|---|---|---|
| `enemy_gunner` (Atirador) | parado, rajada de 3, alcance longo | 2 | vermelho escuro |
| `enemy_rusher` (Perseguidor) | rápido, aproxima-se até ~2,5 m, reação rápida | 2 | azul escuro |
| `enemy_sentinel` (Sentinela) | patrulha 4 m, rajada de 2 | 4 | verde escuro |
| `enemy_grenadier` (Granadeiro) | lança granada a cada 4 s (4–10 m) | 3 | laranja escuro |

### `scripts/enemy/enemy_bullet.gd`
Bala simples (`direction: float` por compatibilidade, ou `set_aim_direction(Vector3)` com altura). Só atinge o player; some após `lifetime` (3 s). **Não colide com cenário** (atravessa paredes e chão).

### `scripts/fx/fx.gd` (`class_name Fx`)
Efeitos estáticos, sem assets: `shake(tree, strength)`, `sfx(tree, kind, volume_db, pitch)`, `muzzle_flash`, `spark`, `death_burst`, `burst`, `explosion(tree, pos, radius)`, `center(node)` e `warm_up()` (gera os sons no arranque do player). Sons sintéticos provisórios: `shot`, `heavy`, `special`, `hit`, `death`, `hurt`, `pickup`, `boom`. Partículas via `CPUParticles3D`; os timers de limpeza ignoram o `time_scale`.

### `scripts/game/game_manager.gd`
Conta inimigos do grupo `"enemy"` no início (após `await get_tree().process_frame`), decrementa a cada `tree_exited`, declara vitória em 0. Escuta `Player.died` para derrota. `restart_level()` recarrega a cena.

### `scripts/ui/hud.gd`
Atualiza barra de vida, label de vida, contador de inimigos e o painel de fim de jogo com botão de reiniciar.

### `scripts/ui/touch_controls.gd` e `scenes/ui/touch_controls.tscn`
Cinco `TouchScreenButton`: esquerda, direita, salto, tiro e especial, com textura circular (`GradientTexture2D`), cor própria e `Label` filho. Layout responsivo por código (`_layout()` a cada `size_changed`): setas no canto inferior esquerdo; tiro (maior), salto e especial no canto inferior direito. A troca de arma é feita pelo círculo da `weapon_hud`.

### `scripts/ui/weapon_hud.gd`, `weapon_ring.gd` e `scenes/ui/weapon_hud.tscn`
`WeaponHUD` (CanvasLayer) com um `TouchScreenButton` circular e um `Node2D` filho `Ring`, mais uma `ProgressBar` do especial. `weapon_ring.gd` desenha (via `_draw`) fundo, ícone, número de balas (`INF` para a pistola) e a **borda dinâmica** (um segmento por bala até 24 balas; arco contínuo acima disso; cor azul/amarelo/laranja/vermelho conforme a munição). Usa delta real.

### `scripts/ui/grenade_hud.gd`
`CanvasLayer` **sem cena**, criado por código pelo Player. Botão circular (`TouchScreenButton` com textura gerada) e texto `GRANADA xN`; fica translúcido quando não há granadas. Posição pelo `anchor` (93 % da largura, 50 % da altura).

---

## Scripts PowerShell (fluxo de trabalho)

Todos os `.gd`/`.tscn` são gerados/atualizados por scripts PowerShell com `[System.IO.File]::WriteAllText` e `UTF8Encoding($false)` (UTF-8 **sem BOM**, o Godot não aceita BOM em `.gd`, e com `\n` como fim de linha). Todos exigem o Godot **fechado** (ou `-Force`) e fazem **backup numa pasta ao lado do projeto** (não dentro, para o Godot não importar cópias).

**Antigos (não reexecutar):** `aplicar_armas.ps1` (repõe versões antigas de `player.gd`, `touch_controls.*` e `weapon_hud.*`) e `aplicar_hud_circular.ps1` (HUD circular e ícones).

**Pacotes recentes, na ordem de aplicação:**

| # | Script | O que faz |
|---|---|---|
| 1 | `aplicar_ia_inimigo.ps1` | reescreve `enemy.gd` (IA por estados) e converte a raiz do `enemy.tscn` para `CharacterBody3D` |
| 2 | `aplicar_variantes_automira.ps1` | campo `tint`, 3 variantes de inimigo (gunner/rusher/sentinel) e a primeira versão do `auto_aim.gd` |
| 3 | `aplicar_automira.ps1` | liga a auto-mira (player, bala, inimigo, `enemy_bullet.gd`) |
| 4 | `aplicar_camara_pickups.ps1` | câmara mais perto, pickups de vida/munição, `heal()`/`add_ammo_fraction()`, drops de inimigos |
| 5 | `aplicar_game_feel.ps1` | `fx.gd`, tremor de câmara, hit-stop, efeitos, sons, recarga do especial por kills |
| 6 | `aplicar_granadas.ps1` | explosão em área, granada, barril, HUD de granada, pickup e inimigo granadeiro |

**Como os pacotes recentes funcionam:** cada edição é um "patch" que só é aplicado se o trecho esperado existir exatamente, e é ignorada (idempotente) se o marcador já estiver no ficheiro. Se um trecho não for encontrado, o script avisa com `WARNING` e **não** altera aquele ficheiro. Os pacotes dependem uns dos outros (o 6 exige o 5).

**Validação:** os scripts mais recentes foram testados num projeto mínimo com o Godot 4.6.1 sem interface (`--import` e `--check-only` em todos os `.gd`, mais testes de execução), mas ainda não no projeto real nem em Android.

---

## Histórico de problemas já resolvidos (para referência, evitar repetir)

1. **"Parse Error" ao carregar scripts .gd**: era `preload()` apontando para cenas `.tscn` que ainda não existiam. Ao criar scripts com `preload()`, garantir que o arquivo referenciado já existe.
2. **Encoding**: arquivos gerados por PowerShell em UTF-8 **sem BOM**.
3. **Cache do Godot** (`.godot/`) pode ser limpo com segurança se o editor parecer preso em estado antigo.
4. **Botões touch invisíveis**: o `TouchScreenButton` não desenha nada sem `texture_normal`. Corrigido com texturas circulares e labels.
5. **Botões fora de posição em telas diferentes**: corrigido com stretch `canvas_items` + `expand` e layout por código.
6. **Tiro disparando ao clicar num botão touch**: corrigido movendo `shoot` para a tecla J e desligando `emulate_mouse_from_touch`.
7. **Ordem de sinais**: os sinais iniciais do Player saíam antes de a HUD existir. Corrigido com `emit_hud_state()`.
8. **`Identifier "Fx" not declared`** (e o mesmo para qualquer `class_name` novo): registo de classes desatualizado. Fechar o Godot, apagar `.godot/global_script_class_cache.cfg` e reabrir. Num projeto limpo o `Fx` registou-se sem problema.

---

## Problemas em aberto

- **Travamento de alguns segundos no primeiro tiro (Android):** causa mais provável é a compilação de shaders ou o carregamento de recursos na primeira vez que a bala (ou o flash/partículas) aparece. Ainda não corrigido. Ideia: "pré-aquecer" instanciando balas, flash e partículas uma vez fora do ecrã no início do nível; confirmar com `adb logcat`.
- **Bala com aparência de "cair" após a auto-mira:** a bala não tem gravidade; a direção sai inclinada porque a auto-mira aponta para o centro do alvo a partir do `Muzzle`, e se o `Muzzle` estiver mais alto o tiro desce. Correção proposta (zona morta: tiro horizontal se a diferença de altura for menor que ~0,6 m) **não foi aplicada**.
- **Balas de inimigo atravessam paredes e chão** (só somem por tempo de vida), o que se nota mais agora que podem apontar para baixo.
- **Alcance da granada do player (~11 m)** pode passar do alvo a curta distância; ajustar `grenade_throw_speed`.
- **Posição do botão de granada** não conferida contra o layout touch.
- **Equilíbrio provisório:** recarga do especial (+20 por kill, custo 50), drops (30 %), valores das variantes e granadas.
- **Sons sintéticos** (provisórios) e efeitos criados como nós a cada tiro/kill: se houver queda de FPS em telemóveis fracos, o flash e as partículas são o primeiro a cortar.

---

## O que NÃO existe ainda (próximos passos em aberto)

- **Level design real** com 2–3 alturas, paredes para ricochete e inimigos acima/abaixo (hoje só existe `main.tscn`, um chão reto de teste). É o que faz salto duplo, auto-mira e ricochete importarem.
- **Reféns e "fogo amigo = derrota"** (Johnny Trigger). A base de "equipas" nas explosões já existe.
- **Mais itens especiais** (fumaça, flash, minas, incendiárias, escudos) e **armas que dependem de mecânicas novas** (foguetes, balas explosivas, lasers). Possível arma barata: caçadeira (vários projéteis com dispersão).
- **Pickups, barris e variantes colocados no nível** (hoje só as cenas existem; só os drops de inimigos os fazem aparecer).
- **Comportamentos de inimigo adicionais:** esconder-se atrás de cobertura, saltar/recuar quando o player se aproxima, chefes.
- **Salto triplo** como item e props destrutíveis/empurráveis (presentes no Killer Bean Unleashed).
- Modelos 3D reais, texturas, animações (correr, pular, atirar, morrer) e arte final dos ícones/botões.
- Áudio real (hoje só sons sintetizados por código).
- Menu principal, pausa, transição entre níveis, progressão e nota por nível.
- **Posição da HUD**: o círculo da arma e a barra do especial ficam no canto superior direito; conferir se não colidem com `hud.tscn`.
- **Export Android**: testado em dispositivo, mas convém repetir a cada pacote grande por causa do `Engine.time_scale` com `physics_ticks_per_second` dinâmico e do hit-stop.

---

## Convenções de código usadas até aqui

- Indentação: **tabs** (padrão GDScript), não espaços
- Nomenclatura: `snake_case` para variáveis/funções, `PascalCase` para nomes de nó/classe
- Comentários em português, **sem acentos** nos `.gd` gerados por script (evita problemas de encoding), explicando o "porquê" de decisões não óbvias
- Preferência por sinais para "notificar mudança" (vida, morte, arma, especial, granadas) e grupos + `get_tree().get_nodes_in_group()` / `get_first_node_in_group()` para "buscar referência pontual"
- Dados de armas em `Resource` (`WeaponData` + `.tres`), não em código
- `@export` usado extensivamente para valores ajustáveis no Inspector; variantes de inimigo são cenas herdadas que só mudam esses valores
- Ações de input novas podem ser registradas por código (`InputMap`) para evitar editar o `project.godot`
- Utilitários transversais ficam em classes estáticas com `class_name` (`AutoAim`, `Fx`, `Explosion`)
- Quem lança um projétil configura as propriedades **antes** do `add_child` e a velocidade/posição **depois**
- Efeitos e nós criados dentro de callbacks de física que mexem em física (ex: drops com `Area3D`) usam `call_deferred`
- Tudo o que não deve desacelerar com o bullet time usa delta real (`delta / Engine.time_scale`) ou timers com `ignore_time_scale`
