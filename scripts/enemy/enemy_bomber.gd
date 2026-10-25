extends "res://scripts/enemy/enemy.gd"
# DINAMITEIRO: corre para o player com dinamite. Perto, acende o pavio (pisca,
# aparece o raio da explosao) e rebenta ao fim de fuse_time.
#  - Matar de longe e seguro; a explosao da morte (NEUTRAL) apanha inimigos e barris
#    perto dele, e ferve o player se estiver dentro do raio. Mata-o longe dos outros!
#  - O pavio so conta quando age: o pulso eletrico (stun) congela-o.
#  - Rebentar sozinho (ENEMY) fere o player e barris, nao inimigos.
#  - Reféns morrem sempre com qualquer explosao (regra do jogo): cuidado onde o matas.
#  - Salta muros, salta de plataformas atras do player, nunca cai por distracao.
#  - Dropa dinamite com boa chance.

@export var charge_speed: float = 4.6
@export var trigger_range: float = 2.6
@export var fuse_time: float = 1.1
@export var fuse_speed_mul: float = 1.15
@export var blast_radius: float = 3.0
@export var blast_damage: int = 60
# atraso entre morrer e a explosao (visivel, como o chain_delay do barril)
@export var chain_delay: float = 0.1
@export var jump_speed: float = 7.0
@export var dynamite_pickup_path: String = "res://scenes/pickups/explosive_pickup.tscn"

var fuse_lit: bool = false
var fuse_timer: float = 0.0
var fuse_clock: float = 0.0
var hop_timer: float = 0.0
var bundle: Node3D
var bundle_mat: StandardMaterial3D
var fuse_label: Label3D
var blast_preview: MeshInstance3D
var preview_mat: StandardMaterial3D


func _ready() -> void:
	super._ready()
	_build_bundle()
	# a pool de drops (vida/municao) ganha dinamite a dobrar
	if ResourceLoader.exists(dynamite_pickup_path):
		var dyn := load(dynamite_pickup_path) as PackedScene
		if dyn != null:
			drop_scenes.append(dyn)
			drop_scenes.append(dyn)


func _physics_process(delta: float) -> void:
	hop_timer = maxf(hop_timer - delta, 0.0)
	super._physics_process(delta)


# ---------------------------------------------------------------- visual

func _build_bundle() -> void:
	bundle = Node3D.new()
	bundle.position = Vector3(0.0, 1.0, 0.32)
	add_child(bundle)
	bundle_mat = StandardMaterial3D.new()
	bundle_mat.albedo_color = Color(0.8, 0.1, 0.05)
	bundle_mat.emission_enabled = true
	bundle_mat.emission = Color(1.0, 0.35, 0.1)
	bundle_mat.emission_energy_multiplier = 0.3
	for i in range(3):
		var stick := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.07
		cm.bottom_radius = 0.07
		cm.height = 0.5
		stick.mesh = cm
		stick.material_override = bundle_mat
		stick.position = Vector3(-0.14 + 0.14 * float(i), 0.0, 0.0)
		stick.rotation_degrees = Vector3(0.0, 0.0, -8.0 + 8.0 * float(i))
		stick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bundle.add_child(stick)
	fuse_label = Label3D.new()
	fuse_label.text = "!!"
	fuse_label.font_size = 72
	fuse_label.pixel_size = 0.012
	fuse_label.modulate = Color(1.0, 0.25, 0.1)
	fuse_label.outline_modulate = Color(0, 0, 0, 1)
	fuse_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fuse_label.no_depth_test = true
	fuse_label.position = Vector3(0.0, 2.2, 0.0)
	fuse_label.visible = false
	add_child(fuse_label)
	# esfera translucida com o raio real da explosao (so com o pavio aceso)
	blast_preview = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = blast_radius
	sm.height = blast_radius * 2.0
	sm.radial_segments = 24
	sm.rings = 12
	blast_preview.mesh = sm
	preview_mat = StandardMaterial3D.new()
	preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview_mat.albedo_color = Color(1.0, 0.15, 0.05, 0.14)
	blast_preview.material_override = preview_mat
	blast_preview.position = Vector3(0.0, 1.0, 0.0)
	blast_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blast_preview.visible = false
	add_child(blast_preview)


func _update_fuse_fx(delta: float) -> void:
	var progress := 1.0 - clampf(fuse_timer / maxf(fuse_time, 0.01), 0.0, 1.0)
	fuse_clock += delta * lerpf(9.0, 30.0, progress)
	var on := sin(fuse_clock) > 0.0
	bundle_mat.emission_energy_multiplier = 5.0 if on else 0.3
	bundle_mat.albedo_color = Color(1.0, 1.0, 1.0) if on else Color(0.8, 0.1, 0.05)
	fuse_label.visible = on
	preview_mat.albedo_color.a = lerpf(0.10, 0.28, progress) if on else 0.06


# ---------------------------------------------------------------- estados

func _state_search(sees: bool) -> void:
	if sees:
		lost_timer = 0.0
		state = State.COMBAT
		return
	var dx := last_seen_x - global_position.x
	if absf(dx) < 0.3:
		velocity.x = 0.0
		home_x = global_position.x
		state = State.IDLE
		return
	facing = signf(dx)
	if is_on_floor() and _edge_ahead(facing):
		velocity.x = 0.0
	else:
		velocity.x = facing * charge_speed * 0.6
		if is_on_wall() and is_on_floor() and hop_timer <= 0.0:
			hop_timer = 1.0
			velocity.y = jump_speed


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		state = State.IDLE
		return
	var dx := player.global_position.x - global_position.x
	var dy := player.global_position.y - global_position.y
	var dist := absf(dx)
	var dir := signf(dx)
	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
	else:
		lost_timer += delta
		if not fuse_lit and lost_timer >= lose_sight_time:
			state = State.SEARCH
			return
	_face_player()
	if not fuse_lit and sees and dist <= trigger_range and absf(dy) < 2.0:
		_light_fuse()
	if fuse_lit:
		fuse_timer -= delta
		_update_fuse_fx(delta)
		if fuse_timer <= 0.0:
			_self_destruct()
			return
	var spd := charge_speed * (fuse_speed_mul if fuse_lit else 1.0)
	_charge(dir, dist, dy, spd)


func _light_fuse() -> void:
	fuse_lit = true
	fuse_timer = fuse_time
	fuse_clock = 0.0
	blast_preview.visible = true


func _charge(dir: float, dist: float, dy: float, spd: float) -> void:
	if dist < 0.9:
		velocity.x = 0.0
		return
	if is_on_floor() and _edge_ahead(dir):
		# bordo: se o player esta bem mais abaixo, atira-se atras dele; senao espera
		if dy < -0.8 and dist < 6.0 and hop_timer <= 0.0:
			hop_timer = 1.5
			velocity.y = jump_speed * 0.6
			velocity.x = dir * spd * 1.3
		else:
			velocity.x = 0.0
		return
	velocity.x = dir * spd
	# (a mais de 1,3 m: colado ao player nao salta para cima da cabeca dele)
	if is_on_floor() and hop_timer <= 0.0 and dist > 1.3 and (is_on_wall() or (dy > 0.8 and dist < 4.0)):
		hop_timer = 1.0
		velocity.y = jump_speed


func _edge_ahead(dirx: float) -> bool:
	var from := global_position + Vector3(dirx * 0.7, 0.4, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -1.6, 0.0))
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ---------------------------------------------------------------- explosao

# Pavio chegou ao fim: rebenta. ENEMY = fere player e barris, nao os aliados.
func _self_destruct() -> void:
	if dead:
		return
	dead = true
	var pos := Fx.center(self)
	Explosion.detonate(get_tree(), pos, blast_radius, blast_damage, Explosion.ENEMY, [get_rid()])
	Fx.shake(get_tree(), 0.35)
	queue_free()


# Morto a tiro: faz as recompensas normais, fica invisivel e rebenta pouco depois
# com NEUTRAL (apanha inimigos e barris por perto - e o player, se estiver no raio).
func _die() -> void:
	dead = true
	var pos := Fx.center(self)
	var tree := get_tree()
	fuse_label.visible = false
	blast_preview.visible = false
	visible = false
	collision_layer = 0
	collision_mask = 0
	Fx.death_burst(tree, pos)
	Fx.sfx(tree, "death", -4.0)
	if is_instance_valid(player) and player.has_method("hit_stop"):
		player.hit_stop(0.05)
	if special_reward > 0.0 and is_instance_valid(player) and player.has_method("add_special"):
		player.add_special(int(special_reward))
	_drop_loot()
	# o no continua vivo ate rebentar (um callback de um no libertado nao dispara)
	await tree.create_timer(chain_delay).timeout
	Explosion.detonate(tree, pos, blast_radius, blast_damage, Explosion.NEUTRAL, [get_rid()])
	Fx.shake(tree, 0.35)
	queue_free()
