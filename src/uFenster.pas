unit uFenster;
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Graphics, Dialogs, LCLIntf, LCLType, Windows, IniFiles, Messages, LMessages,
  uWVBrowser, uWVBrowserBase, uWVWindowParent, uWVLoader, uWVTypes, uWVTypeLibrary, uWerkzeuge, uKnopf;

type
  TAnsicht = record
    Flaeche: TWVWindowParent;
    Browser: TWVBrowser;
    Gestartet, Geladen: Boolean;
  end;

  // Eine Fensterklasse fuer beides: Hauptfenster (Liste links) und Einzelfenster (ein Werkzeug).
  TWerkzeugFenster = class(TForm)
  private
    FWerkzeuge: TWerkzeuge;
    FAnsichten: array of TAnsicht;
    FAktiv: Integer;
    FInhalt: TPanel;
    FTitel: TLabel;
    FZurueck: TKnopf;
    FSeitenKnoepfe: array of TKnopf;
    FWarten: TTimer;
    FArt: string;
    FPlatz: string;   // z. B. "Mail.2"; leer, solange die Lage noch nicht wiederhergestellt ist
    procedure StellePlatzHer(const Art: string);
    procedure MerkePlatz(Sender: TObject);
    function NeuerKnopf(Eltern: TWinControl; const Aufschrift, Hinweis: string; Breite: Integer;
      Ausrichtung: TAlign; Klick: TNotifyEvent): TKnopf;
    function AktiverBrowser: TWVBrowser;
    procedure Zeige(Index: Integer);
    procedure Starte(Sender: TObject);
    procedure Aktualisiere(Sender: TObject);
    procedure Verschoben;
    procedure WerkzeugKlick(Sender: TObject);
    procedure ZurueckKlick(Sender: TObject);
    procedure NeuesFensterKlick(Sender: TObject);
    procedure ListeKlick(Sender: TObject);
    procedure Geschlossen(Sender: TObject; var Aktion: TCloseAction);
    procedure SeiteGeladen(Sender: TObject; const WebView: ICoreWebView2;
      const Args: ICoreWebView2NavigationCompletedEventArgs);
    procedure Fehler(Sender: TObject; Code: HRESULT; const Meldung: wvstring);
  protected
    procedure WMMove(var Nachricht: TLMMove); message LM_MOVE;
    procedure WMMoving(var Nachricht: TMessage); message WM_MOVING;
  public
    constructor Neu(const Werkzeuge: TWerkzeuge; Hauptfenster: Boolean; const ListenDatei: string);
  end;

// Es gibt genau ein Hauptfenster; Schliessen legt es nur in den Tray.
procedure ZeigeHauptfenster(const Werkzeuge: TWerkzeuge; const ListenDatei: string);
// True, solange ein Fenster seine erste Seite noch laedt.
function LaedtNoch: Boolean;
// Entfernt das Hauptfenster, damit es mit neuer Liste entsteht; True, wenn es sichtbar war.
function SchliesseHauptfenster: Boolean;

var
  BeiEinstellungen: TNotifyEvent;

// Vor dem Beenden: Lage aller Fenster sichern.
procedure SpeicherePlaetze;

implementation

var
  Haupt: TWerkzeugFenster = nil;
  Liste: string;

procedure ZeigeHauptfenster(const Werkzeuge: TWerkzeuge; const ListenDatei: string);
begin
  if Haupt = nil then
  begin
    Haupt := TWerkzeugFenster.Neu(Werkzeuge, True, ListenDatei);
    Exit;
  end;
  Haupt.Show;
  if Haupt.WindowState = wsMinimized then Haupt.WindowState := wsNormal;
  Haupt.BringToFront;
  SetForegroundWindow(Haupt.Handle);
  // WebView2 zeichnet nach dem Wiedereinblenden sonst nicht sicher neu.
  if Haupt.FAktiv >= 0 then Haupt.FAnsichten[Haupt.FAktiv].Flaeche.UpdateSize;
end;

function SchliesseHauptfenster: Boolean;
begin
  Result := (Haupt <> nil) and Haupt.Visible;
  if Haupt = nil then Exit;
  Haupt.MerkePlatz(nil);
  Haupt.Hide;
  Haupt.Release;
  Haupt := nil;
end;

function LaedtNoch: Boolean;
var
  i: Integer;
  F: TWerkzeugFenster;
begin
  for i := 0 to Screen.CustomFormCount - 1 do
    if Screen.CustomForms[i] is TWerkzeugFenster then
    begin
      F := TWerkzeugFenster(Screen.CustomForms[i]);
      if (F.FAktiv >= 0) and not F.FAnsichten[F.FAktiv].Geladen then Exit(True);
    end;
  Result := False;
end;

procedure TWerkzeugFenster.SeiteGeladen(Sender: TObject; const WebView: ICoreWebView2;
  const Args: ICoreWebView2NavigationCompletedEventArgs);
var
  i: Integer;
begin
  for i := 0 to High(FAnsichten) do
    if FAnsichten[i].Browser = Sender then FAnsichten[i].Geladen := True;
end;

function PlatzDatei: string;
begin
  Result := ExtractFilePath(Liste) + 'positionen.ini';
end;

procedure SpeicherePlaetze;
var
  i: Integer;
begin
  for i := 0 to Screen.CustomFormCount - 1 do
    if Screen.CustomForms[i] is TWerkzeugFenster then
      TWerkzeugFenster(Screen.CustomForms[i]).MerkePlatz(nil);
end;

// Get/SetWindowPlacement kennt Maximiert und holt Fenster abgesteckter Monitore zurueck.
procedure TWerkzeugFenster.StellePlatzHer(const Art: string);
var
  Belegt: TStringList;
  Ini: TIniFile;
  i: Integer;
  Platz: string;
  P: TPlatz;
  W: TWindowPlacement;
begin
  Belegt := TStringList.Create;
  try
    for i := 0 to Screen.CustomFormCount - 1 do
      if Screen.CustomForms[i] is TWerkzeugFenster then
        Belegt.Add(TWerkzeugFenster(Screen.CustomForms[i]).FPlatz);
    if Art = 'Arbeitsplatz' then Platz := Art else Platz := FreierPlatz(Art, Belegt);
  finally
    Belegt.Free;
  end;
  Ini := TIniFile.Create(PlatzDatei);
  try
    if PlatzAus(Ini.ReadString('Fenster', Platz, ''), P) then
    begin
      W := Default(TWindowPlacement);
      W.length := SizeOf(W);
      W.rcNormalPosition.Left := P.Links;
      W.rcNormalPosition.Top := P.Oben;
      W.rcNormalPosition.Right := P.Rechts;
      W.rcNormalPosition.Bottom := P.Unten;
      W.showCmd := SW_SHOWNORMAL;
      // Zweimal: beim Wechsel auf einen Monitor mit anderer Skalierung aendert Windows die Groesse.
      SetWindowPlacement(Handle, @W);
      SetWindowPlacement(Handle, @W);
      if P.Maximiert then WindowState := wsMaximized;
    end;
  finally
    Ini.Free;
  end;
  FPlatz := Platz;
end;

procedure TWerkzeugFenster.MerkePlatz(Sender: TObject);
var
  Ini: TIniFile;
  W: TWindowPlacement;
  P: TPlatz;
begin
  if FPlatz = '' then Exit;
  W := Default(TWindowPlacement);
  W.length := SizeOf(W);
  if not GetWindowPlacement(Handle, @W) then Exit;
  P.Links := W.rcNormalPosition.Left;
  P.Oben := W.rcNormalPosition.Top;
  P.Rechts := W.rcNormalPosition.Right;
  P.Unten := W.rcNormalPosition.Bottom;
  P.Maximiert := (W.showCmd = SW_SHOWMAXIMIZED) or
    ((W.showCmd = SW_SHOWMINIMIZED) and (W.flags and WPF_RESTORETOMAXIMIZED <> 0));
  try
    Ini := TIniFile.Create(PlatzDatei);
    try
      Ini.WriteString('Fenster', FPlatz, PlatzText(P));
    finally
      Ini.Free;
    end;
  except
    // Eine nicht schreibbare Datei darf weder Schliessen noch Arbeiten stoeren.
    on Exception do ;
  end;
end;

constructor TWerkzeugFenster.Neu(const Werkzeuge: TWerkzeuge; Hauptfenster: Boolean; const ListenDatei: string);
var
  Seite, Kopf: TPanel;
  i: Integer;
begin
  inherited CreateNew(nil);
  Liste := ListenDatei;
  FWerkzeuge := Werkzeuge;
  SetLength(FAnsichten, Length(Werkzeuge));
  FAktiv := -1;
  OnClose := @Geschlossen;
  // Beim Verlassen eines Fensters steht seine Lage fest, auch nach Andocken per Tastatur.
  OnDeactivate := @MerkePlatz;
  // Ohne Hauptformular haengen Fenster am unsichtbaren Anwendungsfenster und fehlen in Taskleiste und Alt+Tab.
  ShowInTaskBar := stAlways;
  Position := poDefaultPosOnly;
  Width := Scale96ToForm(1200);
  Height := Scale96ToForm(800);
  Font.Name := 'Segoe UI';
  Font.Height := -Scale96ToForm(14);

  if Hauptfenster then
  begin
    Seite := TPanel.Create(Self);
    Seite.Parent := Self;
    Seite.Align := alLeft;
    Seite.Width := Scale96ToForm(160);
    Seite.Color := FarbeLeiste;
    Seite.BevelOuter := bvNone;
    SetLength(FSeitenKnoepfe, Length(FWerkzeuge));
    for i := 0 to High(FWerkzeuge) do
    begin
      FSeitenKnoepfe[i] := NeuerKnopf(Seite, FWerkzeuge[i].Name, '', 0, alTop, @WerkzeugKlick);
      FSeitenKnoepfe[i].Tag := i;
      FSeitenKnoepfe[i].Top := i * FSeitenKnoepfe[i].Height;
    end;
    NeuerKnopf(Seite, 'Einstellungen', 'Menuepunkte, Startfenster und Autostart', 0,
      alBottom, @ListeKlick);
  end;

  Kopf := TPanel.Create(Self);
  Kopf.Parent := Self;
  Kopf.Align := alTop;
  Kopf.Height := Scale96ToForm(40);
  Kopf.Color := FarbeKopf;
  Kopf.BevelOuter := bvNone;
  FZurueck := NeuerKnopf(Kopf, '←', 'Zurueck (Alt+Links)', 44, alLeft, @ZurueckKlick);
  FZurueck.Enabled := False;
  NeuerKnopf(Kopf, '↗ Fenster', 'In neuem Fenster oeffnen', 108, alRight, @NeuesFensterKlick);
  FTitel := TLabel.Create(Self);
  FTitel.Parent := Kopf;
  FTitel.Align := alClient;
  FTitel.Layout := tlCenter;
  FTitel.BorderSpacing.Left := Scale96ToForm(8);
  FTitel.ShowAccelChar := False;

  FInhalt := TPanel.Create(Self);
  FInhalt.Parent := Self;
  FInhalt.Align := alClient;
  FInhalt.BevelOuter := bvNone;

  FWarten := TTimer.Create(Self);
  FWarten.Interval := 100;
  FWarten.OnTimer := @Starte;

  Show;
  if Length(FWerkzeuge) > 0 then
  begin
    if Hauptfenster then FArt := 'Arbeitsplatz' else FArt := FWerkzeuge[0].Name;
    Zeige(0);
  end;
end;

function TWerkzeugFenster.NeuerKnopf(Eltern: TWinControl; const Aufschrift, Hinweis: string; Breite: Integer;
  Ausrichtung: TAlign; Klick: TNotifyEvent): TKnopf;
begin
  Result := TKnopf.Create(Self);
  Result.Parent := Eltern;
  Result.Color := TPanel(Eltern).Color;
  Result.Dunkel := Result.Color = FarbeLeiste;
  Result.Caption := Aufschrift;
  Result.Hint := Hinweis;
  Result.ShowHint := Hinweis <> '';
  if Breite > 0 then Result.Width := Scale96ToForm(Breite);
  Result.Height := Scale96ToForm(40);
  Result.Align := Ausrichtung;
  Result.OnClick := Klick;
end;

function TWerkzeugFenster.AktiverBrowser: TWVBrowser;
begin
  if FAktiv < 0 then Result := nil else Result := FAnsichten[FAktiv].Browser;
end;

// Ansichten entstehen erst beim ersten Anklicken, weil jede Arbeitsspeicher kostet.
procedure TWerkzeugFenster.Zeige(Index: Integer);
var
  i: Integer;
begin
  FAktiv := Index;
  for i := 0 to High(FSeitenKnoepfe) do FSeitenKnoepfe[i].Aktiv := i = Index;
  if FAnsichten[Index].Browser = nil then
  begin
    FAnsichten[Index].Flaeche := TWVWindowParent.Create(Self);
    FAnsichten[Index].Flaeche.Parent := FInhalt;
    FAnsichten[Index].Flaeche.Align := alClient;
    FAnsichten[Index].Browser := TWVBrowser.Create(Self);
    FAnsichten[Index].Flaeche.Browser := FAnsichten[Index].Browser;
    with FAnsichten[Index].Browser do
    begin
      DefaultURL := UTF8Decode(FWerkzeuge[Index].Adresse);
      OnAfterCreated := @Aktualisiere;
      OnNavigationCompleted := @SeiteGeladen;
      OnHistoryChanged := @Aktualisiere;
      OnDocumentTitleChanged := @Aktualisiere;
      OnInitializationError := @Fehler;
    end;
  end;
  for i := 0 to High(FAnsichten) do
    if FAnsichten[i].Flaeche <> nil then FAnsichten[i].Flaeche.Visible := i = Index;
  Aktualisiere(nil);
  FWarten.Enabled := True;
  Starte(nil);
end;

// Die WebView2-Umgebung startet asynchron; bis dahin wartet der Timer.
procedure TWerkzeugFenster.Starte(Sender: TObject);
var
  i: Integer;
begin
  // Erst im Timer: waehrend des ersten Anzeigens ueberschreibt die LCL die Lage wieder.
  if (Sender <> nil) and (FPlatz = '') then StellePlatzHer(FArt);
  if GlobalWebView2Loader.InitializationError then
  begin
    FWarten.Enabled := False;
    ShowMessage(UTF8Encode(GlobalWebView2Loader.ErrorMessage));
    Exit;
  end;
  if not GlobalWebView2Loader.Initialized then Exit;
  // Er bleibt an, bis die Lage gesetzt ist.
  FWarten.Enabled := FPlatz = '';
  for i := 0 to High(FAnsichten) do
    if (FAnsichten[i].Browser <> nil) and not FAnsichten[i].Gestartet then
    begin
      FAnsichten[i].Gestartet := True;
      FAnsichten[i].Browser.CreateBrowser(FAnsichten[i].Flaeche.Handle);
    end;
end;

procedure TWerkzeugFenster.Aktualisiere(Sender: TObject);
var
  Titel: string;
  B: TWVBrowser;
begin
  B := AktiverBrowser;
  if B = nil then Exit;
  if Sender = B then FAnsichten[FAktiv].Flaeche.UpdateSize;
  Titel := '';
  FZurueck.Enabled := B.Initialized and B.CanGoBack;
  if B.Initialized then Titel := UTF8Encode(B.DocumentTitle);
  FTitel.Caption := Titel;
  Caption := FWerkzeuge[FAktiv].Name + ' - ' + Titel;
end;

procedure TWerkzeugFenster.WerkzeugKlick(Sender: TObject);
begin
  Zeige(TKnopf(Sender).Tag);
end;

procedure TWerkzeugFenster.ZurueckKlick(Sender: TObject);
begin
  if AktiverBrowser <> nil then AktiverBrowser.GoBack;
end;

procedure TWerkzeugFenster.NeuesFensterKlick(Sender: TObject);
var
  Eins: TWerkzeuge;
  Jetzt: string;
begin
  if FAktiv < 0 then Exit;
  Eins := nil;
  Insert(FWerkzeuge[FAktiv], Eins, 0);
  // Die aktuelle Seite (z. B. die offene Mail) uebernehmen, nicht die Startadresse.
  if AktiverBrowser.Initialized then
  begin
    Jetzt := UTF8Encode(AktiverBrowser.Source);
    if Pos('http', Jetzt) = 1 then Eins[0].Adresse := Jetzt;
  end;
  TWerkzeugFenster.Neu(Eins, False, Liste);
end;

procedure TWerkzeugFenster.ListeKlick(Sender: TObject);
begin
  if Assigned(BeiEinstellungen) then BeiEinstellungen(Self);
end;

procedure TWerkzeugFenster.Geschlossen(Sender: TObject; var Aktion: TCloseAction);
begin
  MerkePlatz(nil);
  if Self = Haupt then Aktion := caHide else Aktion := caFree;
end;

procedure TWerkzeugFenster.Fehler(Sender: TObject; Code: HRESULT; const Meldung: wvstring);
begin
  ShowMessage(UTF8Encode(Meldung));
end;

procedure TWerkzeugFenster.Verschoben;
begin
  if AktiverBrowser <> nil then AktiverBrowser.NotifyParentWindowPositionChanged;
end;

procedure TWerkzeugFenster.WMMove(var Nachricht: TLMMove);
begin
  inherited;
  Verschoben;
end;

procedure TWerkzeugFenster.WMMoving(var Nachricht: TMessage);
begin
  inherited;
  Verschoben;
end;

end.
