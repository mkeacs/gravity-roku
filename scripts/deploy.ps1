# Empacota e instala o app na Roku (modo desenvolvedor) - Windows 10/11.
# Uso:  powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1 -RokuIp 192.168.0.50 -Password SENHA
param(
    [Parameter(Mandatory = $true)][string]$RokuIp,
    [Parameter(Mandatory = $true)][string]$Password,
    [string]$User = "rokudev"
)
$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$zip = Join-Path $root "out\gravity-roku.zip"
& (Join-Path $PSScriptRoot "package.ps1") -Output $zip

# curl.exe já vem no Windows 10+; o instalador da Roku usa autenticação Digest
$result = & curl.exe -s --user "${User}:${Password}" --digest -F "mysubmit=Install" -F "archive=@$zip" "http://$RokuIp/plugin_install"
if ($LASTEXITCODE -ne 0) { throw "Falha ao enviar para http://$RokuIp (curl $LASTEXITCODE)" }
$msg = [regex]::Match($result, "<font color=`"red`">(.*?)</font>").Groups[1].Value
if (-not $msg) { $msg = [regex]::Match($result, "'messages'.*?'text':'(.*?)'").Groups[1].Value }
if ($msg) { Write-Host "Roku: $msg" } else { Write-Host "Enviado. Verifique a TV." }
