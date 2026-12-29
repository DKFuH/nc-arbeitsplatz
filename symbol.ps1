# Zeichnet NextcloudFenster.ico (eigenes Motiv: zwei Fenster). Lauf mit: powershell -File symbol.ps1
Add-Type -AssemblyName System.Drawing

function New-Rund([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    $p
}

$bilder = foreach ($n in 16, 24, 32, 48, 64, 256) {
    $b = New-Object System.Drawing.Bitmap $n, $n
    $g = [System.Drawing.Graphics]::FromImage($b)
    $g.SmoothingMode = 'AntiAlias'
    $g.ScaleTransform($n / 64, $n / 64)
    $blau = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(31, 106, 168))
    $schiefer = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(34, 41, 51))
    $hell = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
    $g.FillPath($blau, (New-Rund 1 1 62 62 14))
    # hinteres Fenster
    $halb = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(150, 255, 255, 255))
    $g.FillPath($halb, (New-Rund 20 11 33 28 4))
    # vorderes Fenster mit Kopfzeile und Seitenleiste
    $g.FillPath($hell, (New-Rund 10 21 37 32 4))
    $g.FillRectangle($schiefer, 13, 29, 9, 21)
    $g.FillRectangle($blau, 25, 29, 19, 4)
    $g.Dispose()
    # Klassischer Bitmap-Eintrag (BGRA von unten nach oben, leere Maske): PNG-Eintraege kann Lazarus nicht lesen.
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter $ms
    $bw.Write([uint32]40); $bw.Write([int32]$n); $bw.Write([int32](2 * $n))
    $bw.Write([uint16]1); $bw.Write([uint16]32)
    foreach ($null_ in 1..6) { $bw.Write([uint32]0) }
    for ($y = $n - 1; $y -ge 0; $y--) {
        for ($x = 0; $x -lt $n; $x++) { $bw.Write([int32]$b.GetPixel($x, $y).ToArgb()) }
    }
    $bw.Write((New-Object byte[] ([int][math]::Floor(($n + 31) / 32) * 4 * $n)))
    [pscustomobject]@{ N = $n; Daten = $ms.ToArray() }
    $b.Dispose()
}

# ICO-Container
$aus = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter $aus
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$bilder.Count)
$ab = 6 + 16 * $bilder.Count
foreach ($e in $bilder) {
    $kante = [byte]($e.N % 256)
    $w.Write($kante); $w.Write($kante); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$e.Daten.Length); $w.Write([uint32]$ab)
    $ab += $e.Daten.Length
}
foreach ($e in $bilder) { $w.Write([byte[]]$e.Daten) }
[System.IO.File]::WriteAllBytes((Join-Path $PSScriptRoot 'NextcloudFenster.ico'), $aus.ToArray())
