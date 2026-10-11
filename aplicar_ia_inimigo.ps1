# aplicar_ia_inimigo.ps1
# Substitui scripts/enemy/enemy.gd por uma IA com estados (parado/patrulha, alerta,
# combate, busca). Faz backup ao lado do projeto. Rodar na raiz do projeto, Godot FECHADO.
param([switch]$Force)

$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
if (-not (Test-Path "$root\project.godot")) { throw "Rode este script na raiz do projeto (onde esta o project.godot)." }
if ((Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue) -and -not $Force) {
	throw "Feche o Godot antes (ou use -Force)."
}

# backup fora do projeto
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$backup = Join-Path (Split-Path $root -Parent) "bean-trigger_backup_ia_$stamp"
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item "$root\scripts\enemy\enemy.gd" "$backup\enemy.gd" -ErrorAction SilentlyContinue
Copy-Item "$root\scenes\enemy\enemy.tscn" "$backup\enemy.tscn" -ErrorAction SilentlyContinue
Write-Host "Backup em: $backup"

$utf8 = New-Object System.Text.UTF8Encoding($false)

$enemyGd = @'
extends CharacterBody3D
# IA do inimigo por estados:
#  IDLE   -> parado (ou patrulha curta se patrol_distance > 0)
#  ALERT  -> viu o player; pausa de reacao antes de agir
#  COMBAT -> mantem distancia preferida e atira em rajadas
#  SEARCH -> perdeu o player de vista; vai ate a ultima posicao conhecida

enum State { IDLE, ALERT, COMBAT, SEARCH }

@export var max_health: int = 3
@export var vision_range: float = 10.0
@export var attack_range: float = 9.0
# distancia que o inimigo tenta manter do player (e a margem aceita)
@export var preferred_range: float = 6.0
@export var range_tolerance: float = 1.5
@export var move_speed: float = 2.5
# 0 = fica parado quando ocioso
@export var patrol_distance: float = 0.0
# tempo entre ver o player e comecar a agir (da chance ao jogador)
@export var reaction_time: float = 0.45
@export var fire_cooldown: float = 1.5
@export var burst_count: int = 1
@export var burst_interval: float = 0.18
# tempo sem ver o player ate desistir e ir procurar
@export var lose_sight_time: float = 2.0
# barra de especial dada ao player ao morrer (0 = desligado)
@export var special_reward: float = 0.0
@export var bullet_scene: PackedScene

var health: int
var state: State = State.IDLE
var player: Node3D
var facing: float = -1.0
var locked_z: float = 0.0
var home_x: float = 0.0
var patrol_dir: float = 1.0
var alert_timer: float = 0.0
var cooldown: float = 0.0
var shots_left: int = 0
var burst_timer: float = 0.0
var lost_timer: float = 0.0
var last_seen_x: float = 0.0
var flash_timer: float = 0.0
var dead: bool = false
var mesh: MeshInstance3D
var original_override: Material
var flash_mat: StandardMaterial3D
var muzzle: Node3D
var muzzle_x: float = 0.6
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group("enemy")
	health = max_health
	locked_z = global_position.z
	home_x = global_position.x
	muzzle = get_node_or_null("Muzzle") as Node3D
	if muzzle and absf(muzzle.position.x) > 0.01:
		muzzle_x = absf(muzzle.position.x)
	mesh = _find_mesh(self)
	if mesh:
		original_override = mesh.material_override
	flash_mat = StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1, 0.1, 0.1)
	if bullet_scene == null:
		bullet_scene = load("res://scenes/enemy/enemy_bullet.tscn")


func _find_mesh(node: Node) -> MeshInstance3D:
	for child in node.get_children():
		if child is MeshInstance3D:
			return child
		var found := _find_mesh(child)
		if found:
			return found
	return null


func _physics_process(delta: float) -> void:
	if dead:
		return
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node3D
	if not is_on_floor():
		velocity.y -= gravity * delta
	cooldown = maxf(cooldown - delta, 0.0)
	_update_flash(delta)

	var sees := _can_see_player()
	match state:
		State.IDLE:
			_state_idle(sees)
		State.ALERT:
			_state_alert(delta)
		State.COMBAT:
			_state_combat(delta, sees)
		State.SEARCH:
			_state_search(sees)

	move_and_slide()
	global_position.z = locked_z


func _state_idle(sees: bool) -> void:
	if sees:
		_enter_alert(reaction_time)
		return
	if patrol_distance <= 0.0:
		velocity.x = 0.0
		return
	var target := home_x + patrol_dir * patrol_distance
	if absf(global_position.x - target) < 0.15:
		patrol_dir *= -1.0
	facing = patrol_dir
	velocity.x = patrol_dir * move_speed * 0.5


func _state_alert(delta: float) -> void:
	velocity.x = 0.0
	_face_player()
	alert_timer -= delta
	if alert_timer <= 0.0:
		lost_timer = 0.0
		state = State.COMBAT


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		state = State.IDLE
		return
	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
	else:
		lost_timer += delta
		shots_left = 0
		if lost_timer >= lose_sight_time:
			state = State.SEARCH
			return

	_face_player()
	var dx := player.global_position.x - global_position.x
	var dist := absf(dx)
	var dir := signf(dx)
	if dist > preferred_range + range_tolerance:
		velocity.x = dir * move_speed
	elif dist < preferred_range - range_tolerance:
		velocity.x = -dir * move_speed
	else:
		velocity.x = 0.0

	if sees and dist <= attack_range:
		_handle_fire(delta)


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
	velocity.x = facing * move_speed


func _handle_fire(delta: float) -> void:
	if shots_left > 0:
		burst_timer -= delta
		if burst_timer <= 0.0:
			_shoot()
			shots_left -= 1
			burst_timer = burst_interval
			if shots_left == 0:
				cooldown = fire_cooldown
	elif cooldown <= 0.0:
		shots_left = maxi(burst_count, 1)
		burst_timer = 0.0


func _enter_alert(time: float) -> void:
	state = State.ALERT
	alert_timer = time
	velocity.x = 0.0


func _face_player() -> void:
	if is_instance_valid(player):
		var dx := player.global_position.x - global_position.x
		if absf(dx) > 0.05:
			facing = signf(dx)


func _can_see_player() -> bool:
	if not is_instance_valid(player):
		return false
	var from := global_position + Vector3(0, 1.0, 0)
	var to := player.global_position + Vector3(0, 1.0, 0)
	if from.distance_to(to) > vision_range:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var exclude: Array[RID] = [get_rid()]
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())
	query.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _shoot() -> void:
	if bullet_scene == null:
		return
	var bullet := bullet_scene.instantiate()
	if bullet.has_method("set_initial_direction"):
		bullet.set_initial_direction(facing)
	elif "direction" in bullet:
		bullet.direction = facing
	get_tree().current_scene.add_child(bullet)
	var y_off := 1.0
	if muzzle:
		y_off = muzzle.position.y
	bullet.global_position = global_position + Vector3(facing * muzzle_x, y_off, 0.0)


func take_damage(amount: int) -> void:
	if dead:
		return
	health -= amount
	flash_timer = 0.15
	if mesh:
		mesh.material_override = flash_mat
	# tomar tiro alerta o inimigo mesmo fora da visao
	if state == State.IDLE or state == State.SEARCH:
		if is_instance_valid(player):
			last_seen_x = player.global_position.x
		_enter_alert(reaction_time * 0.5)
	if health <= 0:
		_die()


func _die() -> void:
	dead = true
	if special_reward > 0.0 and is_instance_valid(player) and player.has_method("add_special"):
		player.add_special(special_reward)
	queue_free()


func _update_flash(delta: float) -> void:
	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0 and mesh:
			mesh.material_override = original_override
'@

[System.IO.File]::WriteAllText("$root\scripts\enemy\enemy.gd", ($enemyGd -replace "`r`n", "`n"), $utf8)
Write-Host "enemy.gd atualizado."

# garante que a raiz do inimigo seja CharacterBody3D (precisa de move_and_slide)
$tscnPath = "$root\scenes\enemy\enemy.tscn"
$tscn = [System.IO.File]::ReadAllText($tscnPath)
$m = [regex]::Match($tscn, '(?m)^\[node name="[^"]+" type="(\w+)"(?![^\]]*parent=)')
if ($m.Success) {
	$type = $m.Groups[1].Value
	if ($type -eq 'CharacterBody3D') {
		Write-Host "enemy.tscn ja e CharacterBody3D."
	} elseif ($type -in 'StaticBody3D', 'AnimatableBody3D') {
		$new = $m.Value.Replace("type=`"$type`"", 'type="CharacterBody3D"')
		$tscn = $tscn.Replace($m.Value, $new)
		[System.IO.File]::WriteAllText($tscnPath, $tscn, $utf8)
		Write-Host "enemy.tscn: raiz convertida de $type para CharacterBody3D."
	} else {
		Write-Warning "Raiz do enemy.tscn e $type. Troque manualmente para CharacterBody3D (botao direito no no > Change Type)."
	}
} else {
	Write-Warning "Nao consegui identificar a raiz do enemy.tscn. Confira se e CharacterBody3D."
}

Write-Host "Pronto. Abra o Godot e confira o painel Output."
