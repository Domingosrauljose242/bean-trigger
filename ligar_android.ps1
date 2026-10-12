param(
    [string]$Destino = ""
)
# Liga ao Android por Wi-Fi (depuracao sem fios).
# Uso: .\ligar_android.ps1 192.168.8.107:45719
# Sem argumento, pede o IP:porta (le-se no telemovel em
# Opcoes de programador > Depuracao sem fios).
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
if ([string]::IsNullOrWhiteSpace($Destino)) {
    $Destino = Read-Host "IP e porta"
}
& $adb connect $Destino
Start-Sleep -Seconds 2
& $adb devices -l
