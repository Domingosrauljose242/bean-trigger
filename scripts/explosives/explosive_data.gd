class_name ExplosiveData
extends Resource
# Dados de um tipo de explosivo arremessavel (como WeaponData, mas para explosivos).
# Adicionar um explosivo novo = criar um .tres (resources/explosives/).

@export var display_name: String = "Grenade"
@export var icon: Texture2D
# cor do botao na HUD e do pickup
@export var color: Color = Color(0.3, 0.6, 0.3)
# Cena do projetil. Vazia = scenes/weapons/grenade.tscn. O script da cena precisa de
# `data`, `source` e `thrower` (herde de grenade.gd).
@export var projectile_scene: PackedScene

@export_group("Quantidade")
@export var max_count: int = 3
# so vale para o explosivo padrao do player
@export var start_count: int = 3
# quantas unidades um pickup entrega
@export var pickup_amount: int = 1
@export var cooldown: float = 0.6

@export_group("Arremesso")
# lancamento automatico (toque rapido): horizontal e para cima
@export var throw_speed: float = 9.0
@export var throw_up: float = 6.0
# mira manual: velocidade minima e maxima conforme o arrasto
@export var min_aim_speed: float = 5.0
@export var max_aim_speed: float = 15.0
@export var gravity_scale: float = 1.0

@export_group("Explosao")
@export var fuse_time: float = 1.5
@export var blast_radius: float = 3.0
@export var blast_damage: int = 3
# explode ao tocar num alvo ou num barril, sem esperar o pavio
@export var impact_detonate: bool = true
# true: a explosao tambem fere o player (Explosion.NEUTRAL); false: poupa o player
@export var friendly_fire: bool = true
