# =====================================================================
# Corrige o encoding dos arquivos .gd removendo o BOM (Byte Order Mark)
# que o PowerShell adiciona por padrao com -Encoding UTF8.
# O Godot nao aceita BOM no inicio dos scripts .gd
# Execute dentro da pasta raiz do projeto (onde fica o project.godot)
# =====================================================================

$ErrorActionPreference = "Stop"

$gdFiles = Get-ChildItem -Path . -Filter "*.gd" -Recurse

Write-Host "Encontrados $($gdFiles.Count) arquivos .gd" -ForegroundColor Cyan

foreach ($file in $gdFiles) {
    $content = Get-Content -Path $file.FullName -Raw -Encoding UTF8
    # UTF8 sem BOM
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($file.FullName, $content, $utf8NoBom)
    Write-Host "  corrigido: $($file.FullName)"
}

Write-Host ""
Write-Host "Encoding corrigido em todos os arquivos .gd!" -ForegroundColor Green
Write-Host "Volte ao Godot e recarregue o projeto (Project > Reload Current Project)" -ForegroundColor Yellow
