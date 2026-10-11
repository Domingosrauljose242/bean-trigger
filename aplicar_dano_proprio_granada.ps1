# aplicar_dano_proprio_granada.ps1
# A explosao da granada do player passa a ferir tambem o proprio player
# (a do barril ja e NEUTRAL, que fere todos).
# - player.gd:  novo export grenade_self_damage (true) e source NEUTRAL quando ligado
# - grenade.gd: detonar por impacto em inimigos tambem quando a granada e do player
#               com source NEUTRAL (senao deixaria de explodir ao tocar num inimigo)
# Uso (Godot FECHADO):
#   .\aplicar_dano_proprio_granada.ps1
#   .\aplicar_dano_proprio_granada.ps1 -ProjectPath "C:\caminho\bean-trigger"
#   .\aplicar_dano_proprio_granada.ps1 -Force

param(
	[string]$ProjectPath = (Get-Location).Path,
	[switch]$Force
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)   # UTF-8 SEM BOM

function Read-Lf([string]$Path) {
	return ([System.IO.File]::ReadAllText($Path)) -replace "`r`n", "`n"
}
function Write-Lf([string]$Path, [string]$Text) {
	[System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $utf8)
}
function Apply-Patch([ref]$Text, [string]$Label, [string]$Old, [string]$New) {
	$ord = [System.StringComparison]::Ordinal
	$idx = $Text.Value.IndexOf($Old, $ord)
	if ($idx -lt 0) {
		Write-Warning "WARNING: trecho nao encontrado ($Label)."
		return $false
	}
	if ($Text.Value.IndexOf($Old, $idx + 1, $ord) -ge 0) {
		Write-Warning "WARNING: trecho aparece mais de uma vez ($Label)."
		return $false
	}
	$Text.Value = $Text.Value.Replace($Old, $New)
	Write-Host "  ok: $Label"
	return $true
}

# ---------- verificacoes ----------
$ProjectPath = (Resolve-Path $ProjectPath).Path
if (-not (Test-Path (Join-Path $ProjectPath 'project.godot'))) {
	throw "project.godot nao encontrado em $ProjectPath (use -ProjectPath)."
}
if (-not $Force) {
	$running = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'Godot*' }
	if ($running) { throw "O Godot esta aberto. Feche-o ou use -Force." }
}

$playerPath  = Join-Path $ProjectPath 'scripts\player\player.gd'
$grenadePath = Join-Path $ProjectPath 'scripts\weapons\grenade.gd'
foreach ($p in @($playerPath, $grenadePath)) {
	if (-not (Test-Path $p)) { throw "Ficheiro nao encontrado: $p" }
}

# ---------- backup (pasta ao lado do projeto) ----------
$parent = Split-Path $ProjectPath -Parent
$name   = Split-Path $ProjectPath -Leaf
$backup = Join-Path $parent ("{0}_backup_dano_proprio_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $playerPath (Join-Path $backup 'player.gd')
Copy-Item $grenadePath (Join-Path $backup 'grenade.gd')
Write-Host "Backup em: $backup"

# ---------- player.gd ----------
$player = Read-Lf $playerPath
if ($player.Contains('grenade_self_damage')) {
	Write-Host 'player.gd: ja aplicado, ignorado.'
} else {
	$ok = $true

	$old = @'
@export var grenade_cooldown: float = 0.6
'@
	$new = @'
@export var grenade_cooldown: float = 0.6
# true: a explosao da propria granada tambem fere o player (fogo amigo)
@export var grenade_self_damage: bool = true
'@
	$ok = (Apply-Patch ([ref]$player) 'export grenade_self_damage' $old $new) -and $ok

	$old = @'
	g.source = Explosion.PLAYER
'@
	$new = @'
	g.source = Explosion.NEUTRAL if grenade_self_damage else Explosion.PLAYER
'@
	$ok = (Apply-Patch ([ref]$player) 'source da granada' $old $new) -and $ok

	if ($ok) {
		Write-Lf $playerPath $player
		Write-Host 'player.gd: atualizado.'
	} else {
		Write-Warning 'player.gd NAO foi alterado (algum patch falhou).'
	}
}

# ---------- grenade.gd ----------
$gren = Read-Lf $grenadePath
if ($gren.Contains('from_player')) {
	Write-Host 'grenade.gd: ja aplicado, ignorado.'
} else {
	$old = @'
	var hit_enemy: bool = source == Explosion.PLAYER and body.is_in_group("enemy")
'@
	$new = @'
	# granada do player pode ter source NEUTRAL (fogo amigo): ainda conta como do player
	var from_player: bool = source == Explosion.PLAYER or (thrower != null and thrower.is_in_group("player"))
	var hit_enemy: bool = from_player and body.is_in_group("enemy")
'@
	if (Apply-Patch ([ref]$gren) 'impacto em inimigos' $old $new) {
		Write-Lf $grenadePath $gren
		Write-Host 'grenade.gd: atualizado.'
	} else {
		Write-Warning 'grenade.gd NAO foi alterado.'
	}
}

Write-Host ''
Write-Host 'Pronto. Teste: lance uma granada perto de si; o dano cai com a distancia (100% no centro, 50% na borda).'
Write-Host 'Para desligar: desmarque "Grenade Self Damage" no no Player (Inspector).'
