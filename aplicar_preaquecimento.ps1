# Pacote 11 - pre-aquecimento (warm-up) para o travamento do primeiro tiro em Android
#
# O que faz:
#   1. Cria scripts/fx/warmup.gd (node que, no arranque do nivel, desenha uma vez
#      balas, pickups e uma explosao na frente da camara, escondido por uma cortina preta).
#   2. Adiciona um no "Warmup" ao scenes/levels/main.tscn (ext_resource + no, como o pacote 8).
#
# Nao toca em player.gd, fx.gd nem em nenhum outro script.
# Idempotente: se o main.tscn ja referencia warmup.gd, nao faz nada la.
#
# Uso (com o Godot FECHADO):
#   .\aplicar_preaquecimento.ps1 -ProjectPath "C:\caminho\bean-trigger"
#   (-Force ignora a verificacao do Godot aberto)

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

$scenePath  = Join-Path $root "scenes/levels/main.tscn"
$warmupPath = Join-Path $root "scripts/fx/warmup.gd"
if (-not (Test-Path $scenePath)) { throw "Nao encontrei $scenePath" }

# Backup numa pasta AO LADO do projeto (nao dentro, para o Godot nao importar copias)
$backup = Join-Path (Split-Path $root -Parent) ("bean-trigger_backup_pacote11_" + (Get-Date -Format "yyyyMMdd_HHmmss"))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $scenePath (Join-Path $backup "main.tscn")
if (Test-Path $warmupPath) { Copy-Item $warmupPath (Join-Path $backup "warmup.gd") }
Write-Host "Backup em: $backup"

# ---------------------------------------------------------------- warmup.gd
$gd = @'
extends Node
# Pre-aquece recursos e efeitos no arranque do nivel, para o primeiro tiro
# nao compilar shaders nem carregar recursos em pleno jogo (Android).
# As instancias ficam com process_mode desativado (sem fisica nem logica) e uma
# cortina preta esconde o pre-aquecimento. Nada aqui causa dano.

const SCENES := [
	"res://scenes/bullet/bullet.tscn",
	"res://scenes/enemy/enemy_bullet.tscn",
	"res://scenes/pickups/health_pickup.tscn",
	"res://scenes/pickups/ammo_pickup.tscn",
	"res://scenes/pickups/grenade_pickup.tscn",
]
const SFX_KINDS := ["shot", "hit", "boom", "death"]

@export var enabled: bool = true
# tempo da cortina preta, em segundos reais (deve cobrir a vida das particulas da explosao)
@export var cover_time: float = 0.5
# distancia a frente da camara onde os objetos sao desenhados
@export var distance: float = 8.0


func _ready() -> void:
	if enabled:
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

	# explosao (particulas + sons), sem dano: so o efeito
	Fx.explosion(get_tree(), pos, 1.0)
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
Write-Host "OK  scripts/fx/warmup.gd"

# ---------------------------------------------------------------- main.tscn
$txt = [System.IO.File]::ReadAllText($scenePath) -replace "`r`n", "`n"

if ($txt.Contains("scripts/fx/warmup.gd")) {
	Write-Host "SKIP main.tscn (ja referencia warmup.gd)"
}
else {
	$matches_ext = [regex]::Matches($txt, '(?m)^\[ext_resource [^\n]*\]\n')
	if ($matches_ext.Count -eq 0) {
		Write-Host "WARNING: nenhum [ext_resource] encontrado no main.tscn; nao alterei o ficheiro."
		Write-Host "         Manual: no Godot, adicione um Node filho de Main chamado Warmup e anexe scripts/fx/warmup.gd."
	}
	else {
		$last = $matches_ext[$matches_ext.Count - 1]
		$ext  = '[ext_resource type="Script" path="res://scripts/fx/warmup.gd" id="warmup_script"]' + "`n"
		$txt  = $txt.Insert($last.Index + $last.Length, $ext)

		$node = '[node name="Warmup" type="Node" parent="."]' + "`n" + 'script = ExtResource("warmup_script")' + "`n"
		$tail = [regex]::Match($txt, '(?m)^\[(connection|editable)')
		if ($tail.Success) {
			$txt = $txt.Insert($tail.Index, $node + "`n")
		}
		else {
			$txt = $txt.TrimEnd("`n") + "`n`n" + $node
		}
		[System.IO.File]::WriteAllText($scenePath, $txt, $utf8)
		Write-Host "OK  scenes/levels/main.tscn (no Warmup adicionado)"
	}
}

Write-Host ""
Write-Host "Pronto. Abra o Godot, rode o nivel e procure '[Warmup] concluido' no painel Output."
Write-Host "Se der erro de parse ou 'Identifier Fx not declared': feche o Godot, apague .godot/global_script_class_cache.cfg e reabra."
