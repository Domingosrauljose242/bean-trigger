class_name TitanConfig
extends Resource
# Ajustes do traje Titan do player. Edite no Inspector (resources/titan/titan_default.tres)
# ou aponte o campo "Titan Config" do Player para outro .tres. Lido em titan_suit.gd.
# A vida do Titan NAO fica aqui: vem do titan_pickup (hp), para variar por pickup.

@export_group("Fim do Titan")
@export var knock_radius: float = 7.0
@export var knock_force: float = 14.0
# tempo (s) invulneravel depois que o traje acaba
@export var end_invulnerability: float = 2.0

@export_group("M134 Minigun")
# Tempo para os canos chegarem a velocidade de disparo a partir de parados.
@export var m134_spin_up_time: float = 0.8
# Tempo que os canos levam a parar depois de largar o gatilho.
@export var m134_spin_down_time: float = 0.65
# Calor ganho por segundo durante a rajada (1.0 = sobreaquecida).
@export var m134_heat_per_second: float = 0.36
# Calor perdido por segundo enquanto nao dispara.
@export var m134_cool_per_second: float = 0.33
# Bloqueio minimo depois de atingir o limite; a arma so volta ao esfriar.
@export var m134_overheat_lock_time: float = 2.5

@export_group("Misseis")
# misseis por pente; ao gastar o ultimo, recarrega
@export var missile_clip: int = 3
# tempo (s) de recarga do pente
@export var missile_cooldown: float = 2.0
# intervalo minimo (s) entre misseis
@export var missile_shot_delay: float = 0.25
# misseis por toque
@export var missile_count: int = 1
@export var missile_speed: float = 15.0
@export var missile_damage: int = 55
@export var missile_blast_radius: float = 2.6
# tempo de voo (s). Alcance = missile_speed x missile_lifetime
@export var missile_lifetime: float = 3.0
@export var missile_spread_deg: float = 9.0
