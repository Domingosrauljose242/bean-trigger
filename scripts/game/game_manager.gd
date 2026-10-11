extends Node

# Centraliza o estado do nivel: contagem de inimigos vivos,
# vida do player (via sinais) e decide quando o jogo acaba.

signal enemy_count_changed(remaining: int)
signal game_over
signal game_won

var total_enemies: int = 0
var enemies_remaining: int = 0
var game_ended: bool = false

func _ready() -> void:
	# Aguarda um frame para garantir que toda a cena (Player, Enemies) ja existe
	await get_tree().process_frame
	_register_enemies()
	_connect_player()


func _register_enemies() -> void:
	var enemies = get_tree().get_nodes_in_group("enemy")
	total_enemies = enemies.size()
	enemies_remaining = total_enemies
	enemy_count_changed.emit(enemies_remaining)

	for enemy in enemies:
		# Cada enemy precisa emitir "tree_exited" quando morre (queue_free jÃ¡ faz isso)
		enemy.tree_exited.connect(_on_enemy_died)


func _connect_player() -> void:
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		players[0].died.connect(_on_player_died)


func _on_enemy_died() -> void:
	if game_ended:
		return
	enemies_remaining -= 1
	enemy_count_changed.emit(enemies_remaining)
	if enemies_remaining <= 0:
		game_ended = true
		game_won.emit()


func _on_player_died() -> void:
	if game_ended:
		return
	game_ended = true
	game_over.emit()


func restart_level() -> void:
	get_tree().reload_current_scene()