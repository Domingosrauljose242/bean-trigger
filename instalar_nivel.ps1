<#
.SYNOPSIS
  Instala o nivel "Telhados" (level_rooftops.tscn) e o catalogo atualizado no projeto Godot.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\instalar_nivel.ps1 -Project "C:\Users\User\Documents\Projetos\bean-trigger"

.NOTES
  Coloca este script na mesma pasta de level_rooftops.tscn e game_flow.gd.
  Antes de instalar, confirma que TODAS as cenas referenciadas pelo nivel existem no projeto.
#>
[CmdletBinding()]
param(
    [string]$Project = "",
    [switch]$SemBackup,
    [switch]$Forcar   # instala mesmo que falte alguma cena
)

$ErrorActionPreference = "Stop"
function Ok($m)    { Write-Host "[OK] $m" -ForegroundColor Green }
function Aviso($m) { Write-Host "[!]  $m" -ForegroundColor Yellow }

$aqui = $PSScriptRoot
if (-not $aqui -and $MyInvocation.MyCommand.Path) { $aqui = Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $aqui) { $aqui = (Get-Location).Path }

if (-not $Project) {
    if (Test-Path (Join-Path (Get-Location) "project.godot")) { $Project = (Get-Location).Path }
    else { $Project = Read-Host "Pasta do projeto Godot (a que contem project.godot)" }
}
$Project = $Project.Trim('"').TrimEnd('\')
if (-not (Test-Path (Join-Path $Project "project.godot"))) { throw "Nao encontrei project.godot em '$Project'." }

$nivel = Join-Path $aqui "level_rooftops.tscn"
$flow  = Join-Path $aqui "game_flow.gd"
foreach ($f in @($nivel, $flow)) { if (-not (Test-Path $f)) { throw "Falta o ficheiro: $f" } }

if (Get-Process -Name "Godot*" -ErrorAction SilentlyContinue) {
    Aviso "O Godot parece estar aberto. Ao voltar ao editor, aceita 'Recarregar' se ele perguntar."
}
Write-Host "`nProjeto: $Project`n" -ForegroundColor Cyan

# --- 1. Verificar que as cenas/scripts referenciados existem ---
$utf8 = New-Object System.Text.UTF8Encoding($false)
$texto = [IO.File]::ReadAllText($nivel, $utf8)
$refs = [regex]::Matches($texto, 'path="(res://[^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
$faltam = @()
foreach ($r in $refs) {
    $rel = $r.Substring(6).Replace('/', '\')
    if (-not (Test-Path (Join-Path $Project $rel))) { $faltam += $r }
}
if ($faltam.Count -gt 0) {
    Aviso "O nivel referencia $($faltam.Count) ficheiro(s) que NAO existem no projeto:"
    $faltam | ForEach-Object { Write-Host "       $_" -ForegroundColor Yellow }
    Write-Host "     Se o nome for diferente (ex.: outra variante de inimigo), diz-me qual e eu acerto." -ForegroundColor Gray
    if (-not $Forcar) { throw "Nada foi instalado. Corrige os nomes ou usa -Forcar." }
} else {
    Ok "Todas as $($refs.Count) referencias existem no projeto"
}

# --- 2. Instalar ---
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
function Instalar($origem, $destino) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destino) | Out-Null
    if ((Test-Path $destino) -and -not $SemBackup) {
        Copy-Item $destino "$destino.bak_$stamp"
        Write-Host "     backup: $(Split-Path $destino -Leaf).bak_$stamp" -ForegroundColor DarkGray
    }
    $txt = [IO.File]::ReadAllText($origem, $utf8) -replace "`r`n", "`n"
    [IO.File]::WriteAllText($destino, $txt, $utf8)
}
Instalar $nivel (Join-Path $Project "scenes\levels\level_rooftops.tscn")
Ok "scenes\levels\level_rooftops.tscn"
Instalar $flow (Join-Path $Project "scripts\ui\game_flow.gd")
Ok "scripts\ui\game_flow.gd (catalogo com o nivel 'Telhados')"

$cache = Join-Path $Project ".godot\global_script_class_cache.cfg"
if (Test-Path $cache) { Remove-Item $cache -Force; Ok "Cache de classes limpa" }

if (-not (Test-Path (Join-Path $Project "scripts\ui\pause_layer.gd"))) {
    Aviso "A UI (menu/pausa) ainda nao esta instalada: corre primeiro o instalar_ui.ps1."
}

Write-Host "`nConcluido. Abre o projeto no Godot, carrega em F5 > NIVEIS > Telhados." -ForegroundColor Green
Write-Host "Para testar so o nivel: abre scenes/levels/level_rooftops.tscn e carrega em F6.`n"
