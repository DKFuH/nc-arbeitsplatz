# NC Arbeitsplatz

Nextcloud in eigenen Windows-Fenstern, mit „Senden an Nextcloud Mail“ für ältere Programme.
*Nextcloud in its own Windows windows, plus "send by e-mail" from legacy apps into Nextcloud Mail. [English below](#english).*

Prototyp, ohne Gewähr. Kein offizielles Nextcloud-Projekt.

## Was es kann

- Mail, Kalender, Deck, Tasks (oder andere Seiten) als beliebig viele eigene Fenster, mit einer gemeinsamen Anmeldung
- Hauptfenster mit Seitenleiste, liegt nach dem Schließen im Tray
- Gewählte Fenster öffnen sich beim Programmstart
- jedes Fenster merkt sich Monitor, Größe und Maximiert-Zustand
- Simple MAPI: „Senden“ in einem Windows-Programm öffnet das Schreibfenster von Nextcloud Mail mit Empfänger, Betreff, Text und Anhängen. Gesendet wird erst per Klick.

## Bauen

Nach dem ersten Versions-Tag gibt es den fertigen Windows-Installer unter [Releases](https://github.com/DKFuH/nc-arbeitsplatz/releases/latest).

Benötigt: Windows 10/11 mit WebView2-Runtime, Lazarus 4.8 (FPC 3.2.2) unter `C:\lazarus`.

1. `git clone https://github.com/salvadordf/WebView4Delphi vendor\WebView4Delphi` (getestet mit Stand 6b808de)
2. `build.ps1` baut Tests und Programm nach `bin\`
3. Für den Installer: Inno Setup 7 (pro Benutzer installiert) und die DLLs aus
   [go-mapi 4.1.0](https://github.com/marcfargas/go-mapi/releases/tag/v4.1.0). Das MSI nur entpacken
   (`msiexec /a go-mapi-4.1.0-x64.msi /qn TARGETDIR=C:\tmp\gomapi`), `go-mapi.dll` aus den AMD64- und x86-Unterordnern
   unter `Program Files\go-mapi\interceptor\4.1.0` nach `vendor\go-mapi\AMD64` und `vendor\go-mapi\x86` kopieren,
   die LGPL-Lizenz von go-mapi als `vendor\go-mapi\LICENSE.txt`.
4. `installer\bauen.ps1` erzeugt `dist\NCArbeitsplatz-Setup-*.exe`

Versions-Tags im Format `X.Y.Z` oder `vX.Y.Z` starten den Windows-Build in GitHub Actions und veröffentlichen den fertigen Installer
als Download in einem GitHub Release. Lazarus, WebView4Delphi und go-mapi werden dafür automatisch bereitgestellt.

## Benutzen

Beim ersten Start fragt das Programm nach der Nextcloud-Adresse. Der Installer fragt die Adresse auf Wunsch vorab ab (`/ADRESSE=` bei stiller Installation).
Über „Einstellungen“ bearbeitet man Menüpunkte, Reihenfolge, Startfenster und Autostart.
Installiert liegen Anmeldung und Einstellungen in `%LOCALAPPDATA%\NCArbeitsplatz`, bei der selbst gebauten Kopie
in `bin\daten`, falls es den Ordner gibt.

## Grenzen

- Installer und Programm sind nicht signiert.
- Die Anhänge werden über den Aufbau der Mail-Oberfläche eingesetzt (getestet mit Mail 6.0.1); ein Update von Nextcloud Mail kann das brechen.
- Die Brücke arbeitet nur, solange das Programm läuft. Vorher gesendete Mails erscheinen beim nächsten Start.
- Nicht für mehrere gleichzeitig angemeldete Benutzer an einem PC.
- Winner Flex: E-mail handler „External winmail.exe“; im Dialog „Dokument speichern & hochladen“ den Haken bei „lokal speichern“ setzen, sonst startet Winner keinen Versand.

## English

Prototype, no warranty, not an official Nextcloud project. NC Arbeitsplatz ("workplace") shows Nextcloud apps in separate
WebView2 windows sharing one login, lives in the tray and remembers window positions. It registers the unchanged
[go-mapi](https://github.com/marcfargas/go-mapi) DLL as the Windows Simple MAPI client, so "send by e-mail" in legacy
applications opens the Nextcloud Mail composer with recipients, subject, body and attachments. Nothing is sent without
a click, no server-side changes and no app password are needed. The UI is German only. Build steps: see above.

## Lizenz / License

[AGPL-3.0](LICENSE). Fremdcode ist nicht eingecheckt: WebView4Delphi (MIT), go-mapi (LGPL-3.0),
WebView2Loader (Microsoft).
