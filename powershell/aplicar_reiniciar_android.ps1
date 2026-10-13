# aplicar_reiniciar_android.ps1  (pacote 14)
# Corrige o botao Reiniciar que nao responde ao toque no Android.
# Causa: project.godot tem emulate_mouse_from_touch = false, e o Button so reage a mouse.
# Altera scripts/ui/hud.gd (3 patches exatos, tudo ou nada). Fechar o Godot antes (ou -Force).
param(
	[string]$ProjectPath = (Get-Location).Path,
	[switch]$Force
)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Lf([string]$path) { return ([System.IO.File]::ReadAllText($path)).Replace("`r`n", "`n") }
function Write-Lf([string]$path, [string]$text) { [System.IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8) }
function Lf([string]$s) { return $s.Replace("`r`n", "`n") }

if (-not $Force) {
	$g = Get-Process | Where-Object { $_.ProcessName -like 'Godot*' }
	if ($g) { Write-Error 'Feche o Godot antes de aplicar (ou use -Force).'; exit 1 }
}
$hudPath = Join-Path $ProjectPath 'scripts/ui/hud.gd'
if (-not (Test-Path $hudPath)) { Write-Error "Ficheiro nao encontrado: $hudPath"; exit 1 }

$patches = @(
	@{ Name = 'variavel'; Old = (Lf (@'
@onready var player: CharacterBody3D = get_node("../Player")
'@)) + "`n"; New = (Lf (@'
@onready var player: CharacterBody3D = get_node("../Player")
var _restarting: bool = false
'@)) + "`n" }

	@{ Name = 'botao maior'; Old = (Lf (@'
	restart_button.pressed.connect(_on_restart_pressed)
'@)) + "`n"; New = (Lf (@'
	restart_button.pressed.connect(_on_restart_pressed)
	# area de toque maior para o dedo
	restart_button.offset_left = -100.0
	restart_button.offset_right = 100.0
	restart_button.offset_top = -32.0
	restart_button.offset_bottom = 32.0
	restart_button.add_theme_font_size_override("font_size", 24)
'@)) + "`n" }

	@{ Name = 'toque e reinicio'; Old = (Lf (@'
func _on_restart_pressed() -> void:
	game_manager.restart_level()
'@)) + "`n"; New = (Lf (@'
func _input(event: InputEvent) -> void:
	# O project.godot tem emulate_mouse_from_touch = false (para o toque num botao nao disparar
	# o tiro), e assim o Button nao recebe toque no Android. O toque e tratado aqui.
	if not end_panel.visible:
		return
	if event is InputEventScreenTouch and event.pressed:
		if restart_button.get_global_rect().grow(16.0).has_point(event.position):
			_on_restart_pressed()
			get_viewport().set_input_as_handled()


func _on_restart_pressed() -> void:
	if _restarting:
		return # no editor, o clique gera o pressed do botao e tambem o toque emulado
	_restarting = true
	# o time_scale e global e sobrevive ao reload (ex: morrer durante o bullet time)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game_manager.restart_level()
'@)) + "`n" }

)

$hud = (Read-Lf $hudPath).TrimEnd("`n") + "`n"
if ($hud.Contains('_restarting')) { Write-Host 'hud.gd ja tem a correcao (pacote 14 ja aplicado).'; exit 0 }
$missing = @()
foreach ($p in $patches) {
	$count = ([regex]::Matches($hud, [regex]::Escape($p.Old))).Count
	if ($count -ne 1) { $missing += ("{0} (encontrado {1}x)" -f $p.Name, $count) }
}
if ($missing.Count -gt 0) {
	Write-Warning 'Trechos nao encontrados exatamente uma vez no hud.gd. NADA foi alterado:'
	$missing | ForEach-Object { Write-Warning "  - $_" }
	exit 1
}
$parent = Split-Path -Parent (Resolve-Path $ProjectPath)
$name = Split-Path -Leaf (Resolve-Path $ProjectPath)
$backup = Join-Path $parent ("{0}_backup_reiniciar_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $hudPath (Join-Path $backup 'hud.gd')
foreach ($p in $patches) {
	$i = $hud.IndexOf($p.Old)
	$hud = $hud.Substring(0, $i) + $p.New + $hud.Substring($i + $p.Old.Length)
}
Write-Lf $hudPath $hud
Write-Host "hud.gd atualizado. Backup em: $backup"
Write-Host 'Teste no Android: morra e toque em Reiniciar.'
