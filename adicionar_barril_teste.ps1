# adicionar_barril_teste.ps1
# Instancia scenes/props/barrel.tscn dentro de scenes/levels/main.tscn para teste direto.
# O barril fica entre o Player e o Enemy (a 1.5 m do inimigo, do lado do player),
# lendo as posicoes do proprio main.tscn. Se nao achar, usa uma posicao padrao.
# Uso (Godot FECHADO):
#   .\adicionar_barril_teste.ps1
#   .\adicionar_barril_teste.ps1 -ProjectPath "C:\caminho\bean-trigger"
#   .\adicionar_barril_teste.ps1 -Force        # ignora a verificacao do Godot aberto
# Para remover: apague o no "Barrel" do main.tscn (ou restaure o backup).

param(
	[string]$ProjectPath = (Get-Location).Path,
	[switch]$Force
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)   # UTF-8 SEM BOM
$inv  = [System.Globalization.CultureInfo]::InvariantCulture
$ord  = [System.StringComparison]::Ordinal

function Read-Lf([string]$Path) {
	return ([System.IO.File]::ReadAllText($Path)) -replace "`r`n", "`n"
}
function Write-Lf([string]$Path, [string]$Text) {
	[System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $utf8)
}

# Posicao (x, y, z) de um no do .tscn; $null se o no nao existe.
# No sem "transform" fica na origem.
function Get-NodePos([string]$Text, [string]$NodeName) {
	$m = [regex]::Match($Text, '(?m)^\[node name="' + [regex]::Escape($NodeName) + '"[^\n]*\]\n')
	if (-not $m.Success) { return $null }
	$start = $m.Index + $m.Length
	$next = $Text.IndexOf("`n[", $start - 1, $ord)
	if ($next -lt 0) { $next = $Text.Length }
	$body = $Text.Substring($start, $next - $start)
	$t = [regex]::Match($body, 'transform\s*=\s*Transform3D\(([^)]*)\)')
	if (-not $t.Success) { return @(0.0, 0.0, 0.0) }
	$nums = @()
	foreach ($s in $t.Groups[1].Value.Split(',')) { $nums += [double]::Parse($s.Trim(), $inv) }
	if ($nums.Count -lt 12) { return $null }
	return @($nums[9], $nums[10], $nums[11])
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

$scenePath  = Join-Path $ProjectPath 'scenes\levels\main.tscn'
$barrelFile = Join-Path $ProjectPath 'scenes\props\barrel.tscn'
$barrelRes  = 'res://scenes/props/barrel.tscn'
foreach ($p in @($scenePath, $barrelFile)) {
	if (-not (Test-Path $p)) { throw "Ficheiro nao encontrado: $p" }
}

$text = Read-Lf $scenePath
if ($text.Contains($barrelRes)) {
	Write-Host 'main.tscn: ja tem um barril instanciado, ignorado.'
	return
}
if ([regex]::IsMatch($text, '(?m)^\[node name="Barrel"')) {
	throw 'Ja existe um no chamado "Barrel" no main.tscn. Renomeie-o e rode de novo.'
}

# ---------- backup (pasta ao lado do projeto) ----------
$parent = Split-Path $ProjectPath -Parent
$name   = Split-Path $ProjectPath -Leaf
$backup = Join-Path $parent ("{0}_backup_barril_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $scenePath (Join-Path $backup 'main.tscn')
Write-Host "Backup em: $backup"

# ---------- posicao do barril ----------
$pp = Get-NodePos $text 'Player'
$ep = Get-NodePos $text 'Enemy'
if ($pp -and $ep) {
	$dir = 1.0
	if ($ep[0] -lt $pp[0]) { $dir = -1.0 }
	$bx = $ep[0] - $dir * 1.5
	$by = $ep[1]
	$bz = $ep[2]
	Write-Host ("Barril entre Player e Enemy (x={0:0.##}, y={1:0.##})." -f $bx, $by)
} else {
	Write-Warning 'WARNING: nao achei Player/Enemy com transform; usando posicao padrao (4, 0.5, 0). Ajuste no editor.'
	$bx = 4.0; $by = 0.5; $bz = 0.0
}
$bxs = $bx.ToString('0.###', $inv)
$bys = $by.ToString('0.###', $inv)
$bzs = $bz.ToString('0.###', $inv)

# ---------- edicao do main.tscn ----------
$id = '9_barriltest'
$extLine = "[ext_resource type=`"PackedScene`" path=`"$barrelRes`" id=`"$id`"]`n"

# ext_resource: depois do ultimo existente, senao logo depois do cabecalho
$exts = [regex]::Matches($text, '(?m)^\[ext_resource[^\n]*\n')
if ($exts.Count -gt 0) {
	$last = $exts[$exts.Count - 1]
	$at = $last.Index + $last.Length
	$text = $text.Insert($at, $extLine)
} else {
	$h = [regex]::Match($text, '(?m)^\[gd_scene[^\n]*\n')
	if (-not $h.Success) { throw 'Cabecalho [gd_scene] nao encontrado no main.tscn.' }
	$at = $h.Index + $h.Length
	$text = $text.Insert($at, "`n" + $extLine)
}

# load_steps (opcional) +1
$ls = [regex]::Match($text, 'load_steps=(\d+)')
if ($ls.Success) {
	$n = [int]$ls.Groups[1].Value + 1
	$text = $text.Remove($ls.Index, $ls.Length).Insert($ls.Index, "load_steps=$n")
}

# no: antes de [connection]/[editable] se existirem, senao no fim
$nodeBlock = "[node name=`"Barrel`" parent=`".`" instance=ExtResource(`"$id`")]`ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, $bxs, $bys, $bzs)`n"
$tail = [regex]::Match($text, '(?m)^\[(connection|editable)')
if ($tail.Success) {
	$text = $text.Insert($tail.Index, $nodeBlock + "`n")
} else {
	$text = $text.TrimEnd("`n") + "`n`n" + $nodeBlock
}

Write-Lf $scenePath $text
Write-Host 'main.tscn: barril adicionado.'
Write-Host ''
Write-Host 'Abra o Godot e teste:'
Write-Host '  - tiro (J) no barril ou no inimigo junto dele'
Write-Host '  - granada (G) ou arrasto no botao GRANADA, mirando o barril'
Write-Host 'Se o barril ficar enterrado ou a flutuar, ajuste o Y do no "Barrel" no Inspector.'
