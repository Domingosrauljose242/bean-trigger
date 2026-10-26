class_name WeaponData
extends Resource

@export var display_name: String = "Arma"
# Icone mostrado no circulo da HUD (branco, recebe cor por codigo).
@export var icon: Texture2D
# Municao total da arma. Valor negativo = ilimitada (so a pistola padrao).
@export var max_ammo: int = -1
@export var fire_cooldown: float = 0.3
@export var damage: int = 10
@export var bullet_speed: float = 20.0
# Inimigos extras que a bala atravessa antes de desaparecer.
@export var pierces: int = 0
# Shotgun: projeteis por disparo e abertura total do leque (graus). 1/0 = bala unica.
@export var pellets: int = 1
@export var spread_deg: float = 0.0
# Knockback (Anger of Stick): impulso no inimigo ao acertar. 0 = sem empurrao.
@export var knockback_force: float = 0.0
# Carregador: balas por pente e tempo de recarga (s). mag_size < 0 = sem pente
# (pistola ilimitada, nunca recarrega). max_ammo passa a ser o limite da RESERVA.
@export var mag_size: int = -1
@export var reload_time: float = 1.2
# Mira manual (sniper): segura para mirar, dispara ao soltar ou ao puxar ate
# ao limite. Sem rajada, sem auto-mira (sem arrasto vai na horizontal).
@export var manual_aim: bool = false
# Alcance da mira manual / do hitscan (m). So usado quando manual_aim = true.
@export var aim_range: float = 25.0
# Magnetismo da mira manual (graus). So usado quando manual_aim = true.
@export var aim_snap_deg: float = 8.0
# Quanto a camera avanca (m) na direcao da mira enquanto mira.
@export var scope_look_ahead: float = 4.0
# Multiplicador da distancia da camera enquanto mira (1.0 = sem recuo).
@export var scope_zoom: float = 1.3
# Arma de projetil (Missil): se definido, a mira manual lanca esta cena em vez do hitscan.
# O Player configura dir, missile_speed, blast_damage e owner_rid ANTES do add_child.
@export var projectile_scene: PackedScene
# Balas que cada pickup entrega, SOMADAS ao pente (ate mag_size). 0 = o pickup enche tudo.
@export var pickup_amount: int = 0


func is_unlimited() -> bool:
	return max_ammo < 0
