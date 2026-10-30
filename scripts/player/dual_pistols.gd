extends Node
## Duas pistolas nas maos do player. So visiveis quando a arma ativa e a pistola padrao
## (as outras armas mantem-se como estavam). Criado pelo player.gd no _ready.

const PISTOL_SCENE := "res://models/player/weapons/pistol.glb"
# O esqueleto do Mixamo vive num Armature com escala 100: o modelo (em metros) leva 0.01.
const PISTOL_SCALE := 0.01
# Ajuste fino na mao (espaco do osso; 1 unidade = 100 m por causa do Armature a escala 100, ex.: 0.0004 = 4 cm) e rotacao em graus.
const HAND_OFFSET := Vector3.ZERO
const HAND_ROTATION_DEG := Vector3(-90.0, 0.0, 0.0)
# Ponta do cano no espaco do modelo da pistola (metros, antes da escala). As balas saem daqui.
const TIP_LOCAL := Vector3(0.0, 0.03, 0.235)

var player: CharacterBody3D
var _pistols: Array[Node3D] = []
var _tips: Array[Node3D] = []
var _muzzle_default := Vector3.ZERO
var _shown := false

func _ready() -> void:
	if player == null:
		player = owner as CharacterBody3D
	if player.get("muzzle") != null:
		_muzzle_default = player.muzzle.position
	var skeleton := player.get_node_or_null("Model/base/Armature/Skeleton3D") as Skeleton3D
	var scene := load(PISTOL_SCENE) as PackedScene
	if skeleton == null or scene == null:
		push_warning("DualPistols: esqueleto ou modelo da pistola nao encontrado")
		return
	for bone_name in ["RightHand", "LeftHand"]:
		if skeleton.find_bone(bone_name) < 0:
			continue
		var att := BoneAttachment3D.new()
		att.name = "Pistol_" + bone_name
		att.bone_name = bone_name
		skeleton.add_child(att)
		var gun := scene.instantiate() as Node3D
		gun.scale = Vector3.ONE * PISTOL_SCALE
		gun.position = HAND_OFFSET
		gun.rotation_degrees = HAND_ROTATION_DEG
		att.add_child(gun)
		var tip := Marker3D.new()
		tip.name = "Tip"
		tip.position = TIP_LOCAL
		gun.add_child(tip)
		_tips.append(tip)
		_pistols.append(att)
	if player.has_signal("weapon_changed"):
		player.weapon_changed.connect(_on_weapon_changed)
	_refresh()

func _on_weapon_changed(_w: WeaponData, _m: int, _r: int, _rl: bool) -> void:
	_refresh()

func _refresh() -> void:
	var show := false
	if player.get("dual_pistols") == true and player.has_method("current_weapon"):
		show = player.current_weapon() == player.get("default_weapon")
	for p in _pistols:
		p.visible = show
	_shown = show and not _tips.is_empty()
	if not _shown and player.get("muzzle") != null and player.get("titan") == null:
		player.muzzle.position = _muzzle_default

func _process(_delta: float) -> void:
	# Enquanto as pistolas estao ativas, o Muzzle segue a ponta do cano: as balas (e a mira) saem da pistola.
	# As duas pistolas ficam no mesmo sitio, por isso as duas balas saem da mesma posicao e direcao.
	if not _shown or player.get("titan") != null:
		return
	var tip_pos: Vector3 = _tips[0].global_position
	tip_pos.z = player.global_position.z
	player.muzzle.global_position = tip_pos

