program NCArbeitsplatz;
{$mode objfpc}{$H+}
{$R *.res}

uses
  Windows, Interfaces, Forms, Dialogs, ExtCtrls, Menus, Classes, SysUtils, SimpleIPC,
  uWVLoader, uWerkzeuge, uFenster, uEinstellungen, uMailBruecke;

const
  Kennung = 'NCArbeitsplatz';

type
  TEmpfang = class
    Server: TSimpleIPCServer;
    procedure Nachsehen(Sender: TObject);
    procedure TrayAnlegen;
    procedure TrayKlick(Sender: TObject);
    procedure MenueKlick(Sender: TObject);
    procedure Beenden(Sender: TObject);
    procedure Einstellen(Sender: TObject);
    procedure MenueFuellen;
  private
    FTray: TTrayIcon;
    FWarteschlange: TStringList;
    FSeit: QWord;
  end;

var
  Daten, ListenDatei: string;

function LadeZeilen: TStringList;
begin
  Result := TStringList.Create;
  Result.LoadFromFile(ListenDatei);
end;

function LadeWerkzeuge: TWerkzeuge;
var
  Zeilen: TStringList;
begin
  Zeilen := LadeZeilen;
  try
    Result := LeseListe(Zeilen);
  finally
    Zeilen.Free;
  end;
end;

// Die Bruecke braucht den Eintrag "Mail"; ohne ihn laeuft sie nicht.
procedure StarteBruecke;
var
  Alle: TWerkzeuge;
  i: Integer;
begin
  Alle := LadeWerkzeuge;
  i := FindeWerkzeug(Alle, 'Mail');
  if i < 0 then Exit;
  StarteMailBruecke(Alle[i].Adresse);
end;

// Ohne bekannten Namen: Hauptfenster mit allen Werkzeugen.
procedure Oeffne(const Name: string);
var
  Alle, Eins: TWerkzeuge;
  i: Integer;
begin
  Alle := LadeWerkzeuge;
  if Length(Alle) = 0 then
  begin
    ShowMessage('Keine gueltigen Werkzeuge in ' + ListenDatei);
    Exit;
  end;
  i := FindeWerkzeug(Alle, Name);
  if i < 0 then
    ZeigeHauptfenster(Alle, ListenDatei)
  else
  begin
    Eins := nil;
    Insert(Alle[i], Eins, 0);
    TWerkzeugFenster.Neu(Eins, False, ListenDatei);
  end;
end;

// Ohne Parameter gehen die Fenster aus der Zeile "Start=" auf; ohne solche das Hauptfenster.
// Beim Autostart von Windows geht ohne sie nichts auf, das Programm wartet im Tray.
procedure Starten(const Name: string; Autostart: Boolean; Spaeter: TStrings);
var
  Zeilen: TStringList;
  Namen: TStringArray;
  s: string;
begin
  Zeilen := LadeZeilen;
  try
    Namen := StartNamen(Zeilen);
  finally
    Zeilen.Free;
  end;
  if (Name <> '') or ((Length(Namen) = 0) and not Autostart) then
    Oeffne(Name)
  else if Length(Namen) > 0 then
  begin
    for s in Namen do Spaeter.Add(s);
    Oeffne(Spaeter[0]);
    Spaeter.Delete(0);
  end;
end;

procedure TEmpfang.TrayAnlegen;
begin
  FTray := TTrayIcon.Create(Application);
  FTray.Icon.Assign(Application.Icon);
  FTray.Hint := 'NC Arbeitsplatz';
  FTray.PopUpMenu := TPopupMenu.Create(Application);
  MenueFuellen;
  FTray.OnClick := @TrayKlick;
  FTray.Visible := True;
end;

procedure TEmpfang.MenueFuellen;

  procedure Eintrag(const Aufschrift: string; Klick: TNotifyEvent);
  var
    m: TMenuItem;
  begin
    m := TMenuItem.Create(FTray.PopUpMenu);
    m.Caption := Aufschrift;
    m.OnClick := Klick;
    FTray.PopUpMenu.Items.Add(m);
  end;

var
  w: TWerkzeug;
begin
  FTray.PopUpMenu.Items.Clear;
  Eintrag('Arbeitsplatz', @TrayKlick);
  for w in LadeWerkzeuge do Eintrag(w.Name, @MenueKlick);
  Eintrag('-', nil);
  Eintrag('Einstellungen', @Einstellen);
  Eintrag('Beenden', @Beenden);
end;

procedure TEmpfang.Einstellen(Sender: TObject);
begin
  if not BearbeiteEinstellungen(ListenDatei) then Exit;
  MenueFuellen;
  if SchliesseHauptfenster then Oeffne('');
end;

procedure TEmpfang.TrayKlick(Sender: TObject);
begin
  Oeffne('');
end;

procedure TEmpfang.MenueKlick(Sender: TObject);
begin
  Oeffne(TMenuItem(Sender).Caption);
end;

procedure TEmpfang.Beenden(Sender: TObject);
begin
  SpeicherePlaetze;
  FTray.Visible := False;
  Application.Terminate;
end;

procedure TEmpfang.Nachsehen(Sender: TObject);
begin
  while Server.PeekMessage(0, True) do Oeffne(Server.StringMessage);
  // Startfenster nacheinander: laden zwei zugleich, verliert Nextcloud bei einem die Anmeldung.
  // Nach 15 s geht es auch dann weiter, wenn eine Seite nicht fertig wird.
  if (FWarteschlange.Count > 0) and (not LaedtNoch or (GetTickCount64 - FSeit > 15000)) then
  begin
    Oeffne(FWarteschlange[0]);
    FWarteschlange.Delete(0);
    FSeit := GetTickCount64;
  end;
end;

function AllowSetForegroundWindow(Prozess: DWORD): BOOL; stdcall; external 'user32.dll';

function AnLaufendeUebergeben(const Name: string): Boolean;
var
  Client: TSimpleIPCClient;
begin
  Client := TSimpleIPCClient.Create(nil);
  try
    Client.ServerID := Kennung;
    Result := Client.ServerRunning;
    if not Result then Exit;
    AllowSetForegroundWindow(DWORD(-1));
    Client.Active := True;
    Client.SendStringMessage(Name);
  finally
    Client.Free;
  end;
end;

function LaeuftSchon: Boolean;
var
  Client: TSimpleIPCClient;
begin
  Client := TSimpleIPCClient.Create(nil);
  try
    Client.ServerID := Kennung;
    Result := Client.ServerRunning;
  finally
    Client.Free;
  end;
end;

function ListeAnlegen: Boolean;
var
  Eingabe, Basis: string;
  Zeilen: TStringList;
begin
  if FileExists(ListenDatei) then Exit(True);
  Eingabe := '';
  Basis := BasisAus(InstallierteAdresse);
  while Basis = '' do
  begin
    if not InputQuery('NC Arbeitsplatz', 'Adresse deiner Nextcloud (z. B. cloud.example.de):', Eingabe) then Exit(False);
    Basis := BasisAus(Eingabe);
  end;
  Zeilen := TStringList.Create;
  try
    StandardListe(Basis, Zeilen);
    ForceDirectories(Daten);
    Zeilen.SaveToFile(ListenDatei);
  finally
    Zeilen.Free;
  end;
  Result := True;
end;

var
  Empfang: TEmpfang;
  Uhr: TTimer;
  Name: string;
  Autostart: Boolean;
  Zeilen: TStringList;
begin
  Autostart := ParamStr(1) = '--autostart';
  if Autostart then Name := '' else Name := ParamStr(1);
  // Laeuft das Programm schon, hat der Autostart nichts zu tun.
  if Autostart and LaeuftSchon then Exit;
  if AnLaufendeUebergeben(Name) then Exit;
  Application.Initialize;
  Daten := DatenOrdner(ExtractFilePath(ParamStr(0)), GetEnvironmentVariable('LOCALAPPDATA'),
    DirectoryExists(ExtractFilePath(ParamStr(0)) + 'daten'));
  // Bis 0.1.0 hiess der Ordner NextcloudFenster.
  if not DirectoryExists(ExtractFilePath(ParamStr(0)) + 'daten') then
    Daten := Umzug(IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'NextcloudFenster' + PathDelim, Daten);
  ListenDatei := Daten + 'werkzeuge.txt';

  Empfang := TEmpfang.Create;
  Empfang.Server := TSimpleIPCServer.Create(nil);
  Empfang.Server.ServerID := Kennung;
  Empfang.Server.Global := True;
  Empfang.Server.StartServer;

  if not ListeAnlegen then Exit;
  if Autostart then
  begin
    Zeilen := LadeZeilen;
    try
      if not AutostartGewollt(Zeilen) then Exit;
    finally
      Zeilen.Free;
    end;
  end;

  GlobalWebView2Loader := TWVLoader.Create(nil);
  GlobalWebView2Loader.UserDataFolder := UTF8Decode(Daten + 'profil');
  GlobalWebView2Loader.StartWebView2;

  Uhr := TTimer.Create(Application);
  Uhr.Interval := 200;
  Uhr.OnTimer := @Empfang.Nachsehen;

  Empfang.TrayAnlegen;
  Empfang.FWarteschlange := TStringList.Create;
  Empfang.FSeit := GetTickCount64;
  BeiEinstellungen := @Empfang.Einstellen;
  Starten(Name, Autostart, Empfang.FWarteschlange);
  StarteBruecke;
  // Kein Hauptformular: das Programm laeuft im Tray, bis dort "Beenden" gewaehlt wird.
  Application.Run;
  Empfang.FWarteschlange.Free;
  Empfang.Server.Free;
  Empfang.Free;
end.
