# =====================================================================
# Remove o cache do Godot (.godot) para forcar reimportacao completa.
# Execute dentro da pasta raiz do projeto, com o Godot FECHADO.
# =====================================================================

$ErrorActionPreference = "Stop"

if (Test-Path ".godot") {
    Write-Host "Removendo pasta .godot (cache)..." -ForegroundColor Cyan
    Remove-Item -Path ".godot" -Recurse -Force
    Write-Host "Cache removido." -ForegroundColor Green
} else {
    Write-Host "Pasta .godot nao encontrada aqui. Confirme que esta na raiz do projeto." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Agora abra o Godot e carregue o projeto novamente." -ForegroundColor Yellow
