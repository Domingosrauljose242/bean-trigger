# Pacote 13 - as particulas de Fx.burst nasciam na origem do mundo
#
# Sintoma (video e print): na explosao da granada o flash laranja aparece onde a granada esta,
# mas as particulas (laranja e cinza) nascem sempre no mesmo ponto do chao, no centro da cena,
# seja qual for o sitio da explosao. O mesmo vale para faiscas e mortes (todas usam Fx.burst).
#
# Causa provavel: o CPUParticles3D nasce com emitting = true por omissao e em coordenadas do
# mundo (local_coords = false); a emissao inicial usa a transformacao do no antes de ela ter
# o global_position aplicado, ou seja, a origem. O flash e um MeshInstance3D e nao tem este problema.
#
# Correcao em scripts/fx/fx.gd (1 patch exato, tudo ou nada):
#   - o emissor nasce PARADO (emitting = false) e so emite depois de posicionado
#     (o codigo existente ja faz p.emitting = true depois do global_position);
#   - local_coords = true: as particulas ficam relativas ao no, que esta na posicao certa,
#     o que contorna o passo da transformacao inicial.
#
# Uso (com o Godot FECHADO):
#   .\aplicar_fix_particulas.ps1 -ProjectPath "C:\caminho\bean-trigger"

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

$fxPath = Join-Path $root "scripts/fx/fx.gd"
if (-not (Test-Path $fxPath)) { throw "Nao encontrei $fxPath" }

$src = [System.IO.File]::ReadAllText($fxPath) -replace "`r`n", "`n"

if ($src.Contains("p.local_coords = true")) {
	Write-Host "SKIP fx.gd (pacote 13 ja aplicado)"
	exit 0
}

# old e new perdem a ultima quebra de linha por igual (here-string): substituicao consistente
$old = @'
	var p := CPUParticles3D.new()
'@
$new = @'
	var p := CPUParticles3D.new()
	# nasce parado e em coordenadas locais: so emite depois de posicionado (ver abaixo),
	# senao as particulas nascem na origem do mundo em vez de em "pos"
	p.emitting = false
	p.local_coords = true
'@

$n = ([regex]::Matches($src, [regex]::Escape($old))).Count
if ($n -ne 1) {
	Write-Host "WARNING: o trecho esperado apareceu $n vezes (esperava 1). Nada foi alterado."
	exit 1
}

# o codigo existente tem de posicionar ANTES de ligar a emissao
if (-not $src.Contains("p.global_position = pos`n`tp.emitting = true")) {
	Write-Host "WARNING: burst() ja nao faz global_position = pos seguido de emitting = true. Nada foi alterado."
	exit 1
}

# Backup numa pasta AO LADO do projeto
$backup = Join-Path (Split-Path $root -Parent) ("bean-trigger_backup_pacote13_" + (Get-Date -Format "yyyyMMdd_HHmmss"))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $fxPath (Join-Path $backup "fx.gd")
Write-Host "Backup em: $backup"

$src = $src.Replace($old, $new)
[System.IO.File]::WriteAllText($fxPath, $src, $utf8)
Write-Host "OK  scripts/fx/fx.gd (Fx.burst corrigido)"
Write-Host ""
Write-Host "Teste: lance a granada para cima (as particulas devem nascer no flash, no ar) e para o chao;"
Write-Host "confira tambem as faiscas dos tiros e a morte de inimigos."
