@tool
class_name PackEntry
extends Resource
# (@tool: o PackPickup le o catalogo no editor para montar o Inspector.)
# Item que o PackPickup pode entregar. As entradas NAO sao criadas a mao: o catalogo
# (PackEntry.catalog()) descobre sozinho tudo o que existe em resources/weapons e
# resources/explosives, mais Vida e Municao. Arma nova = aparece sozinha no pack.

enum Kind { WEAPON, EXPLOSIVE, HEALTH, AMMO }

const WEAPON_DIR := "res://resources/weapons"
const EXPLOSIVE_DIR := "res://resources/explosives"
# Ficheiros que nunca entram no pack (nome sem extensao).
const IGNORED: Array[String] = ["pistol", "titan_minigun", "barrel"]

static var _catalog: Array[PackEntry] = []
static var _catalog_ms: int = -100000

var id: String = ""
var label: String = ""
var kind: Kind = Kind.WEAPON
var weapon: WeaponData
var explosive: ExplosiveData


# Todos os itens possiveis. No jogo e montado 1 vez; no editor refaz a cada 3 s
# (para apanhar .tres novos sem reiniciar o Godot).
static func catalog() -> Array[PackEntry]:
	var now := Time.get_ticks_msec()
	var stale: bool = Engine.is_editor_hint() and now - _catalog_ms > 3000
	if _catalog.is_empty() or stale:
		_catalog = _build()
		_catalog_ms = now
	return _catalog


static func _build() -> Array[PackEntry]:
	var list: Array[PackEntry] = []
	for f in _resource_files(WEAPON_DIR):
		var base: String = f.get_basename()
		if IGNORED.has(base):
			continue
		var res = load(WEAPON_DIR + "/" + f)
		if res is WeaponData and int(res.get("max_ammo")) >= 0:
			var e := PackEntry.new()
			e.id = "weapon_" + base
			e.label = _label_of(res, base)
			e.kind = Kind.WEAPON
			e.weapon = res
			list.append(e)
	for f in _resource_files(EXPLOSIVE_DIR):
		var base: String = f.get_basename()
		if IGNORED.has(base):
			continue
		var res = load(EXPLOSIVE_DIR + "/" + f)
		if res is ExplosiveData:
			var e := PackEntry.new()
			e.id = "explosive_" + base
			e.label = _label_of(res, base)
			e.kind = Kind.EXPLOSIVE
			e.explosive = res
			list.append(e)
	var health := PackEntry.new()
	health.id = "health"
	health.label = "Vida"
	health.kind = Kind.HEALTH
	list.append(health)
	var ammo := PackEntry.new()
	ammo.id = "ammo"
	ammo.label = "Municao"
	ammo.kind = Kind.AMMO
	list.append(ammo)
	return list


# Resources de scripts sem @tool sao placeholders no editor: so ler propriedades (get), nunca metodos.
static func _label_of(res: Resource, fallback: String) -> String:
	var n = res.get("display_name")
	return String(n) if n != null and String(n) != "" else fallback


# Lista .tres/.res de uma pasta. No export o Godot renomeia para ".remap": tira o sufixo.
static func _resource_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		var name: String = f.trim_suffix(".remap")
		if (name.ends_with(".tres") or name.ends_with(".res")) and not out.has(name):
			out.append(name)
	out.sort()
	return out


func is_weapon() -> bool:
	return kind == Kind.WEAPON and weapon != null


# Entrega o item ao player. Devolve true se o player aproveitou.
# equip: so vale para armas (equipa a arma recebida).
func give(player: Node, equip: bool, health_amount: int, ammo_fraction: float, explosive_amount: int) -> bool:
	match kind:
		Kind.WEAPON:
			if weapon == null or not player.has_method("add_weapon"):
				return false
			player.add_weapon(weapon, equip)
			return true
		Kind.EXPLOSIVE:
			return explosive != null and player.has_method("add_explosive") and player.add_explosive(explosive, explosive_amount)
		Kind.HEALTH:
			return player.has_method("heal") and player.heal(health_amount)
		Kind.AMMO:
			return player.has_method("add_ammo_fraction") and player.add_ammo_fraction(ammo_fraction)
	return false
