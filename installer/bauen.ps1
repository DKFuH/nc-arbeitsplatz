# Baut das Programm und daraus den Installer nach dist\.
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot\..\build.ps1"
if ($LASTEXITCODE) { throw "Build fehlgeschlagen (laeuft das Programm noch?)" }
$iscc = "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe"
& $iscc /Qp "$PSScriptRoot\setup.iss"
if ($LASTEXITCODE) { throw "ISCC: $LASTEXITCODE" }
