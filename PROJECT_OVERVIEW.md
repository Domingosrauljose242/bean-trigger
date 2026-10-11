# Bean Trigger — Overview do Projeto

## O que é

Jogo de ação 2.5D para Android, feito em **Godot 4.6 (GDScript)**, combinando o conceito visual/estilo de **Killer Bean** (silhuetas pretas estilizadas, estética noir) com as mecânicas de jogabilidade de **Johnny Trigger** (shooter de plataforma com timing e bullet time).

**Formato técnico:** 2.5D "de verdade" — nós 3D reais (`Node3D`, `CharacterBody3D`), câmera lateral fixa, movimento travado no eixo Z (profundidade), jogabilidade e visual em 2D aparente (estilo Trine / Little Nightmares).

**Plataforma alvo:** Android (controles touch), mas testado no editor do Godot via teclado/mouse durante o desenvolvimento.

**Motor:** Godot Engine 4.6.1.stable, renderer Mobile (não Forward+, por performance em Android).

---

## Decisões de design já tomadas (e por quê)

1. **Controle de movimento é MANUAL** (não autorun como no Johnny Trigger original). O jogador decidiu manter WASD/touch para mover o personagem, abrindo mão da fidelidade total ao autorun do JT original.
2. **Bullet Time foi adaptado**, não copiado 1:1: em vez de ativar automaticamente ao encontrar inimigos (como no jogo original), é ativado ao **segurar** o botão/clique de atirar. Soltar o botão dispara o tiro e o tempo volta ao normal. Isso preserva a sensação cinematográfica sem remover o controle manual de movimento.
3. **Ricochete de bala** foi implementado via `RayCast3D` na própria bala, permitindo até 2 quiques em superfícies (paredes/chão) e múltiplos inimigos atingidos em sequência por um único tiro — mecânica central do "tiro em cadeia" do Johnny Trigger.
4. **Identidade visual**: silhuetas pretas simples sobre fundos coloridos contrastantes (referência gerada e aprovada: personagens em preto com óculos escuros, estilo Killer Bean, cenário urbano noir em tons laranja/roxo). Essa escolha é também uma decisão técnica: geometria simples = baixo custo de performance em mobile.
5. **Placeholders atuais**: todo o visual (player, enemy, bullets) ainda usa formas primitivas do Godot (cápsulas, esferas) com cor branca/vermelha. Nenhum modelo 3D ou textura final foi importado ainda — isso é trabalho futuro, não iniciado.

---

## Estrutura de pastas

```
bean-trigger/
├── project.godot
├── scenes/
│   ├── player/
│   │   └── player.tscn        # CharacterBody3D do jogador
│   ├── enemy/
│   │   ├── enemy.tscn          # CharacterBody3D do inimigo
│   │   └── enemy_bullet.tscn   # Area3D - bala disparada pelo inimigo
│   ├── bullet/
│   │   └── bullet.tscn         # Area3D - bala disparada pelo player (com ricochete)
│   ├── levels/
│   │   └── main.tscn           # Cena principal/nível de teste atual
│   ├── ui/
│   │   ├── touch_controls.tscn # CanvasLayer com 4 TouchScreenButton
│   │   └── hud.tscn            # CanvasLayer com barra de vida, contador, tela de fim
│   └── game_manager.tscn       # Node - orquestra vitória/derrota
├── scripts/
│   ├── player/
│   │   ├── player.gd           # Lógica principal do jogador
│   │   └── camera_follow.gd    # Câmera lateral que segue o player no eixo X/Y
│   ├── enemy/
│   │   ├── enemy.gd            # IA simples do inimigo (atira quando player está perto)
│   │   └── enemy_bullet.gd     # Bala do inimigo (sem ricochete, atinge só o player)
│   ├── bullet/
│   │   └── bullet.gd           # Bala do player (COM ricochete via RayCast3D)
│   ├── ui/
│   │   ├── touch_controls.gd   # Lógica dos botões de toque
│   │   └── hud.gd              # Lógica da HUD (vida, inimigos, tela de fim)
│   └── game/
│       └── game_manager.gd     # Conta inimigos vivos, decide vitória/derrota
├── models/          # VAZIO - reservado para .glb/.fbx (não usado ainda)
│   ├── player/
│   ├── enemy/
│   └── environment/
├── textures/        # VAZIO - reservado para texturas (não usado ainda)
└── audio/           # VAZIO - reservado para SFX/música (não usado ainda)
    ├── sfx/
    └── music/
```

---

## Arquitetura e fluxo de dados

### Grupos (Godot Groups) usados para identificação
- `"player"` — adicionado ao Player via código em `_ready()`
- `"enemy"` — adicionado ao Enemy via código em `_ready()`

Balas identificam alvo por checar `is_in_group("player")` / `is_in_group("enemy")`, não por referência direta de nó.

### Sinais (Signals) — comunicação desacoplada
- `Player.health_changed(current: int, max: int)` → escutado por `hud.gd` para atualizar a barra de vida
- `Player.died` → escutado por `game_manager.gd` para disparar derrota
- `GameManager.enemy_count_changed(remaining: int)` → escutado por `hud.gd` para atualizar contador
- `GameManager.game_over` → escutado por `hud.gd` para mostrar tela de derrota
- `GameManager.game_won` → escutado por `hud.gd` para mostrar tela de vitória
- Inimigos usam `tree_exited` (sinal nativo do Godot, emitido ao `queue_free()`) para o `game_manager.gd` saber quando um inimigo morreu, sem precisar de sinal customizado

### Input Actions registradas (`project.godot`)
- `move_left` → tecla A, seta esquerda
- `move_right` → tecla D, seta direita
- `jump` → tecla W, seta cima, espaço
- `shoot` → clique esquerdo do mouse (e equivalente touch via `touch_shoot_held` no código, não via Input Map)

---

## Detalhamento por script

### `scripts/player/player.gd`
Controla: movimento horizontal (soma de teclado `Input.get_axis` + touch `touch_direction`), pulo, gravidade, eixo Z travado (`locked_z`), sistema de vida (`current_health`/`max_health`), disparo, e **Bullet Time**.

**Bullet Time** funciona via `Engine.time_scale`: quando `is_aiming` é true (botão de atirar pressionado, mouse OU touch via `touch_shoot_held`), o `time_scale` interpola suavemente (`lerp`) até `bullet_time_scale` (0.3 = 30% da velocidade normal) em `_process()`. `Engine.physics_ticks_per_second` é compensado dinamicamente para a física não parecer "travada" durante o slow motion.

Disparo acontece ao **soltar** o botão de atirar (`Input.is_action_just_released("shoot")` ou `shoot_pressed` setado por touch), não ao pressionar — isso é proposital, para dar tempo de "segurar e mirar" antes do tiro sair.

**Possível ponto de atenção para debug futuro:** `Engine.time_scale` é uma propriedade **global** do motor — afeta todo o jogo, incluindo UI, outros inimigos, animações, etc. Isso é intencional (efeito cinematográfico), mas pode causar comportamento inesperado em sistemas que não devem desacelerar (ex: se no futuro for adicionado um timer de UI, ele também vai desacelerar, a menos que se use `Timer` com `process_mode = Node.PROCESS_MODE_ALWAYS` ou similar).

### `scripts/bullet/bullet.gd` (bala do player)
Usa `Vector3` para direção (não `float` como a bala do inimigo), porque precisa suportar ricochete em qualquer eixo após `bounce()`. Usa um `RayCast3D` filho (`$RayCast3D`) para detectar colisão com superfícies **antes** de mover a bala a cada frame, permitindo calcular o ricochete via `direction.bounce(normal)`.

`max_bounces` (padrão 2) limita quantas vezes a bala pode ricochetear em paredes/chão. Separadamente, `bounces_left` também é decrementado ao acertar um inimigo — isso permite que a bala continue após matar um inimigo (efeito "tiro em cadeia"/multi-kill), mas a destrói depois de esgotar as chances.

**Ponto de atenção:** a bala **não** diferencia entre "ricochete em parede" e "atingiu inimigo" no mesmo contador (`bounces_left` é compartilhado pelas duas situações no código atual). Isso pode gerar comportamento em que a bala morre mais cedo do que o esperado se ricochetear E acertar inimigos na mesma trajetória. Validar se esse é o comportamento desejado ou se precisa de contadores separados.

### `scripts/enemy/enemy.gd`
IA simples por distância: se o player estiver a até `vision_range` (10m) de distância, atira automaticamente a cada `fire_cooldown` (1.5s) segundos, instanciando `enemy_bullet.tscn` a partir do `Muzzle` (Marker3D filho). Não se move (velocity.x e velocity.z são zerados manualmente em `_physics_process`), só aplica gravidade.

Dano visual: ao tomar dano, o `MeshInstance3D` tem seu material trocado para vermelho por 0.15s (`flash_timer`), depois volta à cor original. Morre (`queue_free()`) quando `current_health <= 0`.

**Nota:** o enemy pega a referência ao player uma única vez em `_ready()` via `get_tree().get_nodes_in_group("player")[0]`. Se no futuro houver múltiplos players ou o player for instanciado depois do enemy, isso pode falhar silenciosamente (lista vazia).

### `scripts/enemy/enemy_bullet.gd`
Versão simplificada da bala, **sem ricochete** — usa `direction: float` (não Vector3), só anda em linha reta e desaparece ao atingir o player ou expirar `lifetime` (3s).

### `scripts/player/camera_follow.gd`
Segue o Player suavizado (`lerp`) com um offset fixo (`Vector3(0, 2, 10)` por padrão) — mantém a câmera atrás/acima do personagem a 10 unidades de distância no eixo Z, criando a visão lateral 2.5D. **Precisa ter o campo `target` setado manualmente no Inspector do Godot** (apontando pro nó Player) — isso não é resolvido via script/tscn, é um passo manual que o usuário já fez.

### `scripts/game/game_manager.gd`
Autônomo, não depende de ordem de inicialização graças a `await get_tree().process_frame` em `_ready()` (espera 1 frame para garantir que Player e Enemies já existem na árvore antes de tentar se conectar a eles). Conta quantos inimigos existem no grupo `"enemy"` no início do nível (`total_enemies`), decrementa a cada `tree_exited` de um inimigo, declara vitória quando chega a 0. Escuta `Player.died` para declarar derrota. `restart_level()` simplesmente chama `get_tree().reload_current_scene()`.

### `scripts/ui/hud.gd`
Escuta os sinais de `Player` e `GameManager` (ver seção de Sinais acima) e atualiza: barra de vida (`ProgressBar`), label de vida (texto "X / Y"), label de inimigos restantes, e mostra/esconde um painel de fim de jogo (`EndPanel`) com texto diferente para vitória/derrota e um botão de reiniciar.

### `scripts/ui/touch_controls.gd`
4 botões (`TouchScreenButton`): esquerda, direita, pular, atirar. Esquerda/direita setam `touch_direction` no player diretamente ao pressionar/soltar. Pular chama `request_jump()`. Atirar tem lógica especial: `pressed` seta `touch_shoot_held = true` (ativa bullet time), `released` seta `touch_shoot_held = false` E chama `request_shoot()` (dispara o tiro) — espelhando o comportamento de "segurar para mirar, soltar para atirar" do teclado/mouse.

---

## Histórico de problemas já resolvidos (para referência, evitar repetir)

1. **"Parse Error" ao carregar scripts .gd**: não era bug de sintaxe nem de encoding/BOM. Era porque os scripts tinham `preload()` apontando para cenas `.tscn` que ainda não existiam no projeto. Lição: ao criar novos scripts com `preload()`, sempre garantir que o arquivo referenciado já existe, ou o parser falha ao carregar o script inteiro.
2. **Todos os arquivos `.gd` e `.tscn` do projeto foram gerados via scripts PowerShell** (não escritos diretamente no editor do Godot), usando `[System.IO.File]::WriteAllText` com `UTF8Encoding($false)` para garantir UTF-8 **sem BOM** (Godot não aceita BOM no início de arquivos `.gd`).
3. Cache do Godot (pasta `.godot/`) foi limpo uma vez durante o desenvolvimento para forçar reimportação — isso é seguro fazer sempre que o editor parecer "preso" em um estado antigo.

---

## O que NÃO existe ainda (próximos passos em aberto)

- Modelos 3D reais (tudo é placeholder geométrico: cápsulas e esferas)
- Texturas e materiais além de cores sólidas
- Animações (correr, pular, atirar, morrer)
- Level design real (hoje só existe `main.tscn`, um chão reto de teste com 1 inimigo parado)
- Múltiplos tipos de inimigo / variação de dificuldade
- Reféns e lógica de "fogo amigo = derrota instantânea" (mecânica do Johnny Trigger original, discutida mas NÃO implementada ainda)
- Objetos explosivos/interativos no cenário (barris, caixas) para combos
- Áudio (nenhum som ou música)
- Menu principal, tela de pausa, transição entre níveis
- Configuração de build/export para Android (keystore, SDK) — nunca foi testado em dispositivo real, só no editor do Godot no Windows

---

## Convenções de código usadas até aqui

- Indentação: **tabs** (padrão GDScript), não espaços
- Nomenclatura: `snake_case` para variáveis/funções, `PascalCase` para nomes de nó/classe
- Comentários em português, explicando o "porquê" de decisões não óbvias
- Preferência por sinais (signals) em vez de polling direto de estado entre nós, quando a relação é "notificar mudança" (ex: vida, morte) — mas uso de grupos + `get_tree().get_nodes_in_group()` quando é "buscar referência pontual" (ex: enemy encontrando o player)
- `@export` usado extensivamente para expor valores ajustáveis no Inspector do Godot sem precisar editar código (velocidade, gravidade, vida máxima, etc.)
