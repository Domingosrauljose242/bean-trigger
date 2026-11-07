class_name EnemyArchetype
extends Resource
## Perfil reutilizavel de um inimigo. Uma unica definicao pode alimentar quantas
## instancias forem necessarias, sem duplicar cenas nem scripts de IA.

@export var display_name := "Enemy"
@export_multiline var description := ""
@export_group("Stats")
@export var max_health := 100.0
@export var move_speed := 3.0
@export var vision_range := 12.0
@export var gravity := 18.0
@export_group("Behaviour")
@export var event_graph: EnemyEventGraph
@export_group("Presentation")
@export var tint := Color(0.85, 0.25, 0.25, 1.0)

