# Laeuft als angemeldeter Benutzer: uebersteuert dessen eigenes Mailprogramm, falls eines gesetzt ist.
param([string]$Mail = 'HKCU:\Software\Clients\Mail', [string]$Merker = 'HKCU:\Software\NextcloudFenster')
$vorher = (Get-ItemProperty $Mail -ErrorAction SilentlyContinue).'(default)'
if ($vorher -and $vorher -ne 'Nextcloud-Fenster') {
    New-Item $Merker -ErrorAction SilentlyContinue | Out-Null
    Set-ItemProperty $Merker PreviousMailClient $vorher
    Set-ItemProperty $Mail '(default)' 'Nextcloud-Fenster'
}
