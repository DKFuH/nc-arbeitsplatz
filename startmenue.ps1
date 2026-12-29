# Legt die Startmenue-Eintraege unter "NC Arbeitsplatz" an. Entfernen: den Ordner loeschen.
$exe = Join-Path $PSScriptRoot 'bin\NCArbeitsplatz.exe'
if (-not (Test-Path $exe)) { throw 'Erst build.ps1 ausfuehren.' }
$ordner = Join-Path ([Environment]::GetFolderPath('Programs')) 'NC Arbeitsplatz'
New-Item -ItemType Directory -Force $ordner | Out-Null
$shell = New-Object -ComObject WScript.Shell
foreach ($name in 'Arbeitsplatz', 'Mail', 'Kalender', 'Deck', 'Tasks') {
    $link = $shell.CreateShortcut((Join-Path $ordner "NC $name.lnk"))
    $link.TargetPath = $exe
    $link.Arguments = if ($name -eq 'Arbeitsplatz') { '' } else { $name }
    $link.Save()
}
Get-ChildItem $ordner | ForEach-Object Name
