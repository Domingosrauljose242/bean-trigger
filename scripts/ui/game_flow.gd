extends Node
## Autoload "GameFlow": catalogo de niveis, progresso, definicoes, transicoes,
## sons de UI e injecao automatica da camada de pausa em qualquer nivel.
## (Sem class_name de proposito: o nome global ja e o do autoload.)

const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const PROGRESS_FILE := "user://progress.cfg"
const SETTINGS_FILE := "user://settings.cfg"
const TOUCH_LAYOUT_FILE := "user://touch_layout.cfg" # o mesmo que o touch_controls grava
const BASE_PHYSICS_TICKS := 60
## TESTES: true = todos os niveis jogaveis abertos, sem precisar concluir o anterior.
## Por a false antes de publicar.
const TEST_UNLOCK_ALL := true
## Nivel de teste (primeiro do catalogo): nao conta para o progresso, nao bloqueia
## o nivel 1 e nao e aberto pelo JOGAR/CONTINUAR.
const TEST_LEVEL_ID := "test"

## Definicoes (persistem em user://settings.cfg)
var volume := 1.0
var haptics := true

## Catalogo. Para adicionar um nivel: acrescenta uma entrada com "path" real.
## "zones"/"hostage_zone"/"enemies"/"hostages" so alimentam o cartao no seletor.
var _levels: Array[Dictionary] = [
	{
		"id": "test", "number": 0, "name": "Teste",
		"tagline": "Jogador contra um lançador de mísseis.",
		"path": "res://scenes/levels/test.tscn", "accent": Color("ff8c42"),
		"zones": 1, "hostage_zone": -1, "enemies": 1, "hostages": 0, "soon": false,
	},
	{
		"id": "level_1", "number": 1, "name": "Primeiro Contacto",
		"tagline": "Mira, movimento e a primeira porta.",
		"path": "res://scenes/levels/level01.tscn", "accent": Color("ffb44a"),
		"zones": 3, "hostage_zone": -1, "enemies": 6, "hostages": 0, "soon": false,
	},
	{
		"id": "level_2", "number": 2, "name": "Abismo",
		"tagline": "Barris, granadas e um abismo.",
		"path": "res://scenes/levels/level02.tscn", "accent": Color("7be0a0"),
		"zones": 5, "hostage_zone": -1, "enemies": 7, "hostages": 0, "soon": false,
	},
	{
		"id": "level_3", "number": 3, "name": "Explosivos",
		"tagline": "Granadas, muros altos e barris em cadeia.",
		"path": "res://scenes/levels/level03.tscn", "accent": Color("f2c14e"),
		"zones": 4, "hostage_zone": -1, "enemies": 12, "hostages": 0, "soon": false,
	},
	{
		"id": "level_rooftops", "number": 4, "name": "Telhados",
		"tagline": "Nove tipos de inimigo, da rua à torre.",
		"path": "res://scenes/levels/level04.tscn", "accent": Color("6bd6ff"),
		"zones": 4, "hostage_zone": -1, "enemies": 13, "hostages": 0, "soon": false,
	},
	{
		"id": "level_5", "number": 5, "name": "Protocolo de Choque",
		"tagline": "O pulso elétrico: quando e onde gastá-lo.",
		"path": "res://scenes/levels/level05.tscn", "accent": Color("b48cff"),
		"zones": 4, "hostage_zone": -1, "enemies": 10, "hostages": 0, "soon": false,
	},
	{
		"id": "level_6", "number": 6, "name": "Combate Próximo",
		"tagline": "Corpo a corpo, knockback e não ficar encurralado.",
		"path": "res://scenes/levels/level06.tscn", "accent": Color("ff7a59"),
		"zones": 4, "hostage_zone": -1, "enemies": 8, "hostages": 0, "soon": false,
	},
	{
		"id": "level_7", "number": 7, "name": "Alturas Mortais",
		"tagline": "Torres, snipers e salto duplo.",
		"path": "res://scenes/levels/level07.tscn", "accent": Color("59d6c8"),
		"zones": 4, "hostage_zone": -1, "enemies": 8, "hostages": 0, "soon": false,
	},
	{
		"id": "level_8", "number": 8, "name": "Terreno Armadilhado",
		"tagline": "Espetos, lasers, fogo e um fio de detonação. Olha onde pisas.",
		"path": "res://scenes/levels/level08.tscn", "accent": Color("ffd166"),
		"zones": 4, "hostage_zone": 2, "enemies": 9, "hostages": 1, "soon": false,
	},
	{
		"id": "level_9", "number": 9, "name": "Território Inimigo",
		"tagline": "Combate tático: decide qual é a ameaça prioritária.",
		"path": "res://scenes/levels/level09.tscn", "accent": Color("ef476f"),
		"zones": 4, "hostage_zone": -1, "enemies": 14, "hostages": 0, "soon": false,
	},
	{
		"id": "level_10", "number": 10, "name": "Reação em Cadeia",
		"tagline": "Barris, bombers e pulso: o cenário é a tua arma.",
		"path": "res://scenes/levels/level10.tscn", "accent": Color("ff6b35"),
		"zones": 4, "hostage_zone": -1, "enemies": 14, "hostages": 0, "soon": false,
	},
	{
		"id": "level_11", "number": 11, "name": "A Execução",
		"tagline": "Dois helicópteros largam 30 inimigos. Sobrevive às vagas.",
		"path": "res://scenes/levels/level11.tscn", "accent": Color("ff4d5e"),
		"zones": 1, "hostage_zone": -1, "enemies": 30, "hostages": 0, "soon": false,
	},
	{
		"id": "level_brutal", "number": 12, "name": "Complexo Brutal",
		"tagline": "30 inimigos. 1 refém. Sem desculpas.",
		"path": "res://scenes/levels/level_brutal_complex.tscn", "accent": Color("9b5de5"),
		"zones": 6, "hostage_zone": 3, "enemies": 30, "hostages": 1, "soon": false,
	},
	{
		"id": "level_1_original", "number": 13, "name": "Contacto Original",
		"tagline": "A versão anterior do nível 1, intacta.",
		"path": "res://scenes/levels/level_1_original.tscn", "accent": Color("d98a3a"),
		"zones": 3, "hostage_zone": 1, "enemies": 5, "hostages": 1, "soon": false,
	},
]

var _progress := ConfigFile.new()
var _busy := false
var _sfx: Dictionary = {}
var _sfx_player: AudioStreamPlayer
var _fx_layer: CanvasLayer
var _veil: ColorRect
var _card: Control
var _card_kicker: Label
var _card_name: Label
var _card_bar: ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	_progress.load(PROGRESS_FILE)
	apply_volume()
	_build_fx_layer()
	_build_sfx()
	get_tree().node_added.connect(_on_node_added)


# ---------------------------------------------------------------- catalogo
func levels() -> Array[Dictionary]:
	return _levels


func level_index(id: String) -> int:
	for i in _levels.size():
		if _levels[i]["id"] == id:
			return i
	return -1


func level_id_for_path(path: String) -> String:
	for d in _levels:
		if d["path"] != "" and d["path"] == path:
			return d["id"]
	return ""


func is_playable(i: int) -> bool:
	if i < 0 or i >= _levels.size():
		return false
	var d := _levels[i]
	return not d["soon"] and ResourceLoader.exists(d["path"])


func is_completed(id: String) -> bool:
	return bool(_progress.get_value(id, "done", false))


func best_time(id: String) -> float:
	return float(_progress.get_value(id, "best", -1.0))


func is_unlocked(i: int) -> bool:
	if TEST_UNLOCK_ALL and is_playable(i):
		return true
	var prev := i - 1
	if prev >= 0 and _levels[prev]["id"] == TEST_LEVEL_ID:
		prev -= 1
	return i == 0 or prev < 0 or is_completed(_levels[prev]["id"])


## &"soon" | &"locked" | &"done" | &"new"
func level_state(i: int) -> StringName:
	if not is_playable(i):
		return &"soon"
	if not is_unlocked(i):
		return &"locked"
	return &"done" if is_completed(_levels[i]["id"]) else &"new"


func completed_count() -> int:
	var n := 0
	for d in _levels:
		if is_completed(d["id"]):
			n += 1
	return n


func playable_count() -> int:
	var n := 0
	for i in _levels.size():
		if is_playable(i):
			n += 1
	return n


## Nivel a abrir no "JOGAR/CONTINUAR": o primeiro desbloqueado por concluir.
func continue_id() -> String:
	var last := ""
	for i in _levels.size():
		if not is_playable(i) or not is_unlocked(i) or _levels[i]["id"] == TEST_LEVEL_ID:
			continue
		last = _levels[i]["id"]
		if not is_completed(last):
			return last
	return last


func has_progress() -> bool:
	return completed_count() > 0


## Id do nivel seguinte, se existir e estiver jogavel/desbloqueado.
func next_id_after(id: String) -> String:
	var i := level_index(id) + 1
	if level_index(id) >= 0 and is_playable(i) and is_unlocked(i):
		return _levels[i]["id"]
	return ""


## Devolve true se bateu um tempo anterior (recorde a sério).
func record_completion(id: String, t: float) -> bool:
	if id == "":
		return false
	var prev := best_time(id)
	var better := prev < 0.0 or t < prev
	_progress.set_value(id, "done", true)
	if better:
		_progress.set_value(id, "best", t)
	_progress.save(PROGRESS_FILE)
	return better and prev >= 0.0


func reset_progress() -> void:
	_progress.clear()
	_progress.save(PROGRESS_FILE)


func reset_touch_layout() -> void:
	if FileAccess.file_exists(TOUCH_LAYOUT_FILE):
		DirAccess.remove_absolute(TOUCH_LAYOUT_FILE)


# ---------------------------------------------------------------- definicoes
func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_FILE) == OK:
		volume = clampf(float(cf.get_value("audio", "volume", 1.0)), 0.0, 1.0)
		haptics = bool(cf.get_value("ui", "haptics", true))


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "volume", volume)
	cf.set_value("ui", "haptics", haptics)
	cf.save(SETTINGS_FILE)


func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume < 0.01)


func haptic(ms: int = 12) -> void:
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


# ---------------------------------------------------------------- navegacao
func is_busy() -> bool:
	return _busy


func start_level(id: String) -> void:
	var i := level_index(id)
	if not is_playable(i):
		return
	var d := _levels[i]
	sfx(&"go")
	_go(d["path"], "NÍVEL %d" % int(d["number"]), String(d["name"]), d["accent"])


func restart_level() -> void:
	if _busy:
		return
	_busy = true
	await _fade(1.0, 0.18)
	reset_engine_state()
	get_tree().reload_current_scene()
	await get_tree().process_frame
	await get_tree().process_frame
	await _fade(0.0, 0.22)
	_busy = false


func open_menu() -> void:
	_go(MENU_SCENE)


func quit_game() -> void:
	get_tree().quit()


## O jogo mexe em time_scale (bullet time/hit-stop) e physics ticks: repor ao sair.
func reset_engine_state() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = BASE_PHYSICS_TICKS
	get_tree().paused = false


func _go(path: String, title: String = "", sub: String = "", accent: Color = UIKit.ACCENT) -> void:
	if _busy:
		return
	_busy = true
	await _fade(1.0, 0.2)
	reset_engine_state()
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("GameFlow: nao consegui abrir %s (erro %d)" % [path, err])
		await _fade(0.0, 0.2)
		_busy = false
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if title != "":
		await _show_card(title, sub, accent)
	await _fade(0.0, 0.25)
	_busy = false


# ---------------------------------------------------------------- transicao
func _build_fx_layer() -> void:
	_fx_layer = CanvasLayer.new()
	_fx_layer.layer = 120
	add_child(_fx_layer)
	_veil = ColorRect.new()
	_veil.color = UIKit.INK
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.modulate.a = 0.0
	_veil.visible = false
	_fx_layer.add_child(_veil)
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.modulate.a = 0.0
	_card.visible = false
	_fx_layer.add_child(_card)
	_card_kicker = UIKit.make_label("", 38, UIKit.ACCENT)
	_card_name = UIKit.make_label("", 92, UIKit.PAPER, true, Vector2(5, 6))
	_card_bar = ColorRect.new()
	_card_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_bar.size = Vector2(220, 8)
	_card.add_child(_card_bar)
	_card.add_child(_card_kicker)
	_card.add_child(_card_name)


func _fade(to: float, t: float) -> void:
	_veil.visible = true
	var tw := create_tween().set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(_veil, "modulate:a", to, t)
	if to <= 0.0:
		tw.tween_property(_card, "modulate:a", 0.0, t)
	await tw.finished
	if to <= 0.0:
		_veil.visible = false
		_card.visible = false


func _show_card(title: String, sub: String, accent: Color) -> void:
	_card_kicker.text = title
	_card_name.text = sub.to_upper()
	_card_bar.color = accent
	_card_kicker.modulate = accent
	_card_kicker.reset_size()
	_card_name.reset_size()
	var vp := get_viewport().get_visible_rect().size
	var total_h := _card_kicker.size.y + _card_name.size.y + 6.0
	var y := (vp.y - total_h) * 0.5
	_card_kicker.position = Vector2((vp.x - _card_kicker.size.x) * 0.5, y)
	_card_name.position = Vector2((vp.x - _card_name.size.x) * 0.5, y + _card_kicker.size.y - 6.0)
	_card_bar.position = Vector2((vp.x - 220.0) * 0.5, y + total_h + 4.0)
	_card.visible = true
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_card, "modulate:a", 1.0, 0.16)
	await tw.finished
	await get_tree().create_timer(0.85, true, false, true).timeout


# ---------------------------------------------------------------- sons de UI
func _build_sfx() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.volume_db = -8.0
	add_child(_sfx_player)
	_sfx[&"tap"] = _blip(720.0, 0.05, 0.55, 0.45)
	_sfx[&"go"] = _blip(520.0, 0.16, 0.6, 1.1)
	_sfx[&"deny"] = _blip(190.0, 0.13, 0.7, -0.25)


func _blip(freq: float, dur: float, gain: float, slide: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		ph += TAU * freq * (1.0 + slide * t) / float(rate)
		var env := pow(1.0 - t, 2.0) * minf(1.0, float(i) / 80.0)
		var s := (sin(ph) * 0.7 + sin(ph * 2.0) * 0.2) * env * gain
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func sfx(name: StringName) -> void:
	if _sfx.has(name) and _sfx_player:
		_sfx_player.stream = _sfx[name]
		_sfx_player.play()


# ---------------------------------------------------------------- injecao da pausa
## Qualquer cena com um node no grupo "player" ganha o botao de pausa, o menu de
## pausa e os ecras de vitoria/derrota, sem editar os niveis.
func _on_node_added(n: Node) -> void:
	if n.is_in_group("player"):
		call_deferred("_attach_pause_layer")


## Garante que a cena atual tem a camada de pausa. Usado pelo botao de pausa
## quando o jogador toca antes de a injecao em diferido ter corrido.
func ensure_pause_layer() -> void:
	_attach_pause_layer()


func _attach_pause_layer() -> void:
	var scene := get_tree().current_scene
	if scene == null or scene.has_node("PauseLayer"):
		return
	var layer := PauseLayer.new()
	layer.name = "PauseLayer"
	scene.add_child(layer)
