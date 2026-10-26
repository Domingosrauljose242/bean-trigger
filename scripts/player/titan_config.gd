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
