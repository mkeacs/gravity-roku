# Gera out\gravity-roku.zip pronto para o sideload (Windows PowerShell 5.1+).
# Uso:  powershell -ExecutionPolicy Bypass -File scripts\package.ps1
# Usa .NET ZipFile com caminhos "/" (o Compress-Archive do PS 5.1 grava "\" e a Roku rejeita).
param(
    [string]$Output = ""
)
$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
if (-not $Output) { $Output = Join-Path $root "out\gravity-roku.zip" }
$outDir = Split-Path -Parent $Output
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
if (Test-Path $Output) { Remove-Item $Output -Force }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$include = @("manifest", "source", "components", "images")
$zip = [System.IO.Compression.ZipFile]::Open($Output, [System.IO.Compression.ZipArchiveMode]::Create)
$count = 0
try {
    foreach ($item in $include) {
        $path = Join-Path $root $item
        if (-not (Test-Path $path)) { throw "Faltando: $item" }
        if ((Get-Item $path).PSIsContainer) {
            $files = Get-ChildItem -Path $path -Recurse -File
        } else {
            $files = @(Get-Item $path)
        }
        foreach ($f in $files) {
            $rel = $f.FullName.Substring($root.Length + 1).Replace('\', '/')
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $rel, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
            $count++
        }
    }
} finally {
    $zip.Dispose()
}
$size = [math]::Round((Get-Item $Output).Length / 1KB, 1)
Write-Host "OK: $Output ($count arquivos, $size KB)"
