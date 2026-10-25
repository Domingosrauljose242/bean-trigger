extends "res://scripts/enemy/enemy_sentinel.gd"
# Guardiao (Warden): sentinela pesada que so e perigosa de PERTO. Guarda o posto como
# a sentinela, mas quando te apanha a curta distancia aguenta um aviso ("!!" vermelho,
# windup) e dispara DOIS estampidos seguidos de escopeta larga (5 balas). De longe
# e inofensivo: as balas morrem a shotgun_range. Mini-boss do nivel 4.

@export_group("Guardiao")
# tempo entre decidir atirar e o primeiro estampido (da chance de recuar)
@export var windup: float = 0.5
# estampidos por salva (cada um usa o leque da escopeta); burst_gap separa-os
@export var blasts: int = 2

var _warn_left: float = 0.0


func _physics_process(delta: float) -> void:
	if _warn_left > 0.0:
		_warn_left -= delta
	super._physics_process(delta)


func _handle_fire(delta: float) -> void:
	var starting := shots_left <= 0 and cooldown <= 0.0
	super._handle_fire(delta)
	if starting and shots_left > 0:
		shots_left = maxi(blasts, 1)
		burst_timer = windup
		_warn_left = windup


# "!!" vermelho durante o aviso; fora disso o comportamento normal da sentinela
func _update_alert_mark() -> void:
	if alert_mark != null and not dead and _warn_left > 0.0:
		alert_mark.text = "!!"
		alert_mark.modulate = Color(1.0, 0.2, 0.15)
		alert_mark.visible = true
		return
	super._update_alert_mark()
