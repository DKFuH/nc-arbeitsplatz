program testwerkzeuge;
{$mode objfpc}{$H+}
{$assertions on}
uses
  Classes, SysUtils, uWerkzeuge;

var
  t: string;
  z: TStringList;
  w: TWerkzeuge;
  s: TStringArray;
  p: TPlatz;
begin
  Assert(BasisAus('cloud.example.de') = 'https://cloud.example.de', 'Schema ergaenzen');
  Assert(BasisAus('  https://cloud.example.de/ ') = 'https://cloud.example.de', 'Rand und Schraegstrich');
  Assert(BasisAus('https://x.de/nc/index.php/apps/dashboard/') = 'https://x.de/nc/index.php', 'App-Pfad kappen');
  Assert(BasisAus('https://x.de/login') = 'https://x.de', 'Login kappen');
  Assert(BasisAus('') = '', 'leer bleibt leer');
  Assert(BasisAus('file:///c:/x') = '', 'fremdes Schema');

  z := TStringList.Create;
  StandardListe('https://x.de', z);
  w := LeseListe(z);
  Assert(Length(w) = 4, 'vier Standardwerkzeuge');
  Assert((w[0].Name = 'Mail') and (w[0].Adresse = 'https://x.de/apps/mail/'), 'Mail');
  Assert(w[1].Adresse = 'https://x.de/apps/calendar/', 'Kalender');
  Assert(w[2].Adresse = 'https://x.de/apps/deck/', 'Deck');
  Assert(w[3].Adresse = 'https://x.de/apps/tasks/', 'Tasks');

  z.Text := '# Kommentar' + LineEnding + LineEnding + 'ohne Trenner' + LineEnding +
    'Boese=file:///c:/x' + LineEnding + ' LMS = https://lms.x.de/a?b=c ' + LineEnding + '=https://x.de';
  w := LeseListe(z);
  Assert(Length(w) = 1, 'nur gueltige Zeilen');
  Assert((w[0].Name = 'LMS') and (w[0].Adresse = 'https://lms.x.de/a?b=c'), 'Trennung am ersten =');

  Assert(FindeWerkzeug(w, 'lms') = 0, 'Gross/klein egal');
  Assert(FindeWerkzeug(w, 'nix') = -1, 'unbekannt');
  z.Text := 'Mail=https://x.de' + LineEnding + '# Start=Deck' + LineEnding + ' start = Mail, Kalender ,,Arbeitsplatz ';
  s := StartNamen(z);
  Assert(Length(s) = 3, 'drei Startfenster');
  Assert((s[0] = 'Mail') and (s[1] = 'Kalender') and (s[2] = 'Arbeitsplatz'), 'Reihenfolge ohne Leerraum');
  Assert(Length(LeseListe(z)) = 1, 'Startzeile ist kein Werkzeug');
  z.Text := 'Mail=https://x.de';
  Assert(Length(StartNamen(z)) = 0, 'ohne Startzeile leer');
  z.Clear;
  Assert(FreierPlatz('Mail', z) = 'Mail.1', 'erstes Fenster');
  z.Add('Mail.1'); z.Add('Kalender.1'); z.Add('Mail.3');
  Assert(FreierPlatz('Mail', z) = 'Mail.2', 'kleinste freie Nummer');
  Assert(PlatzAus('-1900,20,-700,820,1', p), 'lesbar');
  Assert((p.Links = -1900) and (p.Oben = 20) and (p.Rechts = -700) and (p.Unten = 820) and p.Maximiert, 'Werte');
  Assert(PlatzText(p) = '-1900,20,-700,820,1', 'Rundreise');
  Assert(not PlatzAus('', p), 'leer');
  Assert(not PlatzAus('1,2,3', p), 'zu kurz');
  Assert(not PlatzAus('a,2,300,400,0', p), 'keine Zahl');
  Assert(not PlatzAus('10,10,20,20,0', p), 'winzig');
  z.Free;
  Assert(DatenOrdner('C:\P\', 'C:\L', False) = 'C:\L\NCArbeitsplatz\', 'installiert: ins Benutzerprofil');
  Assert(DatenOrdner('C:\P\', 'C:\L', True) = 'C:\P\daten\', 'vorhandener daten-Ordner bleibt');
  // Umzug des alten Datenordners: Anmeldung darf nicht verloren gehen.
  t := IncludeTrailingPathDelimiter(GetTempDir) + 'ncap-' + IntToStr(GetTickCount64) + PathDelim;
  Assert(Umzug(t + 'alt' + PathDelim, t + 'neu' + PathDelim) = t + 'neu' + PathDelim, 'nichts Altes');
  ForceDirectories(t + 'alt' + PathDelim + 'profil');
  Assert(Umzug(t + 'alt' + PathDelim, t + 'neu' + PathDelim) = t + 'neu' + PathDelim, 'umgezogen');
  Assert(DirectoryExists(t + 'neu' + PathDelim + 'profil') and not DirectoryExists(t + 'alt'), 'Inhalt mitgenommen');
  ForceDirectories(t + 'alt');
  Assert(Umzug(t + 'alt' + PathDelim, t + 'neu' + PathDelim) = t + 'neu' + PathDelim, 'Neues hat Vorrang');
  Assert(DirectoryExists(t + 'alt'), 'Altes bleibt dann liegen');
  RemoveDir(t + 'alt'); RemoveDir(t + 'neu' + PathDelim + 'profil'); RemoveDir(t + 'neu'); RemoveDir(t);
  // Einstellungen schreiben und wieder lesen
  z := TStringList.Create;
  w := nil;
  SetLength(w, 2);
  w[0].Name := 'Deck'; w[0].Adresse := 'https://x.de/deck';
  w[1].Name := 'Mail'; w[1].Adresse := 'https://x.de/mail';
  SchreibeListe(w, ['Mail', 'Arbeitsplatz'], False, z);
  Assert((Length(LeseListe(z)) = 2) and (LeseListe(z)[0].Name = 'Deck'), 'Reihenfolge bleibt');
  s := StartNamen(z);
  Assert((Length(s) = 2) and (s[0] = 'Mail') and (s[1] = 'Arbeitsplatz'), 'Startfenster');
  Assert(not AutostartGewollt(z), 'Autostart aus');
  SchreibeListe(w, [], True, z);
  Assert((Length(StartNamen(z)) = 0) and AutostartGewollt(z), 'nichts beim Start, Autostart an');
  Assert(EintragFehler(w) = '', 'gueltig');
  w[1].Name := 'deck';
  Assert(EintragFehler(w) <> '', 'doppelter Name');
  w[1].Name := 'A,B';
  Assert(EintragFehler(w) <> '', 'Komma im Namen');
  w[1].Name := 'start';
  Assert(EintragFehler(w) <> '', 'reservierter Name');
  w[1].Name := '#x';
  Assert(EintragFehler(w) <> '', 'Kommentarzeichen');
  w[1].Name := 'Mail'; w[1].Adresse := 'file:///c:/x';
  Assert(EintragFehler(w) <> '', 'nur http');
  Assert(EintragFehler(nil) <> '', 'leere Liste');
  // Neue Nextcloud-Adresse: nur Eintraege der alten ziehen um
  SetLength(w, 3);
  w[0].Name := 'Mail'; w[0].Adresse := 'https://alt.de/apps/mail/';
  w[1].Name := 'Shop'; w[1].Adresse := 'https://shop.de/';
  w[2].Name := 'Start'; w[2].Adresse := 'https://alt.de.fremd.de/x';
  Assert(NextcloudAdresse(w) = 'https://alt.de', 'Adresse aus Mail');
  Umbasieren(w, 'https://alt.de', 'https://neu.de/cloud');
  Assert(w[0].Adresse = 'https://neu.de/cloud/apps/mail/', 'umgezogen');
  Assert(w[1].Adresse = 'https://shop.de/', 'fremde Seite bleibt');
  Assert(w[2].Adresse = 'https://alt.de.fremd.de/x', 'nur ganzer Servername');
  Assert(NextcloudAdresse(nil) = '', 'leere Liste');
  z.Free;
  WriteLn('OK');
end.
