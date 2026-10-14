<#
.SYNOPSIS
  Extrai bean_trigger_ui.zip e instala a UI (menu, niveis, pausa) no projeto Godot.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\instalar_ui.ps1 -Project "C:\Jogos\bean-trigger"

.NOTES
  - Nao substitui o teu project.godot: faz-lhe 3 alteracoes pontuais (com copia de seguranca).
  - Fecha o editor do Godot antes de correr.
#>
[CmdletBinding()]
param(
    [string]$Project = "",
    [string]$Zip = "",
    [switch]$SemBackup
)

$ErrorActionPreference = "Stop"

# Pasta do script (PS 5.1 nao preenche $PSScriptRoot dentro do bloco param)
$aqui = $PSScriptRoot
if (-not $aqui -and $MyInvocation.MyCommand.Path) { $aqui = Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $aqui) { $aqui = (Get-Location).Path }
if (-not $Zip) { $Zip = Join-Path $aqui "bean_trigger_ui.zip" }

function Info($m) { Write-Host "  $m" -ForegroundColor Gray }
function Ok($m)   { Write-Host "[OK] $m" -ForegroundColor Green }
function Aviso($m){ Write-Host "[!]  $m" -ForegroundColor Yellow }

# --- 1. Localizar o projeto ---------------------------------------------------
if (-not $Project) {
    if (Test-Path (Join-Path (Get-Location) "project.godot")) {
        $Project = (Get-Location).Path
    } else {
        $Project = Read-Host "Pasta do projeto Godot (a que contem project.godot)"
    }
}
$Project = $Project.Trim('"').TrimEnd('\')
$projFile = Join-Path $Project "project.godot"
if (-not (Test-Path $projFile)) { throw "Nao encontrei project.godot em '$Project'." }
if (-not (Test-Path $Zip))      { throw "Nao encontrei o zip '$Zip'. Usa -Zip <caminho>." }

if (Get-Process -Name "Godot*" -ErrorAction SilentlyContinue) {
    Aviso "O Godot parece estar aberto. Fecha-o (ou recarrega o projeto no fim) para evitar conflitos."
}

Write-Host "`nProjeto: $Project" -ForegroundColor Cyan
Write-Host "Zip:     $Zip`n"  -ForegroundColor Cyan

# --- 2. Extrair para pasta temporaria -----------------------------------------
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("bean_ui_" + [guid]::NewGuid().ToString("N"))
Expand-Archive -Path $Zip -DestinationPath $tmp -Force
Ok "Zip extraido"

try {
    # --- 3. Copiar scripts e cena ---------------------------------------------
    foreach ($rel in @("scripts\ui", "scenes\ui")) {
        $src = Join-Path $tmp $rel
        if (-not (Test-Path $src)) { throw "O zip nao contem '$rel'." }
        $dst = Join-Path $Project $rel
        New-Item -ItemType Directory -Force -Path $dst | Out-Null
        Copy-Item -Path (Join-Path $src "*") -Destination $dst -Recurse -Force
        $n = (Get-ChildItem $src -Recurse -File).Count
        Ok "$n ficheiro(s) copiados para $rel"
    }

    # --- 4. Ajustar project.godot (sem o substituir) --------------------------
    if (-not $SemBackup) {
        $bak = "$projFile.bak_" + (Get-Date -Format "yyyyMMdd_HHmmss")
        Copy-Item $projFile $bak
        Ok "Copia de seguranca: $(Split-Path $bak -Leaf)"
    }

    $utf8 = New-Object System.Text.UTF8Encoding($false)   # UTF-8 sem BOM, como o Godot
    $t = [IO.File]::ReadAllText($projFile, $utf8) -replace "`r`n", "`n"

    # a) cena principal -> menu
    $main = 'run/main_scene="res://scenes/ui/main_menu.tscn"'
    if ($t -match '(?m)^run/main_scene=') {
        $t = [regex]::Replace($t, '(?m)^run/main_scene=.*$', $main)
    } else {
        $t = [regex]::Replace($t, '(?m)^\[application\]\n', "[application]`n$main`n", 1)
    }
    Info "main_scene -> res://scenes/ui/main_menu.tscn"

    # b) Voltar do Android nao fecha a app (o menu trata disso)
    if ($t -notmatch '(?m)^config/quit_on_go_back=') {
        $t = [regex]::Replace($t, '(?m)^\[application\]\n', "[application]`nconfig/quit_on_go_back=false`n", 1)
        Info "quit_on_go_back=false adicionado"
    }

    # c) autoload GameFlow
    $auto = 'GameFlow="*res://scripts/ui/game_flow.gd"'
    if ($t -match '(?m)^GameFlow=') {
        $t = [regex]::Replace($t, '(?m)^GameFlow=.*$', $auto)
        Info "autoload GameFlow atualizado"
    } elseif ($t -match '(?m)^\[autoload\]\n') {
        $t = [regex]::Replace($t, '(?m)^\[autoload\]\n', "[autoload]`n`n$auto`n", 1)
        Info "autoload GameFlow adicionado a [autoload] existente"
    } else {
        $t = $t.TrimEnd("`n") + "`n`n[autoload]`n`n$auto`n"
        Info "secao [autoload] criada"
    }

    [IO.File]::WriteAllText($projFile, $t, $utf8)
    Ok "project.godot atualizado"

    # --- 5. Limpar cache de classes (evita 'Identifier not declared') ---------
    $cache = Join-Path $Project ".godot\global_script_class_cache.cfg"
    if (Test-Path $cache) { Remove-Item $cache -Force; Ok "Cache de classes limpa" }
}
finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "`nConcluido. Abre o projeto no Godot e carrega em F5." -ForegroundColor Green
Write-Host "Confirma em scripts\ui\game_flow.gd que os caminhos dos niveis estao certos." -ForegroundColor Gray
