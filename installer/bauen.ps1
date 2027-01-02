# Baut das Programm und daraus den Installer nach dist\.
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot\..\build.ps1"
if ($LASTEXITCODE) { throw "Build fehlgeschlagen (laeuft das Programm noch?)" }
$iscc = (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
if (-not $iscc) {
    $kandidaten = @(
        "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe",
        "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 7\ISCC.exe"
    )
    $iscc = $kandidaten | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $iscc) { throw 'Inno Setup 7 (ISCC.exe) wurde nicht gefunden.' }
$argumente = @('/Qp')
if ($env:APP_VERSION) { $argumente += "/DVersion=$env:APP_VERSION" }
$argumente += "$PSScriptRoot\setup.iss"
& $iscc @argumente
if ($LASTEXITCODE) { throw "ISCC: $LASTEXITCODE" }
