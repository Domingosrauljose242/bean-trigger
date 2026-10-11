extends CanvasLayer

@onready var health_bar: ProgressBar = $HealthBar
@onready var health_label: Label = $HealthBar/HealthLabel
@onready var enemy_label: Label = $EnemyLabel
@onready var end_panel: Panel = $EndPanel
@onready var end_label: Label = $EndPanel/EndLabel
@onready var restart_button: Button = $EndPanel/RestartButton

@onready var game_manager: Node = get_node("../GameManager")
@onready var player: CharacterBody3D = get_node("../Player")

func _ready() -> void:
	end_panel.visible = false

	player.health_changed.connect(_on_health_changed)
	game_manager.enemy_count_changed.connect(_on_enemy_count_changed)
	game_manager.game_over.connect(_on_game_over)
	game_manager.game_won.connect(_on_game_won)
	restart_button.pressed.connect(_on_restart_pressed)

	_on_health_changed(player.current_health, player.max_health)
	_on_enemy_count_changed(game_manager.enemies_remaining)


func _on_health_changed(current: int, max_hp: int) -> void:
	health_bar.max_value = max_hp
	health_bar.value = current
	health_label.text = "%d / %d" % [current, max_hp]


func _on_enemy_count_changed(remaining: int) -> void:
	enemy_label.text = "Inimigos: %d" % remaining


func _on_game_over() -> void:
	end_label.text = "Voce morreu"
	end_panel.visible = true


func _on_game_won() -> void:
	end_label.text = "Vitoria!"
	end_panel.visible = true


func _on_restart_pressed() -> void:
	game_manager.restart_level()