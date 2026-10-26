@tool
extends Area3D
# Pack: pickup que entrega varios itens de uma vez (armas, explosivos, vida, municao).
#
# O catalogo de itens e AUTOMATICO (PackEntry.catalog()): tudo o que existir em
# resources/weapons e resources/explosives, mais Vida e Municao. No Inspector, grupo
# "Itens", cada item tem um seletor:
#   Sorteio = pode sair no sorteio (padrao)
#   Sempre  = entra sempre no pack
#   Fora    = nunca sai neste pack
# Total de itens = sorteado entre min_items e max_items (2 a 5), contando os "Sempre";
# o resto vem dos "Sorteio", sem repetir. Para um pack 100 % fixo: marcar os que queres
# como Sempre e o resto como Fora. O sorteio acontece 1 vez, quando o pack nasce.
#
# So e consumido se o player aproveitar pelo menos 1 item (fica no chao ate poder).

@export_group("Quantidade")
@export_range(2, 5) var min_items: int = 2
@export_range(2, 5) var max_items: int = 5

@export_group("Entrega")
# equipa a primeira arma que o pack entregar
@export var equip_first_weapon: bool = true
# pontos de vida do item Vida
@export var health_amount: int = 40
# fracao (0 a 1) da municao maxima do item Municao
@export_range(0.0, 1.0, 0.05) var ammo_fraction: float = 0.5
# -1 = usa o pickup_amount de cada explosivo
@export var explosive_amount: int = -1

@export_group("Visual")
@export var bob_height: float = 0.15
@export var spin_speed: float = 2.0
# 0 = nunca some
@export var lifetime: float = 0.0

# So guarda o que foge ao padrao: id do item -> 1 (Sempre) ou 2 (Fora). Item novo = Sorteio.
@export_storage var modes: Dictionary = {}

var _items: Array[PackEntry] = []
var base_y: float = 0.0
var time: float = 0.0


# ---------- Inspector dinamico (um seletor por item do catalogo) ----------

func _get_property_list() -> Array:
	var props: Array = []
	props.append({"name": "Itens", "type": TYPE_NIL, "usage": PROPERTY_USAGE_GROUP, "hint_string": "item_"})
	for e in PackEntry.catalog():
		props.append({
			"name": "item_" + e.id,
			"type": TYPE_INT,
			"usage": PROPERTY_USAGE_EDITOR,
			"hint": PROPERTY_HINT_ENUM,
			"hint_string": "Sorteio,Sempre,Fora",
		})
	return props


func _get(property: StringName) -> Variant:
	var p := String(property)
	if p.begins_with("item_"):
		return int(modes.get(p.substr(5), 0))
	return null


func _set(property: StringName, value: Variant) -> bool:
	var p := String(property)
	if not p.begins_with("item_"):
		return false
	var id := p.substr(5)
	if int(value) == 0:
		modes.erase(id)
	else:
		modes[id] = int(value)
	return true


# ---------- Jogo ----------

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	base_y = position.y
	_items = _roll_items()
	var label := get_node_or_null("Count") as Label3D
	if label != null:
		label.text = "x%d" % _items.size()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	time += delta
	position.y = base_y + sin(time * 3.0) * bob_height
	rotation.y += spin_speed * delta
	if lifetime > 0.0:
		lifetime -= delta
		if lifetime <= 0.0:
			queue_free()


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	# Checa todo frame (nao so na entrada): o pack fica no chao ate o player poder usa-lo.
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and _collect(body):
			Fx.sfx(get_tree(), "pickup", -6.0)
			queue_free()
			return


func _roll_items() -> Array[PackEntry]:
	var always: Array[PackEntry] = []
	var pool: Array[PackEntry] = []
	for e in PackEntry.catalog():
		match int(modes.get(e.id, 0)):
			0:
				pool.append(e)
			1:
				always.append(e)
	pool.shuffle()
	var lo: int = clampi(mini(min_items, max_items), 2, 5)
	var hi: int = clampi(maxi(min_items, max_items), 2, 5)
	var total: int = randi_range(lo, hi)
	var result: Array[PackEntry] = always.duplicate()
	var extra: int = clampi(total - always.size(), 0, pool.size())
	for i in extra:
		result.append(pool[i])
	if result.is_empty():
		push_warning("PackPickup '%s': todos os itens estao 'Fora'; o pack nao entrega nada." % name)
	return result


func _collect(player: Node) -> bool:
	var any := false
	var equipped := false
	for e in _items:
		var equip: bool = equip_first_weapon and not equipped and e.is_weapon()
		if e.give(player, equip, health_amount, ammo_fraction, explosive_amount):
			any = true
			if equip:
				equipped = true
	return any
