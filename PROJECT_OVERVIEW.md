# Bean Trigger — Overview do Projeto

## O que é

Jogo de ação 2.5D para Android, feito em **Godot 4.6 (GDScript)**. A jogabilidade geral segue o **Killer Bean Unleashed** (shooter de plataforma, só tiro, sem combate corpo a corpo, vários tipos de arma com munição limitada, salto duplo) e incorpora **algumas mecânicas do Johnny Trigger** (bullet time, chuva teleguiada, explosivos e, no futuro, reféns). A estética é a de **Killer Bean**: silhuetas pretas estilizadas, visual noir.

**Formato técnico:** 2.5D "de verdade" — nós 3D reais (`Node3D`, `CharacterBody3D`), cenário 3D, câmara lateral, movimento travado no eixo Z (profundidade), jogabilidade e visual em 2D aparente. O tiro é **100 % manual**: a direção vem do **arrasto no botão TIRO** (decisão 17), da última direção memorizada (1,5 s) ou da horizontal — **sem auto-mira no player**. A **sniper** (`manual_aim`) só dispara com mira manual ao soltar (decisão 19). Os **explosivos arremessáveis** também têm mira manual por arrasto (decisões 14 e 15). Os inimigos mantêm mira assistida (IA).

**Plataforma alvo:** Android (controles touch), mas testado também no editor do Godot via teclado/mouse.

**Motor:** Godot Engine 4.6.1.stable, renderer Mobile (não Forward+, por performance em Android).

> **Estado dos testes:**
> - O jogo **já foi testado em Android** pelo autor (combate, armas, HUD, touch, IA, auto-mira): funcionou, com o bug conhecido do primeiro tiro (ver "Problemas em aberto").
> - Os pacotes 4 a 6 (câmara/pickups, game feel, granadas) **ainda não foram testados em dispositivo**. Foram validados num projeto mínimo com o Godot 4.6.1 sem interface (todos os `.gd` passam a análise de sintaxe e houve testes de execução de explosão, barris em cadeia, granada do player e granadeiro), mas isso não substitui testar no editor/telemóvel.
> - Os pacotes 7 a 10 (mira manual do explosivo, barril de teste, dano próprio, sistema de explosivos) **nem passaram pelo Godot**: foram conferidos só simulando os patches em Python contra o `player.gd`, o `grenade.gd` e o `grenade_hud.gd` reais (cada trecho encontrado uma vez). Os GDScript novos (`explosive_hud.gd`, `explosive_data.gd`, `explosive_pickup.gd`) não foram parseados e nenhum script PowerShell foi executado.
> - Se algo não se comportar como descrito, o primeiro passo é conferir o painel Output do Godot.

---

## Mudanças recentes (pacotes 7 a 10)

- **Explosivos orientados a dados** (como as armas): `ExplosiveData` + `.tres` por tipo; arsenal de explosivos no Player, separado do de armas. Substitui o slot fixo de granada (pacote 10).
- **Mira manual do explosivo por arrasto**, com lançamento automático por omissão, preview da trajetória e magnetismo em inimigos e barris (pacote 7, generalizado no 10).
- **Fogo amigo nas explosões do player:** a granada (e a dinamite) ferem também o próprio player; o barril já o fazia (pacotes 9 e 10).
- **Barril de teste** instanciado no `main.tscn` (pacote 8).
- Botão do explosivo reposicionado: o antigo, em (0,93, 0,50), sobrepunha-se ao ESPECIAL.

---

## Decisões de design já tomadas (e por quê)

1. **Referência de jogabilidade é o Killer Bean Unleashed, com apenas algumas mecânicas do Johnny Trigger** (não o contrário). Daí: tiro básico contínuo, salto duplo, armas com munição, HUD de arma. Não há combate corpo a corpo.
2. **Controle de movimento é MANUAL** (não autorun como no Johnny Trigger). WASD/setas no teclado, botões touch no Android.
3. **Mira 100 % manual no tiro.** Sem arrasto, o tiro sai na horizontal (ou na última direção memorizada, 1,5 s); com arrasto no botão TIRO, sai na direção do arrasto, com magnetismo leve (10°) em inimigos e barris. Os inimigos mantêm mira assistida no player, dentro de um cone. O especial é teleguiado (decisão 4) e os explosivos têm mira manual por arrasto (decisão 15).
4. **O Bullet Time com chuva teleguiada é um ATAQUE ESPECIAL**, não o tiro normal. Kills com menos de 2,5 s entre elas encadeiam **combo** (`COMBO xN` no ecrã, bónus de especial 10×N e hit-stop maior); cada baixa **enfurece os sobreviventes** (tiro 10 % mais rápido, mínimo 0,5 s). Segurar o botão ativa o bullet time; soltar dispara 5 mísseis teleguiados (um de cada vez, com intervalo) nos inimigos mais próximos, com curva limitada e sem ricochete (1 acerto e somem). Consome uma barra (100 no máximo, custo 50), não consome munição. **A barra recarrega principalmente matando inimigos** (+25 por kill) e um pouco com o tempo (1,0/s).
5. **Sistema de multi-armas faz parte do core.** Há um arsenal; cada arma (exceto a padrão) tem munição limitada e **some do arsenal quando a munição acaba**. A **pistola** é a arma padrão, tem munição ilimitada, ocupa sempre o índice 0 do arsenal e nunca sai.
6. **Nem todas as armas entram no core.** Só algumas, que cobrem tipos de comportamento diferentes (pistol, SMG, magnum). O sistema é orientado a dados: adicionar uma arma é criar um `.tres`. Foguetes, lasers e bombas incendiárias dependem de mecânicas ainda inexistentes (projétil propulsionado, raio, fogo).
7. **HUD de arma é um círculo** com o ícone da arma e uma **borda dinâmica** do pente (`INF` na pistola, `...` a recarregar, `pente/reserva` nas outras). **Tocar/clicar no círculo troca de arma.**
8. **Identidade visual**: silhuetas pretas simples sobre fundos coloridos contrastantes. Geometria simples = baixo custo de performance em mobile.
9. **Placeholders atuais**: player, inimigo e balas usam formas primitivas do Godot. Os botões touch são círculos gerados por `GradientTexture2D` com texto, os ícones das armas são SVGs simples e **os sons são sintetizados por código** (provisórios). Nenhum modelo 3D, textura ou áudio final foi importado.
10. **Explosivos e objetos especiais fazem parte do core (o mecanismo, não o conteúdo).** O que entrou: dano em área genérico com "equipa" (quem fere quem), projétil com arco, barril explosivo e um **arsenal de explosivos orientado a dados** (`ExplosiveData`), separado do arsenal de armas. Variedade de itens (fumaça, flash, minas, incendiárias…) e inimigos específicos esperam. Cada novo explosivo deve ser só um `.tres`, não uma reescrita; nada no Player assume que "explosivo = granada".
11. **O arsenal de explosivos é separado do arsenal de armas.** Poucas unidades por tipo (granada máx. 3, dinamite máx. 2), botão próprio (tecla G / botão touch), troca de tipo por tecla X ou chip ao lado do botão, e **não usam o círculo da arma**. A granada é o explosivo padrão (índice 0, nunca sai do arsenal, fica translúcida a 0); os outros tipos somem quando chegam a 0, como as armas.
12. **Contrato de dano por "equipa" nas explosões:** `Explosion.PLAYER` fere inimigos e barris (não o player), `ENEMY` fere o player e barris (não inimigos), `NEUTRAL` fere todos (barris). O `take_damage(int)` continua com um só argumento; a equipa é decidida na explosão. É a base para fogo amigo e reféns. **Fogo amigo:** cada `ExplosiveData` tem `friendly_fire` (true por omissão): o player lança com `NEUTRAL` quando true (fere inimigos, barris **e o próprio player**) e com `PLAYER` quando false. O barril é sempre `NEUTRAL` e fere o player.
13. **"Game feel" faz parte do core:** matar recarrega o especial, tremor de câmara, hit-stop ao matar, flash de cano, faíscas, explosão de partículas e sons por código.
14. **Explosivos arremessáveis são orientados a dados**, como as armas: `ExplosiveData` (Resource) guarda nome, cor, ícone, cena do projétil, quantidade máxima/inicial, quantas unidades um pickup dá, cooldown, velocidades do arremesso (automático e limites da mira manual), `gravity_scale`, pavio, raio, dano, `impact_detonate` e `friendly_fire`. O projétil (`grenade.gd`) lê o `data` antes de ser usado; sem `data` (inimigo granadeiro) usa os próprios exports.
15. **Mira manual do explosivo: automático por omissão, arrasto opcional.** Toque rápido (ou tecla G) = lançamento automático. Segurar e arrastar o botão = mira manual: bullet time leve (0,3x), trajetória tracejada até ao primeiro impacto e círculo com o raio real da explosão. A direção do arrasto é a direção do lançamento (não é estilo fisga) e a distância arrastada define a força (entre `min_aim_speed` e `max_aim_speed`). **Magnetismo:** se um inimigo ou barril estiver a menos de 14° da direção, o ângulo corrige para a trajetória passar pelo centro dele (mesma velocidade; arco baixo ou alto, o mais próximo). **Cancelar:** depois de arrastar para fora, voltar ao centro do botão cancela sem gastar o explosivo.
16. **Layout do botão do explosivo:** ancorado em (0,745, 0,62), acima do SALTO e longe do ESPECIAL. O anterior, em (0,93, 0,50), sobrepunha-se ao ESPECIAL (visível no print do ecrã). A área de toque é 1,3x o desenho.

17. **Mira manual do especial (pacote 11):** o ESPECIAL continua "segurar = bullet time, soltar = disparo". Sem arrastar, o tiro usa a auto-mira. Segurar e arrastar (a partir de onde o dedo tocou o botao) define a direcao do tiro (nao e fisga), com preview tracejado dos ressaltos e dos inimigos atravessados e magnetismo (10 graus) em inimigos e barris. Voltar a zona morta cancela: nao dispara nem gasta a barra. O tiro normal continua com auto-mira. Implementado em `scripts/ui/special_aim_hud.gd` (criado por codigo pelo Player; reivindica o dedo que apertou o ESPECIAL via `touch_special_held`, por isso nao depende da posicao do botao) e em `player.gd` (`special_aim_dir`, `special_aim_cancel`, `special_aim_holding`, `set_special_aim()`, `clear_special_aim()`; `_spawn_bullet` aceita direcao manual). Sem teste em Godot nem em dispositivo.
17. **Mira manual do tiro (pacote 11; desde então 100 % manual, sem auto-mira):** segurar o TIRO e arrastar (a partir de onde o dedo tocou) define a direcao do tiro (nao e fisga) e a rajada continua enquanto o dedo estiver em cima, com preview tracejado ate a primeira parede (atravessando o que a arma atravessa) e magnetismo (10 graus) em inimigos e barris. Sem arrasto sai na horizontal ou na direção memorizada; voltar a zona morta volta a horizontal/memória. Sem bullet time. Implementado em `scripts/ui/fire_aim_hud.gd` (criado por codigo pelo Player; reivindica o dedo que apertou o TIRO via `touch_fire_held`, por isso nao depende da posicao do botao) e em `player.gd` (`fire_aim_dir`, `fire_aim_holding`, `set_fire_aim()`, `clear_fire_aim()`; `_spawn_bullet` aceita direcao manual). Sem teste em Godot nem em dispositivo.
18. **Mira que fica e primeiro tiro (pacote 12):** a ultima direcao arrastada no TIRO continua a valer para os toques seguintes durante `fire_aim_memory_time` (1,5 s; cada tiro renova o tempo), com uma linha curta a mostrar a direcao memorizada. Expira com o tempo, ao trocar de arma, ao usar o especial (sem preview) ou ao voltar o dedo a zona morta (horizontal). Para o arrasto ter tempo de definir a direcao, o primeiro tiro de um toque novo espera `fire_first_shot_delay` (0,08 s); um toque mais curto dispara uma vez ao soltar. Ambos os valores sao `@export` no Player (grupo "Mira manual do tiro"). Sem teste em Godot nem em dispositivo.
19. **Sniper com o mesmo gesto do tiro (sem gesto novo):** arma com `manual_aim = true` (`resources/weapons/sniper.tres`: 5 balas, cooldown 1,0 s, dano 4, pierces 2, `aim_range` 25 m). Reutiliza o arrasto do TIRO (`fire_aim_hud.gd`): fica em mira enquanto segura (câmara com look-ahead, **sem slow-motion** de propósito — jogo de ação, ritmo sempre rápido) e dispara **sempre ao soltar**: com arrasto vai na mira, sem arrasto vai na horizontal (sem auto-mira em nenhum caso). O disparo é **hitscan** (raycast do `Muzzle` na direção da mira, atravessa inimigos/barris até `pierces`, com traçador visual) em vez de projétil, para balas rápidas não saltarem inimigos finos entre ticks. O alcance útil é o `aim_range` **cortado no limite do ecrã** (`AutoAim.scope_end`, com margem): o tiro e a linha usam o mesmo corte, por isso a mira nunca sai do ecrã nem mente. A linha de mira é um `MeshInstance3D` fino sem sombreamento até ao primeiro obstáculo (tom fraco depois do primeiro inimigo; apagada no cooldown) e usa o mesmo raycast do tiro. A câmara avança `scope_look_ahead` (4 m) na direção da mira com `scope_zoom` (2x: distância 7 → 14, campo de visão 2x mais amplo) via `look_ahead`/`distance_offset` no `camera_follow.gd` (suavizados, limitados para o player não sair do ecrã). No teclado, soltar J dispara na horizontal. Sem teste em Godot nem em dispositivo.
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
│   │       ├── enemy_grenadier.tscn
│   │       └── enemy_sniper.tscn
│   ├── bullet/
│   │   └── bullet.tscn              # Area3D - bala do player
│   ├── weapons/
│   │   ├── weapon_pickup.tscn       # Area3D - cubo amarelo que entrega uma arma
│   │   └── grenade.tscn             # RigidBody3D - projetil explosivo arremessavel (player e inimigos)
│   ├── pickups/
│   │   ├── health_pickup.tscn       # esfera vermelha, cura 2
│   │   ├── ammo_pickup.tscn         # cilindro laranja, repoe 50% da reserva
│   │   ├── grenade_pickup.tscn      # esfera verde, +2 grenades (entrega o explosivo padrão)
│   │   ├── explosive_pickup.tscn    # cilindro; entrega o ExplosiveData configurado (padrão: dynamite)
│   │   ├── smg_pickup.tscn          # weapon_pickup pré-configurado (SMG)
│   │   ├── magnum_pickup.tscn       # weapon_pickup pré-configurado (Magnum)
│   │   ├── shotgun_pickup.tscn      # weapon_pickup pré-configurado (Shotgun)
│   │   └── sniper_pickup.tscn       # weapon_pickup pré-configurado (Sniper)
│   ├── kit/                         # KITS grey-box (etapa 3): só para o editor, nunca instanciar
│   │   ├── kit_catalog.tscn         # catálogo: um de cada peça (inimigos, pickups, props, blocos)
│   │   ├── kit_block.tscn           # bloco 4×1,2
│   │   ├── kit_platform.tscn        # plataforma 4×0,4
│   │   ├── kit_wall.tscn            # parede 0,5×8
│   │   ├── kit_cover.tscn           # muro 0,5×3,5
│   │   └── kit_roof.tscn            # teto 9×0,4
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
│   │   ├── bullet.gd                # tiro normal (projétil com ricochete)
│   │   └── homing_bullet.gd         # míssil do ESPECIAL (persegue com curva limitada)
│   ├── weapons/
│   │   ├── weapon_data.gd           # class_name WeaponData (Resource)
│   │   ├── weapon_pickup.gd
│   │   └── grenade.gd               # projetil generico de explosivo arremessavel (nome historico)
│   ├── explosives/
│   │   ├── explosive_data.gd        # class_name ExplosiveData (Resource)
│   │   └── explosive_pickup.gd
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
│   │   └── explosive_hud.gd         # botao do explosivo, mira por arrasto, chip de troca (criado por codigo)
│   └── game/
│       └── game_manager.gd
├── resources/
│   ├── weapons/
│   │   ├── pistol.tres              # padrao, municao ilimitada
│   │   ├── smg.tres                 # 60 balas, cadencia alta
│   │   ├── magnum.tres              # 12 balas, dano 3, atravessa 1 inimigo
│   │   ├── sniper.tres              # 5 balas, dano 4, atravessa 2, manual_aim (hitscan)
│   │   └── shotgun.tres             # 10 balas, 6 projeteis em leque
│   │   └── icons/ (pistol.svg, smg.svg, magnum.svg)
│   └── explosives/
│       ├── grenade.tres             # padrao: max 3, pavio 1,5 s, raio 3, dano 3, explode por impacto
│       ├── dynamite.tres            # max 2, pavio 2,5 s, raio 4,5, dano 5, so explode pelo pavio
│       └── barrel.tres              # barril: so raio 3,5 e dano 4 valem
├── models/          # VAZIO - reservado para .glb/.fbx
├── textures/        # VAZIO
└── audio/           # VAZIO (os sons atuais sao gerados por codigo em fx.gd)
```

Na cena `main.tscn` a árvore é: Main → WorldEnvironment, DirectionalLight3D, Floor, Player, CameraRig (Camera3D), Enemy, TouchControls, GameManager, HUD e **WeaponHUD**, mais um **Barrel** de teste e o nível **`TestArena`** (`scenes/levels/test_arena.tscn`, instanciado). O TestArena é o nível de teste do core: 3 plataformas em alturas diferentes (topos a 1,2 / 2,6 / 4,0 m: salto simples, duplo e mira vertical), paredes laterais, muro de cobertura, teto (grenades e cobertura vertical), 6 inimigos das 5 variantes (gunner na P2, grenadier na P3, rusher, sentinel, gunner atrás do muro e **sniper num ninho alto** em x=-11, inalcançável a salto: só se resolve à distância), 2 barris (um na P1, um atrás do muro), pickups de vida/munição/dynamite e pickups de magnum, SMG, **shotgun** (chão, x=-1) e **sniper** (a sniper fica na P3, como prémio pela escalada) e 1 **refém** no fogo cruzado (x=13).

---

## Controles

| Ação | Teclado / mouse | Touch |
|---|---|---|
| Mover | A/D ou setas | botões `<` e `>` (canto inferior esquerdo) |
| Pular (duplo) | W, seta cima ou espaço | botão `SALTO` |
| Atirar (segurar = rajada; sniper = segurar mira, soltar dispara) | **botão esquerdo do rato** segurado + mira no cursor, ou tecla **J** (o clique só dispara se começar fora da UI: círculo da arma, botão do explosivo e botões touch são só UI) | botão `TIRO` + arrasto (sem arrasto = horizontal; sniper dispara sempre ao soltar) |
| Recarregar | tecla **R** (no touch é automática ao esvaziar o pente) | automática |
| Especial (segurar = bullet time, soltar = salva teleguiada) | tecla **Q** ou botão direito do rato | botão `ESPECIAL` |
| Trocar de arma | **scroll do rato**, teclas **1–5** ou **E** | tocar no círculo da arma (canto superior direito) |
| Lançar explosivo | tecla **G** ou **F** | botão do explosivo (acima do `SALTO`): toque rápido = automático; segurar e arrastar = mira manual (voltar ao centro cancela) |
| Trocar de explosivo | tecla **X** | chip `<>` ao lado do botão (só aparece com 2+ tipos) |

- A ação `shoot` está mapeada **só para a tecla J** (o clique do mouse foi removido de propósito: com o toque emulado por mouse, clicar num botão touch também disparava o tiro).
- As ações `special` (Q / botão direito), `next_weapon` (E), `next_explosive` (X) e `grenade` (G, lança o explosivo atual) são **registradas por código** em `player.gd` (`_ensure_actions()`), não no `project.godot`.
- O botão do explosivo é criado por código (`explosive_hud.gd`) e **não faz parte do `touch_controls`**. O `anchor` é (0,745, 0,62), acima do SALTO; a posição **ainda não foi conferida em dispositivo**: se colidir com outro botão, ajustar o `anchor` no script.
- No editor, a mira por arrasto funciona com clique e arrasto do rato no botão (`emulate_touch_from_mouse`).

---

## Arquitetura e fluxo de dados

### Grupos (Godot Groups)
- `"player"` — adicionado ao Player em `_ready()`
- `"enemy"` — adicionado ao Enemy em `_ready()`
- `"explosive"` — adicionado aos barris em `_ready()`; balas e explosões os tratam como alvo
- `"camera_rig"` — adicionado ao `camera_follow.gd`; o `Fx.shake` procura a câmara por aqui
- `"hostage"` — reféns (`hostage.gd`); balas, sniper, mísseis e explosões matam-nos (fogo amigo = derrota)

Balas identificam alvo por `is_in_group(...)`. Pickups checam `is_in_group("player")`.

### Sinais — comunicação desacoplada
- `Player.health_changed(current, max)` → `hud.gd`
- `Player.special_changed(current, max)` → `weapon_hud.gd`
- `Player.weapon_changed(weapon: WeaponData, ammo: int)` → `weapon_hud.gd` (`ammo = -1` = ilimitada)
- `Player.explosives_changed(data, count, max_count, types)` → `explosive_hud.gd` (`data` é o `ExplosiveData` atual; `types` é o nº de tipos no arsenal; o HUD mostra o chip de troca quando `types > 1`)
- `Player.died` → `game_manager.gd`
- `GameManager.enemy_count_changed(remaining)`, `game_over`, `game_won` → `hud.gd`
- Inimigos usam `tree_exited` para o `game_manager.gd` contar mortes.

**Detalhe importante:** os sinais iniciais do Player saem no `_ready()`, antes de a HUD se conectar. Por isso a HUD chama `player.emit_hud_state()` logo após conectar. A HUD de explosivo é diferente: é filha do Player (criada no `_ready` dele, **depois** de o arsenal de explosivos estar montado) e lê `current_explosive()` ao nascer.

### Classes globais (`class_name`)
`WeaponData`, `ExplosiveData`, `AutoAim`, `Fx`, `Explosion`. Se o Godot disser "Identifier not declared", o registo de classes está desatualizado: fechar o editor, apagar `.godot/global_script_class_cache.cfg` (ou rodar `clean_godot_cache.ps1`) e reabrir. O `aplicar_explosivos.ps1` já apaga esse cache, porque `ExplosiveData` é uma classe nova.

### Input Actions (`project.godot`)
`move_left`, `move_right`, `jump`, `shoot` (tecla J). As ações `special`, `next_weapon`, `next_explosive` e `grenade` são criadas por código.

### Configurações de projeto relevantes (`project.godot`)
- `[display]`: janela 1152x648, `stretch/mode = canvas_items`, `stretch/aspect = expand`, `handheld/orientation = 4` (paisagem com sensor).
- `[input_devices]`: `emulate_touch_from_mouse = true` e `emulate_mouse_from_touch = false` (senão qualquer toque em botão disparava `shoot` no Android).

---

## Detalhamento por script

### `scripts/player/player.gd`
Controla: movimento horizontal (teclado + `touch_direction`), **salto duplo** (`max_jumps = 2`; cair de uma borda sem pular gasta o primeiro salto), gravidade, eixo Z travado (`locked_z`), vida, arsenal de armas, tiro, especial e explosivos.

**Exports no Inspector (nó `Player`):**
- grupo **Mira manual do tiro**: `fire_first_shot_delay` (0,08), `fire_aim_memory_time` (1,5)
- grupo **Explosivos**: `default_explosive` (vazio carrega `grenade.tres`), `starting_extra_explosives` (**só para testes**: tipos que o player já começa a ter, com a quantidade máxima), `explosive_aim_time_scale` (0,3: bullet time leve ao mirar). Os valores de cada tipo (quantidade, cooldown, velocidades, pavio, raio, dano, fogo amigo) vivem no `ExplosiveData`, não no Player.
- grupo **Armas**: `default_weapon` (vazio carrega `pistol.tres`), `starting_extra_weapons` (**só para testes**: armas que o jogador já começa a ter, com munição cheia)
- grupo **Especial (Bullet Time)**: `bullet_time_scale`, `special_max`, `special_cost`, `special_regen_per_second` (1,0), `special_missiles` (5), `special_missile_damage` (2), `special_missile_speed` (20), `special_homing_turn` (6), `special_salvo_interval` (0,09)

**Tiro básico:** segurar dispara em rajada respeitando o `fire_cooldown` da arma atual; bloqueado durante o especial. A direção vem de `_current_fire_dir()` (arrasto atual, memória de 1,5 s ou horizontal) a partir do `Muzzle`; sem auto-mira. A bala é configurada **antes** do `add_child` (velocidade, dano, ricochetes, atravessar) e recebe `set_aim_direction(Vector3)` depois.

**Arsenal:** `arsenal: Array[WeaponData]` e `ammo: Dictionary`. O índice 0 é sempre a pistola.
- `add_weapon(weapon, equip = true)`: adiciona e equipa; se já tem a arma, reabastece pente e reserva. Armas ilimitadas são ignoradas. Pente vazio com reserva recarrega sozinho (no PC, `R` força); pente e reserva a zero tiram a arma e voltam à pistola. Trocar de arma ou morrer cancela a recarga.
- `next_weapon()` / `request_next_weapon()`: próxima arma (tecla E ou toque no círculo).
- Ao chegar a 0 de munição, `_remove_weapon()` tira a arma e volta para a pistola.
- `add_ammo_fraction(fraction) -> bool`: reabastece uma fração da **reserva** (`max_ammo`) de cada arma limitada (o pente atual não mexe); devolve `false` se nada mudou (o item não é gasto).

**Especial (Bullet Time):** segurar ativa via `Engine.time_scale` (interpolado em `_process()`, com `physics_ticks_per_second` compensado). Só ativa na transição "não pressionado → pressionado" e com barra suficiente. Soltar monta a salva (`_start_salvo`: até `special_missiles` inimigos vivos mais próximos em qualquer direção, repetindo os mais próximos se houver menos; sem inimigos, leque para a frente) e dispara um míssil de cada vez (`_fire_homing`, com `lock_on`). Não gasta munição. `add_special(amount)` é chamado pelo inimigo ao morrer. Morrer cancela o bullet time.

**Explosivos (arremessáveis):** estado em `explosive_arsenal: Array[ExplosiveData]`, `explosive_counts: Dictionary` e `explosive_index`; o índice 0 é sempre o explosivo padrão (nunca sai). No `_ready` o Player monta o arsenal (padrão com `start_count` + `starting_extra_explosives` cheios) e só depois cria `explosive_hud.gd` como filho.
- `current_explosive()`, `explosive_count(data)`, `get_explosive_origin()` (muzzle + 0,3 m; usado também pelo preview da mira).
- `request_throw()` (tecla G ou botão) e `_handle_explosives(delta)`: respeita `data.cooldown` e a quantidade.
- `throw_explosive(data)`: instancia `data.projectile_scene` (vazio = `grenade.tscn`), define **antes** do `add_child` `g.data`, `g.source` (`NEUTRAL` se `friendly_fire`, senão `PLAYER`) e `g.thrower`; a posição e a velocidade **depois**. Automático: `facing * throw_speed + velocity.x * 0.5` na horizontal e `throw_up` na vertical. Manual: usa a velocidade vinda do arrasto e vira o personagem para esse lado. Um tipo que não seja o padrão é removido ao chegar a 0.
- `throw_explosive_with_velocity(vel)` (mira manual: pede o lançamento e respeita o cooldown; se o cooldown não estiver pronto o pedido é descartado) e `set_explosive_aiming(on)`.
- `add_explosive(data, amount = -1) -> bool`: usado pelos pickups; devolve `false` se esse tipo já está cheio; um tipo novo é equipado. `next_explosive()` / `request_next_explosive()` (tecla X ou chip).
- Compatibilidade: `add_grenades(n)` entrega o explosivo padrão (usado por `pickup.gd`) e `request_grenade()` chama `request_throw()`.

**Vida:** `take_damage(amount)` (som e tremor fortes), `heal(amount) -> bool` (devolve `false` se vida cheia ou morto).

**Game feel no player:** flash de cano, som e tremor a cada tiro (proporcional ao dano da arma), tremor e som no especial e ao levar dano; `hit_stop(duration)` congela o tempo por instantes (ver ponto de atenção).

**Ponto de atenção:** `Engine.time_scale` é global — afeta UI, inimigos, animações e timers. É intencional, mas qualquer sistema que não deva desacelerar precisa de tratamento (`process_mode = PROCESS_MODE_ALWAYS`, delta real como o `weapon_ring.gd` e o `camera_follow.gd`, ou timers com `ignore_time_scale` como o `Fx`). O hit-stop usa `time_scale = 0.05` por ~50 ms reais e **não** recalcula `physics_ticks_per_second` nesse intervalo. A mira manual do explosivo também reduz o tempo: em `_process`, `target_scale = explosive_aim_time_scale` quando `explosive_aiming` (sem especial ativo e com o player vivo). O HUD só chama `set_explosive_aiming()`; **não escreve** no `Engine.time_scale`, porque o `_process` do Player o sobrescreveria.

### `scripts/player/auto_aim.gd` (`class_name AutoAim`)
Helpers de mira (o tiro do player já não usa auto-mira).
- `aim_point(body) -> Vector3`: centro do `CollisionShape3D` filho (ou 1 m acima da origem). Usado pelos inimigos, pelos mísseis teleguiados e pelo magnetismo da mira manual (esse agarra inimigos **e** barris).

### `scripts/player/camera_follow.gd`
`extends Node3D` (serve para Camera3D ou rig). Exports: `target` (**setar no Inspector**; sem ele procura o grupo `player`), `camera_height` (1,8), `camera_distance` (**7**, antes 10; menor = mais perto), `follow_speed` (6), `shake_max_offset` (0,4), `shake_decay` (3), `look_ahead_limit` (4; 2), `look_smooth` (5). O Player escreve `look_ahead` (XY, metros) e `distance_offset` (recuo, da sniper via `scope_look_ahead`/`scope_zoom`); ambos suavizados com delta real e com o `look_ahead` limitado para o player não sair do ecrã. `add_shake(strength)` acumula "trauma" que decai; o seguimento usa delta real (não pesa no bullet time).

### `scripts/weapons/weapon_data.gd`
`class_name WeaponData`, um `Resource` com: `display_name`, `icon`, `max_ammo` (negativo = ilimitada), `fire_cooldown`, `damage`, `bullet_speed`, `pierces`, caçadeira (`pellets` 1, `spread_deg` 0), knockback (`knockback_force` 0) e mira manual da sniper: `manual_aim` (false), `aim_range` (25 m), `aim_snap_deg` (8°), `scope_look_ahead` (4 m), `scope_zoom` (1,3x). Método `is_unlimited()`.

| Arma | Munição | Cooldown | Dano | Vel. bala | Atravessa | Mira |
|---|---|---|---|---|---|---|
| Pistol | — (ilimitada, sem pente) | 0.28 s | 1 (KB 1) | 26 | 0 | rajada manual |
| SMG | 30 / 90 | 0.07 s | 1 (KB 0.5) | 30 | 0 | rajada manual, recarga 1.1 s |
| Magnum | 6 / 18 | 0.45 s | 3 (KB 5) | 36 | 1 | rajada manual, recarga 1.4 s |
| Sniper | 5 / 10 | 1.0 s | 4 (KB 8) | 60 (hitscan, não usa) | 2 | manual ao soltar, hitscan, recarga 1.8 s |
| Shotgun | 4 / 12 | 0.9 s | 1 × 6 (KB 7) | 22 | 0 | 6 projéteis em leque de 24° (1 do pente/disparo), recarga 1.5 s |

### `scripts/weapons/weapon_pickup.gd` e `scenes/weapons/weapon_pickup.tscn`
`Area3D` (cubo amarelo) com `@export var weapon: WeaponData`. Ao um corpo do grupo `player` entrar, chama `add_weapon(weapon)` e se remove. Não foi alterado.

### `scripts/weapons/grenade.gd` e `scenes/weapons/grenade.tscn`
`RigidBody3D` (esfera): **projétil genérico de explosivo arremessável** (o nome é histórico). Gravidade, ricochete (`PhysicsMaterial`: bounce 0,45, atrito 0,9), rotação só no plano 2D e eixo Z travado. Exports (valores padrão quando não há `data`): `fuse_time` (1,5 s), `blast_radius` (3), `blast_damage` (3), `impact_detonate` (explode ao tocar num alvo ou num barril). `source`, `thrower` e `data` são definidos por quem lança **antes** do `add_child`; a granada ignora colisão com quem a lançou.
- **`data: ExplosiveData` (opcional):** se existir, o `_ready` sobrepõe `fuse_time`, `blast_radius`, `blast_damage`, `impact_detonate` e `gravity_scale`. O inimigo granadeiro não define `data` e continua com os exports.
- **Detonação por impacto:** `from_player = source == PLAYER` ou `thrower` é do grupo `player` (assim a granada do player, com `source = NEUTRAL` por causa do fogo amigo, ainda explode ao tocar num inimigo). `hit_player` só vale para `source == ENEMY`. Barris detonam sempre.
- Ao explodir chama `Explosion.detonate`. Uma cena de projétil própria (`projectile_scene`) precisa ter `data`, `source` e `thrower` (o mais simples é herdar de `grenade.gd`).

### `scripts/explosives/explosive_data.gd` (`class_name ExplosiveData`)
`Resource` com os dados de um tipo de explosivo (equivalente do `WeaponData`). Campos: `display_name`, `icon` (ainda não usado pela HUD), `color` (botão e pickup), `projectile_scene`; **Quantidade:** `max_count`, `start_count` (só vale para o explosivo padrão), `pickup_amount`, `cooldown`; **Arremesso:** `throw_speed`, `throw_up` (automático), `min_aim_speed`, `max_aim_speed` (mira manual), `gravity_scale`; **Explosão:** `fuse_time`, `blast_radius`, `blast_damage`, `impact_detonate`, `friendly_fire`.

| Explosivo | Máx. | Cooldown | Arremesso auto | Pavio | Raio | Dano | Impacto |
|---|---|---|---|---|---|---|---|
| Grenade | 3 | 0,6 s | 12 / 8 | 1,5 s | 3 | 3 | sim |
| Dynamite | 2 | 1,0 s | 9 / 6 | 2,5 s | 4,5 | 5 | não |
| Barrel (`barrel.tres`, não se atira) | — | — | — | — | 3,5 | 4 | sim |

### `scripts/explosives/explosive_pickup.gd` e `scenes/pickups/explosive_pickup.tscn`
`Area3D` (cilindro, flutua e gira) com `@export var explosive: ExplosiveData` (a cena vem com a dinamite) e `amount` (-1 = usa `pickup_amount`). Checa os corpos dentro todo frame e **só é consumido se `add_explosive` devolver `true`** (tipo cheio deixa o item no chão). Colorido pelo `explosive.color`.

### `scripts/combat/explosion.gd` (`class_name Explosion`)
`Explosion.detonate(tree, pos, radius, damage, source, ignore = [])`: efeito visual/sonoro (`Fx.explosion`) e dano aos alvos dentro do raio **com linha de visão** (raycast do centro ao alvo; tapado = sem dano), com queda de 100 % (centro) a 50 % (borda). `source`: `PLAYER` (0), `ENEMY` (1), `NEUTRAL` (2). **Reféns entram sempre**, qualquer que seja a fonte. Quem explode passa o próprio RID em `ignore`. Alvos precisam de `take_damage(int)`.

### Reféns (`scripts/hostage/hostage.gd`, `scenes/hostage/hostage.tscn`)
Core v1 do "fogo amigo = derrota" (Johnny Trigger): `StaticBody3D` branco, parado, grupo `"hostage"`. Qualquer dano (bala, sniper, míssil, explosão) mata-o → `died` → derrota imediata ("Refém atingido!"). Balas param nele (sem atravessar/quicar); a sniper e os previews param a linha nele como aviso. Ganhar com reféns dá "Vitória! Refém salvo!". Limites v1: reféns não se mexem nem seguem o player; o fogo inimigo ignora-os. O TestArena tem 1 no fogo cruzado (x=13, entre o muro e o gunner).

### `scripts/props/explosive_barrel.gd` e `scenes/props/barrel.tscn`
`StaticBody3D` no grupo `explosive`. Exports: `data` (vazio = `barrel.tres`), `health` (1), `blast_radius` (3,5), `blast_damage` (4), `chain_delay` (0,12 s). Raio e dano vêm do `ExplosiveData` (só esses + fogo amigo valem para o barril; resto do `.tres` a zeros); vida e atraso são do barril. Explode com bala, granada ou outra explosão (`NEUTRAL`: fere também o player). **Pisca em branco durante o `chain_delay`** para a cadeia ser visível antes de explodir.

### `scripts/pickups/pickup.gd` e cenas em `scenes/pickups/`
`Area3D` com `kind`: `HEALTH` (`amount` = pontos de vida, 2), `AMMO` (`amount` = fração da munição máxima, 0,5), `GRENADE` (`amount` = unidades, 2; chama `add_grenades()`, que entrega o explosivo padrão). Flutua e gira. Checa quem está dentro todo frame e **só é consumido se o player aproveitar** (vida cheia, só pistola ou granadas cheias deixam o item no chão). Toca som ao coletar.

### `scripts/bullet/bullet.gd`
Usa `Vector3` para direção e um `RayCast3D` filho para detectar superfícies antes de mover (ricochete via `direction.bounce(normal)`). Configurada pelo Player **antes do `add_child`**: `bullet_speed`, `damage`, `max_bounces`, `max_pierces` (contadores independentes). `set_initial_direction(float)` continua a existir; a auto-mira usa `set_aim_direction(Vector3)`. **Barris (`explosive`) são alvos**, não parede. Ao acertar: faísca e som.

### `scripts/bullet/homing_bullet.gd` e `scenes/bullet/homing_bullet.tscn`
Míssil laranja do ESPECIAL (`Area3D`, esfera 0.12): persegue o alvo com curva limitada (`turn_rate`), configurado **antes** do `add_child` (`speed`, `damage`, `turn_rate`, `shooter_rid`) e alvo via `lock_on()` depois. Sem alvo válido voa reto. Raycast à frente anti-tunelamento + `body_entered` de reserva; 1 acerto e some (inimigos, barris e paredes; ignora o player). Está no pré-aquecimento (`warmup.gd`).

### `scripts/enemy/enemy.gd`
`extends CharacterBody3D`, IA por estados (a raiz do `enemy.tscn` precisa ser `CharacterBody3D`):
- **IDLE:** parado, ou patrulha se `patrol_distance > 0`. Vê o player (distância + raycast de linha de visão) → ALERT.
- **ALERT:** pausa de reação (`reaction_time`) virado para o player.
- **COMBAT:** mantém distância (`preferred_range` ± `range_tolerance`), atira em rajadas, mira no player com altura (`aim_at_player`, `aim_max_angle`) e, se `grenade_cooldown > 0`, lança granadas entre `grenade_min_range` e `grenade_max_range` (arco calculado até o player; primeira granada com meio cooldown de atraso).
- **SEARCH:** perdeu o player de vista por `lose_sight_time`; vai à última posição conhecida e volta a IDLE.
- Levar tiro alerta o inimigo mesmo fora da visão. Tem gravidade e Z travado. A referência ao player é obtida de forma preguiçosa (resolve o problema de o player nascer depois).
- **Knockback com hit-stun (`apply_knockback(dir, force)`):** empurra na direção do tiro com pop para cima e atordoa 0,18 s (desliza sem andar nem atirar). Chamado por balas, sniper e mísseis do player; barris e refém (estáticos) ignoram. O fogo inimigo **não** empurra o player.
- **Hitscan (`hitscan = true`, só a sniper):** em vez de projétil, raycast instantâneo do muzzle na direção da mira (dano `bullet_damage`, atravessa barris até `hitscan_pierces`, para em paredes, sem fogo amigo entre inimigos), com **linha de mira vermelha só na janela de perigo** (últimos `aim_warn_time` 0,8 s antes do tiro; invisível o resto do tempo). Exports de dano/velocidade da bala (`bullet_damage` 1, `bullet_speed` 14) valem para as variantes de projétil.
- Valores base: `max_health` 3, `vision_range` 10, `attack_range` 9, `preferred_range` 6, `move_speed` 2,5, `reaction_time` 0,45, `fire_cooldown` 1,5, `burst_count` 1, `lose_sight_time` 2.
- `tint` (cor da variante), `special_reward` (**25**), `drop_chance` (0,35) e `drop_scenes` (vazio = vida e munição padrão). Ao morrer: explosão de partículas, som, tremor, hit-stop, recompensa de especial e possível drop (adicionado de forma diferida, pois a morte ocorre dentro de callback de física).
- Flash vermelho ao tomar dano (0,15 s) e **barra de vida sobre a cabeça** (dois quads opacos com billboard, verde → amarelo → vermelho; só aparece depois do primeiro dano). **Marca de alerta** (`Label3D` de tamanho fixo): **"!"** amarelo em ALERT (desconfiado, viu o player ou levou tiro) e **"?"** azul em SEARCH. Morre com `queue_free()`. O código da bala assume `take_damage(int)`.

**Variantes** (cenas herdadas em `scenes/enemy/variants/`, só mudam valores):

| Variante | Comportamento | Vida | Cor |
|---|---|---|---|
| `enemy_gunner` (Atirador) | parado, rajada de 3, alcance longo | 2 | vermelho escuro |
| `enemy_rusher` (Perseguidor) | rápido, aproxima-se até ~2,5 m, reação rápida | 2 | azul escuro |
| `enemy_sentinel` (Sentinela) | patrulha 4 m, rajada de 2 | 4 | verde escuro |
| `enemy_grenadier` (Granadeiro) | lança granada a cada 4 s (4–10 m) | 3 | laranja escuro |
| `enemy_sniper` (Sniper) | parado no ninho, **hitscan igual ao do player** (dano 4, pierces 2, para em paredes) a cada 3 s, alcance 18, linha de mira vermelha | 2 | roxo escuro |

### `scripts/enemy/enemy_bullet.gd`
Bala simples (`direction: float` por compatibilidade, ou `set_aim_direction(Vector3)` com altura). Só atinge o player (`damage` 1 por omissão, definido pelo inimigo via `bullet_damage`); some após `lifetime` (3 s). **Não colide com cenário** (atravessa paredes e chão).

### `scripts/fx/fx.gd` (`class_name Fx`)
Efeitos estáticos, sem assets: `shake(tree, strength)`, `sfx(tree, kind, volume_db, pitch)`, `muzzle_flash`, `spark`, `death_burst`, `burst`, `explosion(tree, pos, radius)`, `center(node)` e `warm_up()` (gera os sons no arranque do player). Sons sintéticos provisórios: `shot`, `heavy`, `special`, `hit`, `death`, `hurt`, `pickup`, `boom`. Partículas via `CPUParticles3D`; os timers de limpeza ignoram o `time_scale`.

### `scripts/game/game_manager.gd`
Conta inimigos do grupo `"enemy"` no início (após `await get_tree().process_frame`), decrementa a cada `tree_exited`, declara vitória em 0. Escuta `Player.died` para derrota. `restart_level()` recarrega a cena.

### `scripts/ui/hud.gd`
Atualiza barra de vida, label de vida, contador de inimigos e o painel de fim de jogo com botão de reiniciar.

### `scripts/ui/touch_controls.gd` e `scenes/ui/touch_controls.tscn`
Cinco `TouchScreenButton`: esquerda, direita, salto, tiro e especial, com textura circular (`GradientTexture2D`), cor própria e `Label` filho. Layout responsivo por código (`_layout()` a cada `size_changed`): setas no canto inferior esquerdo; tiro (maior), salto e especial no canto inferior direito. A troca de arma é feita pelo círculo da `weapon_hud`.

### `scripts/ui/weapon_hud.gd`, `weapon_ring.gd` e `scenes/ui/weapon_hud.tscn`
`WeaponHUD` (CanvasLayer) com um `TouchScreenButton` circular e um `Node2D` filho `Ring`, mais uma `ProgressBar` do especial. `weapon_ring.gd` desenha (via `_draw`) fundo, ícone, pente/reserva (`INF`, `...` ou `24/60`) e a **borda dinâmica do pente** (um segmento por bala até 24 balas; arco contínuo acima disso; cor azul/amarelo/laranja/vermelho conforme o pente). Usa delta real.

### `scripts/ui/explosive_hud.gd`
`CanvasLayer` **sem cena**, criado por código pelo Player (substitui o antigo `grenade_hud.gd`). Não usa `TouchScreenButton`: desenha o botão num `Control` filho e trata `InputEventScreenTouch`/`InputEventScreenDrag` em `_input`, com o índice do dedo guardado (multitoque seguro). Exports: `anchor` (0,745, 0,62), `button_radius` (46), `hit_scale` (1,3), `arm_distance` (28 px: a partir daqui conta como mira manual), `dead_zone` (18), `max_drag` (130), `snap_angle_deg` (14), `snap_max_distance` (20), `preview_steps`/`preview_dt`/`preview_dots`, `chip_radius` (17).
- **Estado:** vem do sinal `explosives_changed` (e de `current_explosive()` ao nascer). Mostra o nome (maiúsculas), `xN` e a cor do tipo atual; translúcido a 0. O chip `<>` aparece com `types > 1`.
- **Gestos:** toque rápido chama `player.request_throw()`; arrastar arma a mira (`set_explosive_aiming(true)`), soltar chama `throw_explosive_with_velocity(vel)`; voltar à zona morta cancela.
- **Cálculo:** direção do arrasto + força entre `min_aim_speed` e `max_aim_speed`; **magnetismo** em `enemy` e `explosive` resolvendo o ângulo balístico (arco baixo ou alto) com a gravidade do projeto (`physics/3d/default_gravity` x `gravity_scale`).
- **Preview 3D:** nós reutilizados (22 esferas e um disco de frente para a câmara lateral com o raio da explosão), criados no `current_scene`. A trajetória é integrada passo a passo, com raycast até ao primeiro corpo (o player fica de fora); **ignora ressaltos**.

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
| 7 | `aplicar_mira_granada.ps1` | HUD com mira por arrasto e funções da mira no `player.gd` (6 patches exatos); **exige o 6** |
| 8 | `adicionar_barril_teste.ps1` | instancia `barrel.tscn` no `main.tscn`, entre Player e Enemy (lê as posições do próprio `.tscn`) |
| 9 | `aplicar_dano_proprio_granada.ps1` | export `grenade_self_damage`, `source NEUTRAL` e correção do impacto no `grenade.gd`. **Obsoleto com o 10** (o `friendly_fire` passa a ser do `ExplosiveData`); se for usado, rodar **antes** do 10 |
| 10 | `aplicar_explosivos.ps1` | sistema de explosivos orientado a dados: `ExplosiveData`, `grenade.tres`, `dynamite.tres`, pickup, `explosive_hud.gd` (remove o `grenade_hud.gd`) e arsenal no `player.gd`/`grenade.gd`; opção `-AddTestPickup`; apaga o cache de classes; **exige o 7** |
| 11 | `aplicar_mira_tiro.ps1` | mira manual do tiro por arrasto: `fire_aim_hud.gd` novo e 7 patches no `player.gd`; **exige o 10** |
| 12 | `aplicar_mira_tiro_2.ps1` | mira que fica e atraso do primeiro tiro: `fire_aim_hud.gd` v2 e 6 patches no `player.gd`; **exige o 11** |
| 11 | `aplicar_mira_especial.ps1` | mira manual do especial por arrasto: `special_aim_hud.gd` novo e 8 patches no `player.gd`; **exige o 10** |
| 12 | `aplicar_mira_tiro_2.ps1` | mira que fica e atraso do primeiro tiro: `fire_aim_hud.gd` v2 e 6 patches no `player.gd`; **exige o 11** |

**Como os pacotes recentes funcionam:** cada edição é um "patch" que só é aplicado se o trecho esperado existir exatamente, e é ignorada (idempotente) se o marcador já estiver no ficheiro. Se um trecho não for encontrado, o script avisa com `WARNING` e **não** altera aquele ficheiro. Os pacotes dependem uns dos outros (o 6 exige o 5, o 7 exige o 6 e o 10 exige o 7).

**Notas dos pacotes 7 a 10:**
- Os patches do `player.gd` e do `grenade.gd` são **tudo ou nada**: se um trecho falhar, nenhum dos dois ficheiros é alterado.
- O pacote 10 troca regiões inteiras (exports, funções de granada) em vez de trechos soltos, por isso funciona com o `player.gd` em qualquer estado dos pacotes 7 e 9. Pelo mesmo motivo o pacote 9 deixa de funcionar depois do 10.
- Os blocos de GDScript embutidos no `.ps1` ficam em *here-strings* de aspas simples, que **perdem a última quebra de linha**: ao trocar uma região é preciso devolvê-la no script (num teste isso teria colado `func request_next_weapon` na linha anterior).
- O pacote 8 só escreve ficheiros `.tscn` à mão (ext_resource e nó), antes de `[connection]`/`[editable]` se existirem.

**Validação:** os scripts mais recentes foram testados num projeto mínimo com o Godot 4.6.1 sem interface (`--import` e `--check-only` em todos os `.gd`, mais testes de execução), mas ainda não no projeto real nem em Android. Os pacotes 7 a 10 **não** passaram por essa validação (ver "Estado dos testes").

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
- **Bala com aparência de "cair" após mira inclinada:** a bala não tem gravidade; se arrastares para um alvo acima/abaixo, a direção sai do `Muzzle` para o centro do alvo e o tiro "desce" visualmente. Por aceitar (mira manual mostra a direção real).
- ~~Balas de inimigo atravessavam paredes~~ (corrigido: param em `StaticBody3D` com raycast anti-tunelamento + sobreposição de reserva; a sniper inimiga já parava por ser hitscan).
- **Alcance do arremesso automático (grenade, ~14 m)** pode passar do alvo a curta distância; a mira manual resolve, e os valores ajustam-se no `.tres` (`throw_speed`, `throw_up`).
- **Mira manual do explosivo sem teste.** Assunções a conferir: câmara lateral a olhar para -Z (direita do ecrã = +X; se a mira sair espelhada, é isto); o preview assume a gravidade do projeto x `gravity_scale` e **sem amortecimento linear** (se divergir da granada real, ajustar `gravity_scale` no `.tres`); o arremesso manual ignora o `velocity.x * 0.5` do automático; o preview ignora ressaltos.
- **Posição do botão do explosivo** ((0,745, 0,62)) não conferida em dispositivo, nem a área do chip de troca.
- ~~A auto-mira ignorava barris~~ (resolvido por arrasto: sem auto-mira, o magnetismo agarra barris e a linha mostra o acerto).
- ~~Balas de inimigo não atingiam barris~~ (corrigido: detonam barris, e a explosão `NEUTRAL` pode acertar o próprio atirador).
- ~~A explosão não tinha linha de visão~~ (corrigido: raycast do centro ao alvo; muros e corpos tapam; quem explode exclui-se via `ignore`).
- **Equilíbrio do dano próprio:** com `friendly_fire` ligado, o barrel (dano 4) e a dynamite (dano 5) ferem o player com 5 de vida; a dynamite no centro mata de uma vez. O dano cai de 100 % no centro a 50 % na borda.
- **Pickup de tipo novo equipa-o** automaticamente; apanhá-lo durante uma mira manual muda o tipo no meio do gesto.
- **Explosivos sem ícone:** o campo `icon` existe mas a HUD desenha só texto e cor.
- **Equilíbrio provisório:** recarga do especial (+25 por kill, custo 50; 1,0/s passivo), drops (35 %), valores das variantes e granadas.
- **Performance em telemóveis fracos (medido: 30 fps num Samsung A10, Android 11, 2 GB RAM):** 30 cravados = GPU a falhar os 16,6 ms e o vsync a cair para metade. Há qualidade automática no Android: começa no nível 1 (3D a 70 % via `scaling_3d`, sombras direcionais off, metade das partículas) e, se a média de 4 s ficar abaixo de 50 fps, desce ao nível 2 (3D a 55 %, um quarto das partículas; só desce, nunca sobe). O contador de debug mostra o nível (`45 fps q1`). Teto de 120 ticks/s na física em slow-motion. Se mesmo assim cair, o próximo a cortar é o flash de cano. Contador de FPS só em debug (`GameManager`: `OS.has_feature("debug")`).

---

## O que NÃO existe ainda (próximos passos em aberto)

- **Level design real** com progressão entre zonas (o TestArena já tem 2–3 alturas, paredes e inimigos acima/abaixo, mas é pista de teste, não nível de jogo).
- **Reféns v2:** seguirem o player quando libertos, vários reféns por nível, inimigos a usá-los como escudo.
- **Mais explosivos e itens especiais:** o sistema já aceita tipos novos como `.tres` (hoje granada e dinamite). Fumaça, flash, minas e incendiárias dependem de mecânicas novas (efeitos de estado, projéteis que ficam no chão); escudos também. Idem para **armas que dependem de mecânicas novas** (foguetes, balas explosivas, lasers). Possível arma barata: caçadeira (vários projéteis com dispersão).
- **Level design real** (o TestArena cobre o teste do core, mas não é um nível de jogo: sem progressão, sem portas, sem ritmo de encontros).
- **Linha de visão na explosão:** o dano é por raio e atravessa paredes (barril já lê `ExplosiveData` e já pisca no `chain_delay`).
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
- Dados de explosivos em `Resource` (`ExplosiveData` + `.tres` em `resources/explosives/`); o Player não guarda valores de nenhum tipo de explosivo
- `@export` usado extensivamente para valores ajustáveis no Inspector; variantes de inimigo são cenas herdadas que só mudam esses valores
- Ações de input novas podem ser registradas por código (`InputMap`) para evitar editar o `project.godot`
- Utilitários transversais ficam em classes estáticas com `class_name` (`AutoAim`, `Fx`, `Explosion`)
- Quem lança um projétil configura as propriedades **antes** do `add_child` e a velocidade/posição **depois**
- Efeitos e nós criados dentro de callbacks de física que mexem em física (ex: drops com `Area3D`) usam `call_deferred`
- Tudo o que não deve desacelerar com o bullet time usa delta real (`delta / Engine.time_scale`) ou timers com `ignore_time_scale`
