# Pacote 11b - atualiza scripts/fx/warmup.gd (exige o pacote 11 ja aplicado)
#
# Mudancas em relacao ao pacote 11:
#   - Deixa de chamar Fx.explosion: essa funcao toca o "boom" a 0 dB e treme a camara (0,7),
#     o que acontecia a cada arranque de nivel. Agora usa Fx.muzzle_flash e Fx.burst
#     (mesmos materiais e meshes que o tiro, a faisca, a morte e a explosao usam).
#   - So corre uma vez por sessao (static var): os restarts do nivel deixam de repetir a cortina preta.
#   - cover_time por omissao 0,35 s (as particulas do aquecimento vivem 0,15 s).
#
# Uso (com o Godot FECHADO):
#   .\atualizar_preaquecimento.ps1 -ProjectPath "C:\caminho\bean-trigger"

param(
	[string]$ProjectPath = ".",
	[switch]$Force
)

$ErrorActionPreference = "Stop"
$utf8 = New-Object System.Text.UTF8Encoding($false)   # UTF-8 sem BOM

$root = (Resolve-Path $ProjectPath).Path
if (-not (Test-Path (Join-Path $root "project.godot"))) {
	throw "project.godot nao encontrado em $root"
}
if (-not $Force) {
	if (Get-Process -Name "Godot*" -ErrorAction SilentlyContinue) {
		throw "O Godot esta aberto. Feche-o (ou use -Force)."
	}
}

$warmupPath = Join-Path $root "scripts/fx/warmup.gd"
$scenePath  = Join-Path $root "scenes/levels/main.tscn"
if (-not (Test-Path $warmupPath)) { throw "warmup.gd nao existe: aplique primeiro o pacote 11." }
if (-not ([System.IO.File]::ReadAllText($scenePath)).Contains("scripts/fx/warmup.gd")) {
	Write-Host "WARNING: o main.tscn nao referencia warmup.gd; o no Warmup nao esta na cena."
}

# Backup numa pasta AO LADO do projeto
$backup = Join-Path (Split-Path $root -Parent) ("bean-trigger_backup_pacote11b_" + (Get-Date -Format "yyyyMMdd_HHmmss"))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $warmupPath (Join-Path $backup "warmup.gd")
Write-Host "Backup em: $backup"

$gd = @'
extends Node
# Pre-aquece recursos e efeitos no arranque do nivel, para o primeiro tiro
# nao compilar shaders nem carregar recursos em pleno jogo (Android).
# As instancias ficam com process_mode desativado (sem fisica nem logica) e uma
# cortina preta esconde o pre-aquecimento. Nada aqui causa dano, tremor ou som audivel.
# So corre uma vez por sessao: os shaders ficam em cache, entao os restarts nao repetem.

const SCENES := [
	"res://scenes/bullet/bullet.tscn",
	"res://scenes/enemy/enemy_bullet.tscn",
	"res://scenes/pickups/health_pickup.tscn",
	"res://scenes/pickups/ammo_pickup.tscn",
	"res://scenes/pickups/grenade_pickup.tscn",
]
const SFX_KINDS := ["shot", "hit", "boom", "death"]

static var _done: bool = false

@export var enabled: bool = true
# tempo da cortina preta, em segundos reais (as particulas do aquecimento vivem 0,15 s)
@export var cover_time: float = 0.35
# distancia a frente da camara onde os objetos sao desenhados
@export var distance: float = 8.0


func _ready() -> void:
	if enabled and not _done:
		_done = true
		_run()


func _run() -> void:
	# espera a camara e o player existirem
	await get_tree().process_frame
	await get_tree().process_frame

	var cam := get_viewport().get_camera_3d()
	if cam == null:
		push_warning("[Warmup] sem camara ativa; pre-aquecimento ignorado")
		return

	var t0 := Time.get_ticks_msec()

	# cortina preta por cima de tudo
	var layer := CanvasLayer.new()
	layer.layer = 100
	var cover := ColorRect.new()
	cover.color = Color.BLACK
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(cover)
	add_child(layer)

	var pos: Vector3 = cam.global_position - cam.global_transform.basis.z * distance
	var temp: Array = []

	# cenas: carregadas e desenhadas uma vez, sem logica nem fisica
	for path in SCENES:
		if not ResourceLoader.exists(path):
			continue
		var ps := load(path) as PackedScene
		if ps == null:
			continue
		var n := ps.instantiate()
		n.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(n)
		if n is Node3D:
			(n as Node3D).global_position = pos
		temp.append(n)

	# efeitos do Fx: flash de cano (esfera unshaded) e burst (CPUParticles3D + BoxMesh unshaded).
	# spark, death_burst e explosion usam exatamente estes dois caminhos, so mudam os numeros.
	# Nao chamamos Fx.explosion: toca o "boom" a 0 dB e treme a camara.
	Fx.muzzle_flash(get_tree(), pos)
	Fx.burst(get_tree(), pos, Color(1.0, 0.85, 0.3), 6, 1.0, 0.1, 0.15)

	# sons: inicializa o caminho de audio, praticamente inaudivel (-60 dB)
	for kind in SFX_KINDS:
		Fx.sfx(get_tree(), kind, -60.0, 1.0)

	# mantem a cortina com tempo real (ignora o time_scale)
	await get_tree().create_timer(cover_time, true, false, true).timeout

	for n in temp:
		if is_instance_valid(n):
			n.queue_free()
	layer.queue_free()
	print("[Warmup] concluido em %d ms" % (Time.get_ticks_msec() - t0))
'@
$gd = ($gd -replace "`r`n", "`n") + "`n"   # here-string perde a ultima quebra de linha: devolvida aqui
[System.IO.File]::WriteAllText($warmupPath, $gd, $utf8)
Write-Host "OK  scripts/fx/warmup.gd atualizado"
Write-Host ""
Write-Host "Pronto. Rode o nivel: '[Warmup] concluido' deve aparecer uma unica vez, mesmo com restarts."
