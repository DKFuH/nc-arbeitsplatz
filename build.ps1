# Baut Test und Programm. vendor\WebView4Delphi: git clone https://github.com/salvadordf/WebView4Delphi (Stand 6b808de)
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force bin, lib | Out-Null
& C:\lazarus\fpc\3.2.2\bin\x86_64-win64\fpc.exe -B -Fusrc -FEbin -FUlib test\testwerkzeuge.lpr | Out-Null
& .\bin\testwerkzeuge.exe
if ($LASTEXITCODE) { exit 1 }
# Tests der Mail-Bruecke
& C:\lazarus\fpc\3.2.2\bin\x86_64-win64\fpc.exe -B -Fusrc -FEbin -FUlib test\testbridge.lpr | Out-Null
& .\bin\testbridge.exe --all --format=plain
if ($LASTEXITCODE) { exit 1 }
& C:\lazarus\lazbuild.exe NextcloudFenster.lpi
if ($LASTEXITCODE) { exit 1 }
# Ein laufendes Programm sperrt die DLL; sie aendert sich nicht.
if (-not (Test-Path bin\WebView2Loader.dll)) { Copy-Item vendor\WebView4Delphi\bin64\WebView2Loader.dll bin }
