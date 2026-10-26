extends "res://scripts/enemy/enemy.gd"
# Portador de ferramentas (nivel 11, fase final).
#  - Nao tem arma: carrega uma caixa e FOGE do player. Tens de o cacar.
#  - Player a menos de panic_range: corre no sentido contrario; acima disso, para.
#  - Parede/cobertura no caminho: salta. Encurralado perto das paredes da arena e com
#    o player colado: salta POR CIMA dele para o outro lado.
#  - Ao morrer larga SEMPRE o pickup de missil (4 misseis), a unica arma que afeta
#    os helicopteros. Nao larga vida/municao.
#  - Knockback e pulso funcionam como nos outros inimigos (hit-stun/stun da base).

@export_group("Fuga")
@export var flee_speed: float = 6.2
@export var panic_range: float = 9.0
# salto de rotina contra paredes/coberturas (altura em m)
@export var hop_height: float = 2.7
# salto por cima do player quando encurralado
@export var dodge_range: float = 2.6
@export var dodge_height: float = 1.8
@export var dodge_speed_mult: float = 1.5
# limites da arena em x e distancia a partir da qual se considera encurralado
@export var arena_min_x: float = 2.0
@export var arena_max_x: float = 98.0
@export var edge_margin: float = 5.0

var _jump_cd: float = 0.0
var _dodge_t: float = 0.0
var _crate: Node3D
var _beacon: MeshInstance3D
var _beacon_mat: StandardMaterial3D
var _bob_t: float = 0.0


func _ready() -> void:
	super._ready()
	# a caixa so entra DEPOIS do super: o enemy.gd usa o 1.o MeshInstance3D como corpo (flash)
	_build_crate()


func _physics_process(delta: float) -> void:
	if not dead and stun_timer <= 0.0 and knock_timer <= 0.0:
		_flee(delta)
	_update_crate(delta)
	super._physics_process(delta)


# A IA base nao manda aqui: tudo e fuga (feita no _physics_process, antes do move_and_slide).
func _state_idle(_sees: bool) -> void:
	pass


func _state_alert(_delta: float) -> void:
	pass


func _state_combat(_delta: float, _sees: bool) -> void:
	pass


func _state_search(_sees: bool) -> void:
	pass


func _flee(delta: float) -> void:
	_jump_cd = maxf(_jump_cd - delta, 0.0)
	_dodge_t = maxf(_dodge_t - delta, 0.0)
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node3D
		velocity.x = 0.0
		return
	# salto de esquiva em curso: mantem o impulso
	if _dodge_t > 0.0:
		return
	var dx: float = player.global_position.x - global_position.x
	var dist: float = absf(dx)
	var away: float = -signf(dx)
	if away == 0.0:
		away = 1.0
	if dist >= panic_range:
		velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
		return
	var x: float = global_position.x
	var cornered: bool = (away < 0.0 and x - arena_min_x < edge_margin) or (away > 0.0 and arena_max_x - x < edge_margin)
	if cornered:
		if dist < dodge_range and is_on_floor() and _jump_cd <= 0.0:
			# salta por cima do player, para o lado de onde ele vem
			velocity.y = sqrt(2.0 * gravity * dodge_height)
			velocity.x = -away * flee_speed * dodge_speed_mult
			facing = -away
			_dodge_t = 0.55
			_jump_cd = 1.5
		else:
			velocity.x = 0.0
		return
	velocity.x = away * flee_speed
	facing = away
	# cobertura/parede no caminho: salta
	if is_on_wall() and is_on_floor() and _jump_cd <= 0.0:
		velocity.y = sqrt(2.0 * gravity * hop_height)
		_jump_cd = 0.5


# ---------------------------------------------------------------- loot
# Sempre o pickup de missil, pousado no chao por baixo de onde morreu.
func _drop_loot() -> void:
	var scene := load("res://scenes/pickups/missile_pickup.tscn") as PackedScene
	if scene == null:
		return
	var loot := scene.instantiate() as Node3D
	if loot == null:
		return
	var pos: Vector3 = global_position + Vector3(0.0, 0.6, 0.0)
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 0.5, 0.0), global_position + Vector3(0.0, -8.0, 0.0))
	q.exclude = [get_rid()]
	var r: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty():
		pos = (r.position as Vector3) + Vector3(0.0, 0.8, 0.0)
	loot.position = pos
	# diferido: a morte acontece dentro de um callback de fisica
	get_tree().current_scene.add_child.call_deferred(loot)


# ---------------------------------------------------------------- visual
func _build_crate() -> void:
	_crate = Node3D.new()
	add_child(_crate)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.75, 0.5, 0.15)
	var strap := StandardMaterial3D.new()
	strap.albedo_color = Color(0.15, 0.1, 0.05)
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.8, 0.7, 0.7)
	box.mesh = bm
	box.material_override = wood
	_crate.add_child(box)
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.84, 0.12, 0.74)
	band.mesh = bb
	band.material_override = strap
	_crate.add_child(band)
	_crate.position = Vector3(0.0, 0.3, 0.0)
	# luz amarela sobre a cabeca: da para distinguir os portadores a distancia
	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.albedo_color = Color(1.0, 0.85, 0.1)
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = Color(1.0, 0.85, 0.1)
	_beacon_mat.emission_energy_multiplier = 2.0
	_beacon = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	_beacon.mesh = sm
	_beacon.material_override = _beacon_mat
	_beacon.position = Vector3(0.0, 2.05, 0.0)
	add_child(_beacon)


func _update_crate(delta: float) -> void:
	if _crate == null or dead:
		return
	_bob_t += delta
	# caixa nas costas: vira com o sentido da fuga
	_crate.position.x = -facing * 0.5
	var moving: bool = absf(velocity.x) > 0.5
	_crate.position.y = 0.3 + (sin(_bob_t * 14.0) * 0.05 if moving else 0.0)
	if _beacon != null:
		_beacon.position.y = 2.05 + sin(_bob_t * 4.0) * 0.08
