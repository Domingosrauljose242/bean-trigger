# Enemy Event Graph

O add-on introduz um inimigo base unico (`scenes/enemy/event_agent.tscn`),
recursos `EnemyEventGraph` e perfis `EnemyArchetype`. O perfil e a unidade
reutilizavel: contem os stats, cor e grafo de comportamento do inimigo.

1. Ative o add-on (ja configurado no projeto).
2. No painel **Enemy Events**, clique em **Criar inimigo** e indique o nome.
3. O add-on cria automaticamente a cena em `scenes/enemy/variants/` e os
   recursos de perfil e logica em `resources/enemy_events/variants/`.
4. O grafo de logica da nova variante abre no painel; edite apenas os nos e
   ligacoes para alterar o comportamento.

Cada variante ja nasce com a base pronta: Spawn, ciclo de decisao, deteccao do
alvo, dano e morte; a perseguicao e o encerramento tambem ja estao ligados.

Eventos incluidos: `spawned`, `damaged`, `target_seen`, `died` e `timer`.
As acoes iniciais sao mover para o alvo, parar, definir velocidade, testar se o
alvo existe, emitir outro evento e destruir o agente.

As variantes antigas nao sao usadas pelo agente novo. Elas podem ser removidas
de cada nivel depois de este receber os seus novos `EnemyEventAgent`.
