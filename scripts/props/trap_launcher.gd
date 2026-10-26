@tool
extends Node3D
# Bateria Tripla (armadilha): bunker com 3 canos que dispara em ciclo, SEMPRE com aviso.
#   FLECHAS  (calha de cima)  leque rapido que varre a linha de mira; salto ou cobertura.
#   GRANADAS (morteiro)       arcos que caem nas faixas do chao; saia da faixa.
#   MISSIL   (tubo do meio)   1 missil reto com linha de mira; cobertura tapa a explosao.
# `sequence` define a ordem (0 flechas, 1 granadas, 2 missil). Depois do ultimo tiro o
# lancador "sobreaquece" (luzes azuis, rest_time s): e a janela para avancar e atirar.
# A mira SEGUE o player durante o aviso e TRAVA nos ultimos lock_time s (laranja = a
# seguir, vermelho = travada), como a sniper. As faixas das granadas deixam bolsas
# seguras entre elas (spacing > 2 x raio). So acorda com o player a menos de wake_range,
# do lado para onde aponta (facing: -1 esquerda, 1 direita). O pulso eletrico apaga
# flechas, misseis e granadas em voo e imuniza contra as explosoes. Cobertura baixa
# trava flechas e misseis, mas as granadas passam por cima. hurt_enemies = true: o
# lancador nao escolhe lados (flechas, misseis e granadas tambem ferem inimigos).
# O node fica no CHAO, no centro do bunker. Visuais grey-box criados por codigo.
# CASCO DESTRUTIVEL: o bunker tem vida (max_hp) e leva dano de balas, sniper, explosoes
# e golpes. Fora do sobreaquecimento so leva normal_damage_mult do dano (picos de
# faisca); durante as luzes azuis leva o dano todo. Destruido, a armadilha desliga para
# sempre e fica um escombro baixo.

enum Volley { ARROWS, GRENADES, MISSILE }
enum Stage { WAIT, WARN, FIRE }

const ArrowScript := preload("res://scripts/props/trap_arrow.gd")
const MISSILE_PATH: String = "res://scenes/enemy/enemy_missile.tscn"
const GRENADE_PATH: String = "res://scenes/weapons/grenade.tscn"
const HullScript := preload("res://scripts/props/trap_bunker_hull.gd")

const COL_OFF := Color(0.22, 0.18, 0.2)
const COL_ARROW := Color(1.0, 0.85, 0.2)
const COL_GRENADE := Color(0.35, 1.0, 0.3)
const COL_MISSILE := Color(1.0, 0.25, 0.1)
const COL_COOL := Color(0.4, 0.75, 1.0)
const COL_TRACK := Color(0.95, 0.55, 0.15)
const COL_LOCK := Color(1.0, 0.1, 0.05)
const COL_HULL := Color(0.13, 0.12, 0.15)
const COL_WRECK := Color(0.06, 0.055, 0.065)

# bicos dos canos: (avanco a partir do centro, altura a partir do chao)
const M_ARROW := Vector2(1.85, 2.5)
const M_MISSILE := Vector2(2.2, 1.75)
const M_MORTAR := Vector2(1.5, 1.1)
const BODY := Vector3(1.8, 3.0, 1.6)
const MAX_RINGS: int = 5
# largura da barra de vida por cima do bunker
const BAR_W: float = 1.6

@export var facing: float = -1.0
# ordem das salvas: 0 flechas, 1 granadas, 2 missil
@export var sequence: Array[int] = [0, 1, 2]
@export var wake_range: float = 16.0
# limite da inclinacao da mira (graus acima/abaixo da horizontal)
@export var max_aim_deg: float = 55.0
@export var hurt_enemies: bool = false

@export_group("Ritmo")
@export var warn_time: float = 1.1
# nos ultimos lock_time s do aviso a mira para de seguir (linha vermelha)
@export var lock_time: float = 0.4
@export var gap_time: float = 0.7
@export var rest_time: float = 2.6
@export var phase: float = 0.0

@export_group("Flechas")
@export var arrow_count: int = 5
@export var arrow_interval: float = 0.1
@export var arrow_fan_deg: float = 7.0
@export var arrow_speed: float = 26.0
@export var arrow_damage: int = 15

@export_group("Granadas")
@export var grenade_count: int = 3
@export var grenade_interval: float = 0.35
# distancia entre faixas; > 2 x grenade_radius deixa bolsas seguras entre elas
@export var grenade_spacing: float = 6.0
@export var grenade_damage: int = 35
@export var grenade_radius: float = 2.2
# a granada rebenta este tempo depois do tempo de voo previsto (pouco quique)
@export var grenade_fuse_tail: float = 0.15

@export_group("Missil")
@export var missile_speed: float = 15.0
@export var missile_damage: int = 60
@export var missile_radius: float = 2.8

@export_group("Casco")
# Vulneravel SEMPRE; fora do sobreaquecimento so leva normal_damage_mult do dano.
# Pistola = 10 por bala, granada 30, missil 80 (antes da multiplicacao).
@export var destructible: bool = true
@export var max_hp: float = 600.0
@export var normal_damage_mult: float = 0.1
@export var overheat_damage_mult: float = 1.0
# altura (m) do escombro que fica depois de destruido; 0 = desaparece de vez
@export var wreck_height: float = 0.9
# Inimigo final: destruir o bunker termina o nivel com vitoria direta (so liga nas
# cenas onde ele e o chefe; nas outras fica falso e e so uma armadilha destrutivel).
@export var is_final_boss: bool = false
@export var win_message: String = "Vitória!"

var _stage: int = Stage.WAIT
var _timer: float = 0.0
var _clock: float = 0.0
var _idx: int = 0
var _resting: bool = false
var _locked: bool = false
var _flip: bool = false
var _shots_left: int = 0
var _shot_idx: int = 0
var _shot_timer: float = 0.0
var _aim_ang: float = 0.0
var _targets: Array[Vector3] = []
var _rings_on: bool = false
var _ring_hide_at: float = 0.0
var _last_v: int = 0
var _flash_until: float = 0.0
var _gravity: float = 9.8
var _player: Node3D
var _missile_scene: PackedScene
var _grenade_scene: PackedScene
var _leds: Array[StandardMaterial3D] = []
var _lines: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _line_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _ring_mesh: BoxMesh
var _hp: float = 0.0
var _destroyed: bool = false
# fim da janela de sobreaquecimento (relogio interno)
var _cool_until: float = 0.0
var _hull_body: StaticBody3D
var _hull_shape: BoxShape3D
var _hull_mesh: BoxMesh
var _hull_mi: MeshInstance3D
var _hull_mat: StandardMaterial3D
var _hull_flash_until: float = 0.0
var _hull_flash_col: Color = Color.WHITE
# tudo o que e cano/luz: some quando o bunker e destruido
var _decor: Array[Node3D] = []
var _bar_root: Node3D
var _bar_fill: MeshInstance3D
var _bar_mat: StandardMaterial3D


func _ready() -> void:
	_build()
	_leds_off()
	_hp = max_hp
	if Engine.is_editor_hint():
		return
	add_to_group("trap_launcher")
	if is_final_boss:
		add_to_group("final_boss")
	if destructible:
		_hull_body.add_to_group("trap_bunker")
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	_missile_scene = load(MISSILE_PATH) as PackedScene
	_grenade_scene = load(GRENADE_PATH) as PackedScene
	_timer = maxf(phase, 0.0)


# ---------------------------------------------------------------- visual

func _mesh(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


func _build() -> void:
	var f: float = facing
	var dark := StandardMaterial3D.new()
	dark.albedo_color = COL_HULL
	_hull_mat = dark
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.3, 0.29, 0.34)

	# bunker solido: tapa projeteis e ninguem o atravessa
	# (o casco reencaminha o dano ao lancador: trap_bunker_hull.gd)
	var body := StaticBody3D.new()
	body.set_script(HullScript)
	body.set("trap", self)
	body.position = Vector3(0.0, BODY.y * 0.5, 0.0)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = BODY
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	_hull_body = body
	_hull_shape = shape
	_hull_mesh = _box(BODY)
	_hull_mi = _mesh(_hull_mesh, dark, Vector3(0.0, BODY.y * 0.5, 0.0))
	add_child(_hull_mi)

	# calha das flechas + arco vertical (besta)
	_add_decor(_mesh(_box(Vector3(1.0, 0.16, 0.45)), steel, Vector3(f * 1.4, M_ARROW.y, 0.0)))
	_add_decor(_mesh(_box(Vector3(0.12, 1.0, 0.16)), steel, Vector3(f * 1.7, M_ARROW.y, 0.0)))

	# tubo do missil (cilindro deitado)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.22
	tube.bottom_radius = 0.22
	tube.height = 1.3
	var tube_mi := _mesh(tube, steel, Vector3(f * 1.55, M_MISSILE.y, 0.0))
	tube_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	_add_decor(tube_mi)

	# morteiro inclinado 30 graus da vertical, a apontar para a frente
	var mortar := CylinderMesh.new()
	mortar.top_radius = 0.26
	mortar.bottom_radius = 0.3
	mortar.height = 1.0
	var mortar_mi := _mesh(mortar, steel, Vector3(f * 1.25, 0.65, 0.0))
	mortar_mi.rotation_degrees = Vector3(0.0, 0.0, -f * 30.0)
	_add_decor(mortar_mi)

	# luzes: uma por cano, na face virada para a camara + brilho no bico do cano
	var lamp_y: Array[float] = [2.75, 2.05, 0.9]
	var tips: Array[Vector2] = [M_ARROW, M_MISSILE, M_MORTAR]
	for i in 3:
		var m := _unshaded(COL_OFF)
		_leds.append(m)
		var lamp := SphereMesh.new()
		lamp.radius = 0.16
		lamp.height = 0.32
		_add_decor(_mesh(lamp, m, Vector3(0.0, lamp_y[i], BODY.z * 0.5)))
		var glow := SphereMesh.new()
		glow.radius = 0.11
		glow.height = 0.22
		_add_decor(_mesh(glow, m, Vector3(f * tips[i].x, tips[i].y, 0.0)))

	# linhas de aviso (flechas: 2 bordas do leque + centro; missil: 1) em coordenadas globais
	_line_mat = _unshaded(COL_TRACK)
	var line_mesh := _box(Vector3(1.0, 0.05, 0.05))
	for i in 3:
		var ln := _mesh(line_mesh, _line_mat, Vector3.ZERO)
		ln.top_level = true
		ln.visible = false
		add_child(ln)
		_lines.append(ln)

	# faixas das granadas no chao (largura = diametro da explosao)
	_ring_mat = _unshaded(Color(COL_GRENADE, 0.8))
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mesh = _box(Vector3(maxf(grenade_radius, 0.5) * 2.0, 0.08, 2.4))
	for i in MAX_RINGS:
		var rg := _mesh(_ring_mesh, _ring_mat, Vector3.ZERO)
		rg.top_level = true
		rg.visible = false
		add_child(rg)
		_rings.append(rg)

	# barra de vida do casco: so aparece depois do primeiro dano
	_bar_root = Node3D.new()
	_bar_root.position = Vector3(0.0, BODY.y + 0.55, BODY.z * 0.5 + 0.05)
	_bar_root.visible = false
	add_child(_bar_root)
	_bar_root.add_child(_mesh(_box(Vector3(BAR_W + 0.1, 0.2, 0.04)), _unshaded(Color(0.05, 0.05, 0.06)), Vector3.ZERO))
	_bar_mat = _unshaded(COL_TRACK)
	_bar_fill = _mesh(_box(Vector3(BAR_W, 0.12, 0.05)), _bar_mat, Vector3(0.0, 0.0, 0.03))
	_bar_root.add_child(_bar_fill)


func _leds_off() -> void:
	for m in _leds:
		m.albedo_color = COL_OFF


# Sobreaquecido: as 3 luzes "respiram" em azul (janela segura).
func _cool_leds() -> void:
	var k: float = 0.55 + 0.3 * sin(_clock * 3.0)
	for m in _leds:
		m.albedo_color = Color(COL_COOL.r * k, COL_COOL.g * k, COL_COOL.b * k)


func _volley_color(v: int) -> Color:
	match v:
		Volley.ARROWS:
			return COL_ARROW
		Volley.GRENADES:
			return COL_GRENADE
	return COL_MISSILE


# ---------------------------------------------------------------- ciclo

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clock += delta
	if _destroyed:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _rings_on and _clock >= _ring_hide_at:
		_set_rings_visible(false)
	match _stage:
		Stage.WAIT:
			_tick_wait(delta)
		Stage.WARN:
			_tick_warn(delta)
		Stage.FIRE:
			_tick_fire(delta)
	# clarao branco no cano que acabou de disparar
	if _clock < _flash_until and _leds.size() == 3:
		_leds[_last_v].albedo_color = Color(1.0, 1.0, 1.0)
	# casco: clarao curto ao levar dano; a barra acompanha o estado (azul = vulneravel)
	_hull_mat.albedo_color = _hull_flash_col if _clock < _hull_flash_until else COL_HULL
	if _bar_root.visible:
		_update_bar()


# ---------------------------------------------------------------- casco

func _add_decor(n: Node3D) -> void:
	_decor.append(n)
	add_child(n)


# Sobreaquecido = janela das luzes azuis (rest_time depois da ultima salva). Conta pelo
# relogio: sem player por perto as luzes apagam e o casco volta ao dano normal.
func _is_overheated() -> bool:
	return _resting and _stage == Stage.WAIT and _clock < _cool_until


# Chamado pelo casco (trap_bunker_hull.gd) quando bala, sniper, explosao ou golpe o fere.
func hit_bunker(amount: int) -> void:
	if _destroyed or not destructible or amount <= 0:
		return
	var hot: bool = _is_overheated()
	_hp -= float(amount) * (overheat_damage_mult if hot else normal_damage_mult)
	_hull_flash_until = _clock + 0.08
	_hull_flash_col = Color(0.6, 0.3, 0.2) if hot else Color(0.28, 0.27, 0.32)
	_bar_root.visible = true
	_update_bar()
	if _hp <= 0.0:
		_destroy()


# Barra azul durante o sobreaquecimento (agora doi), laranja no resto.
func _update_bar() -> void:
	var k: float = clampf(_hp / maxf(max_hp, 0.01), 0.0, 1.0)
	_bar_fill.scale.x = maxf(k, 0.001)
	_bar_fill.position.x = -BAR_W * 0.5 * (1.0 - k)
	_bar_mat.albedo_color = COL_COOL if _is_overheated() else COL_TRACK


# Vida a zero: explode, a armadilha desliga para sempre e o casco vira escombro.
func _destroy() -> void:
	_destroyed = true
	_stage = Stage.WAIT
	_resting = false
	_hide_lines()
	_set_rings_visible(false)
	_leds_off()
	for n in _decor:
		n.visible = false
	_bar_root.visible = false
	if _hull_body.is_in_group("trap_bunker"):
		_hull_body.remove_from_group("trap_bunker")
	var c: Vector3 = global_position + Vector3(0.0, BODY.y * 0.5, 0.0)
	Fx.explosion(get_tree(), c, 3.4)
	Fx.burst(get_tree(), c, Color(0.2, 0.2, 0.22), 14, 5.0, 0.25, 1.0)
	_make_wreck()
	remove_from_group("final_boss")
	if is_final_boss:
		_win_level()


# Vitoria direta: usa o mesmo caminho da porta de saida (GameManager.finish_at_door).
func _win_level() -> void:
	var gm: Node = null
	var scene := get_tree().current_scene
	if scene != null:
		gm = scene.get_node_or_null("GameManager")
	if gm == null:
		gm = _find_manager(get_tree().root)
	if gm != null and gm.has_method("finish_at_door"):
		gm.call("finish_at_door", win_message)


func _find_manager(n: Node) -> Node:
	if n.has_signal("game_won") and n.has_signal("game_over"):
		return n
	for c in n.get_children():
		var r := _find_manager(c)
		if r:
			return r
	return null


# Escombro baixo (da para saltar por cima) ou nada, se wreck_height = 0.
# Mexer nas formas de fisica e adiado: o dano pode chegar a meio de um passo de fisica.
func _make_wreck() -> void:
	_hull_mat.albedo_color = COL_WRECK
	if wreck_height <= 0.05:
		_hull_mi.visible = false
		(_hull_body.get_child(0) as CollisionShape3D).set_deferred("disabled", true)
		return
	var h: float = minf(wreck_height, BODY.y)
	var size := Vector3(BODY.x, h, BODY.z)
	_hull_shape.set_deferred("size", size)
	_hull_body.set_deferred("position", Vector3(0.0, h * 0.5, 0.0))
	_hull_mesh.size = size
	_hull_mi.position.y = h * 0.5


func _volley() -> int:
	if sequence.is_empty():
		return Volley.ARROWS
	return clampi(sequence[clampi(_idx, 0, sequence.size() - 1)], 0, 2)


# Acorda so com o player vivo, a menos de wake_range e do lado para onde aponta.
func _awake() -> bool:
	if not is_instance_valid(_player) or _player.get("is_dead") == true:
		return false
	var dx: float = _player.global_position.x - global_position.x
	return dx * facing > 0.0 and absf(dx) <= wake_range


func _tick_wait(delta: float) -> void:
	if _is_overheated():
		_cool_leds()
	else:
		_leds_off()
	_timer -= delta
	if _timer > 0.0:
		return
	if sequence.is_empty() or not _awake():
		_timer = 0.25
		return
	_begin_warn()


func _begin_warn() -> void:
	if _idx >= sequence.size():
		_idx = 0
	_resting = false
	_stage = Stage.WARN
	_timer = warn_time
	_locked = false
	var v: int = _volley()
	if v == Volley.GRENADES:
		# as faixas ficam ate as granadas rebentarem (ver _start_fire)
		_ring_hide_at = 1.0e20
	_track(v)


func _tick_warn(delta: float) -> void:
	var v: int = _volley()
	_timer -= delta
	if not _locked and _timer <= lock_time:
		_locked = true
	if not _locked:
		_track(v)
	# luz do cano pisca a seguir; fixa quando a mira trava
	_leds_off()
	if _locked or int(_clock * 12.0) % 2 == 0:
		_leds[v].albedo_color = _volley_color(v)
	_draw_warning(v)
	if _timer <= 0.0:
		_start_fire(v)


func _start_fire(v: int) -> void:
	_hide_lines()
	_stage = Stage.FIRE
	_shot_idx = 0
	_shot_timer = 0.0
	match v:
		Volley.ARROWS:
			_shots_left = maxi(arrow_count, 1)
		Volley.GRENADES:
			_shots_left = _targets.size()
			# ultima granada: stagger + voo maximo + pavio + folga
			_ring_hide_at = _clock + float(maxi(_shots_left - 1, 0)) * grenade_interval + 1.7 + grenade_fuse_tail + 0.4
		_:
			_shots_left = 1
	if _shots_left <= 0:
		_end_volley()


func _tick_fire(delta: float) -> void:
	var v: int = _volley()
	_shot_timer -= delta
	if _shot_timer > 0.0:
		return
	match v:
		Volley.ARROWS:
			_fire_arrow(_shot_idx)
			_shot_timer = arrow_interval
		Volley.GRENADES:
			_fire_grenade(_shot_idx)
			_shot_timer = grenade_interval
		_:
			_fire_missile()
	_shot_idx += 1
	_shots_left -= 1
	if _shots_left <= 0:
		_end_volley()


func _end_volley() -> void:
	# a varredura das flechas alterna (baixo-cima / cima-baixo): obriga a reler o ritmo
	if _volley() == Volley.ARROWS:
		_flip = not _flip
	_idx += 1
	_stage = Stage.WAIT
	if _idx >= sequence.size():
		_idx = 0
		_resting = true
		_timer = rest_time
		_cool_until = _clock + rest_time
	else:
		_resting = false
		_timer = gap_time


# ---------------------------------------------------------------- mira

func _muzzle(v: int) -> Vector3:
	var o: Vector2 = M_MISSILE
	if v == Volley.ARROWS:
		o = M_ARROW
	elif v == Volley.GRENADES:
		o = M_MORTAR
	return Vector3(global_position.x + facing * o.x, global_position.y + o.y, 0.0)


# angulo em relacao a horizontal da frente (positivo = para cima)
func _dir_at(ang: float) -> Vector3:
	return Vector3(cos(ang) * facing, sin(ang), 0.0)


func _track(v: int) -> void:
	if not is_instance_valid(_player):
		return
	if v == Volley.GRENADES:
		_track_grenades()
		return
	var to: Vector3 = Fx.center(_player) - _muzzle(v)
	var fwd: float = maxf(to.x * facing, 0.5)
	var lim: float = deg_to_rad(max_aim_deg)
	_aim_ang = clampf(atan2(to.y, fwd), -lim, lim)


# Alvos das granadas: uma sobre o player e as outras alternadas a cada `grenade_spacing`.
# So conta onde ha chao (nao apanha o vazio nem o telhado do proprio bunker).
func _track_grenades() -> void:
	_targets.clear()
	var pp: Vector3 = _player.global_position
	for i in clampi(grenade_count, 1, MAX_RINGS):
		var k: int = floori((i + 1) / 2.0)
		var side: float = 1.0 if i % 2 == 1 else -1.0
		var tx: float = pp.x + side * float(k) * grenade_spacing
		if (tx - global_position.x) * facing < 1.8:
			continue
		var r: Dictionary = _cast_static(Vector3(tx, pp.y + 1.0, 0.0), Vector3(tx, pp.y - 13.0, 0.0))
		if r.is_empty():
			continue
		_targets.append(Vector3(tx, (r.position as Vector3).y, 0.0))


# Primeiro StaticBody3D no caminho (ignora player, inimigos e outros corpos).
func _cast_static(from: Vector3, to: Vector3) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var excl: Array[RID] = []
	for i in 4:
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = excl
		var r: Dictionary = space.intersect_ray(q)
		if r.is_empty():
			return r
		if r.collider is StaticBody3D:
			return r
		excl.append(r.rid)
	return {}


func _ray_end(from: Vector3, dir: Vector3) -> Vector3:
	var to: Vector3 = from + dir * 40.0
	var r: Dictionary = _cast_static(from, to)
	if r.is_empty():
		return to
	return r.position


# ---------------------------------------------------------------- aviso

func _draw_warning(v: int) -> void:
	_line_mat.albedo_color = COL_LOCK if _locked else COL_TRACK
	var th: float = 1.9 if _locked else 1.0
	match v:
		Volley.ARROWS:
			var from: Vector3 = _muzzle(v)
			var half: float = float(maxi(arrow_count, 1) - 1) * 0.5 * deg_to_rad(arrow_fan_deg)
			_show_line(0, from, _dir_at(_aim_ang - half), th)
			_show_line(1, from, _dir_at(_aim_ang + half), th)
			_show_line(2, from, _dir_at(_aim_ang), th * 0.6)
		Volley.MISSILE:
			_show_line(0, _muzzle(v), _dir_at(_aim_ang), th * 1.4)
			_lines[1].visible = false
			_lines[2].visible = false
		_:
			_hide_lines()
			_ring_mat.albedo_color = Color(COL_LOCK if _locked else COL_GRENADE, 0.8)
			_show_rings()


func _show_line(i: int, from: Vector3, dir: Vector3, thick: float) -> void:
	var end: Vector3 = _ray_end(from, dir)
	var length: float = from.distance_to(end)
	var ln: MeshInstance3D = _lines[i]
	if length < 0.05:
		ln.visible = false
		return
	ln.visible = true
	ln.global_position = (from + end) * 0.5
	ln.global_rotation = Vector3(0.0, 0.0, atan2(end.y - from.y, end.x - from.x))
	ln.scale = Vector3(length, thick, thick)


func _hide_lines() -> void:
	for ln in _lines:
		ln.visible = false


func _show_rings() -> void:
	_rings_on = true
	for i in _rings.size():
		var r: MeshInstance3D = _rings[i]
		if i < _targets.size():
			r.visible = true
			r.global_position = Vector3(_targets[i].x, _targets[i].y + 0.06, 0.0)
		else:
			r.visible = false


func _set_rings_visible(on: bool) -> void:
	_rings_on = on
	if on:
		return
	for r in _rings:
		r.visible = false


# ---------------------------------------------------------------- disparos

func _flash(v: int) -> void:
	_last_v = v
	_flash_until = _clock + 0.16
	Fx.muzzle_flash(get_tree(), _muzzle(v))


func _fire_arrow(i: int) -> void:
	var n: int = maxi(arrow_count, 1)
	var k: int = (n - 1 - i) if _flip else i
	var ang: float = _aim_ang + (float(k) - float(n - 1) * 0.5) * deg_to_rad(arrow_fan_deg)
	var a = ArrowScript.new()
	a.dir = _dir_at(ang)
	a.speed = arrow_speed
	a.damage = arrow_damage
	a.hurt_enemies = hurt_enemies
	get_tree().current_scene.add_child(a)
	a.global_position = _muzzle(Volley.ARROWS)
	Fx.sfx(get_tree(), "shot", -10.0, 1.5)
	_flash(Volley.ARROWS)


# Arco balistico ate a faixa: tempo de voo t fixo, vx = dx/t, vy = dy/t + g*t/2
# (sem amortecimento, para cair exatamente onde a faixa mostra).
func _fire_grenade(i: int) -> void:
	if _grenade_scene == null or i >= _targets.size():
		return
	var from: Vector3 = _muzzle(Volley.GRENADES)
	var tgt: Vector3 = _targets[i]
	var dx: float = tgt.x - from.x
	var dy: float = tgt.y + 0.2 - from.y
	var t: float = clampf(absf(dx) / 9.0 + 0.7, 0.9, 1.7)
	var g = _grenade_scene.instantiate()
	g.source = Explosion.NEUTRAL if hurt_enemies else Explosion.ENEMY
	g.blast_damage = grenade_damage
	g.blast_radius = grenade_radius
	g.fuse_time = t + grenade_fuse_tail
	g.linear_damp = 0.0
	get_tree().current_scene.add_child(g)
	g.global_position = from
	g.linear_velocity = Vector3(dx / t, dy / t + 0.5 * _gravity * t, 0.0)
	Fx.sfx(get_tree(), "heavy", -6.0, 0.9)
	Fx.shake(get_tree(), 0.12)
	_flash(Volley.GRENADES)


func _fire_missile() -> void:
	if _missile_scene == null:
		return
	var m = _missile_scene.instantiate()
	m.dir = _dir_at(_aim_ang)
	m.locked_z = 0.0
	m.missile_speed = missile_speed
	m.damage = missile_damage
	m.blast_radius = missile_radius
	m.lifetime = 3.2
	if "blast_source" in m:
		m.blast_source = Explosion.NEUTRAL if hurt_enemies else Explosion.ENEMY
		m.hit_enemies = hurt_enemies
	get_tree().current_scene.add_child(m)
	m.global_position = _muzzle(Volley.MISSILE)
	Fx.sfx(get_tree(), "heavy", 0.0, 1.2)
	Fx.shake(get_tree(), 0.25)
	_flash(Volley.MISSILE)
