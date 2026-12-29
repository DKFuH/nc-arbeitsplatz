unit uMailBruecke;
// Überwacht die go-mapi-Warteschlange und öffnet je Eintrag ein Schreibfenster von Nextcloud Mail.
// Die Anhänge legt WebView2 in das Anhang-Feld; hochladen tut Mail selbst. Gesendet wird nur per Klick.
{$mode objfpc}{$H+}
interface

type
  TMeldung = procedure(const Text: string) of object;
  TFensterZaehler = procedure;

var
  MailBrueckeZeitlimit: Integer = 180;   // Sekunden bis zur Meldung (Zeit zum Anmelden)
  MailBrueckeMeldung: TMeldung = nil;    // nil = Meldungsfenster
  // Für das Programm, das beim letzten Fenster endet: Schreibfenster mitzählen.
  MailBrueckeFensterAuf: TFensterZaehler = nil;
  MailBrueckeFensterZu: TFensterZaehler = nil;
  MailBrueckeProtokoll: TMeldung = nil;  // Fehlersuche; nie Empfänger, Betreff oder Text

// MailUrl ist die Adresse des Eintrags "Mail". Der WebView2-Loader muss gestartet werden (oder sein).
procedure StarteMailBruecke(const MailUrl: string; const QueueDir: string = '');

implementation

uses
  Classes, SysUtils, Forms, Controls, ExtCtrls, Dialogs, Clipbrd, fpjson, jsonparser,
  uWVBrowser, uWVBrowserBase, uWVWindowParent, uWVLoader, uWVTypes, uWVTypeLibrary, uBridge;

const
  Takt = 500;
  Feld = 'document.querySelector(''.new-message-attachments input[type=file]'')';
  // Nur Zahlen und Zustände, keine Inhalte der Seite.
  Zustand = '[document.readyState, document.visibilityState, "elemente=" + document.getElementsByTagName("*").length,' +
    ' "text=" + (document.body ? document.body.innerText.length : 0),' +
    ' "schreibfenster=" + document.querySelectorAll(".new-message-attachments").length,' +
    ' "groesse=" + innerWidth + "x" + innerHeight].join(" ")';
  // Fertig ist ein Anhang erst ohne Fortschrittsbalken und ohne Fehler (Klassen aus ComposerAttachment.vue).
  FertigeNamen =
    '[...document.querySelectorAll(''.new-message-attachments li.composer-attachment'')]' +
    '.filter(x => !x.classList.contains(''composer-attachment--with-error'') && !x.querySelector(''.attachments-upload-progress''))' +
    '.map(x => x.querySelector(''.new-message-attachment-name'').textContent.trim())';
  // shortcut: der Balken kann kurz vor der Antwort des Servers verschwinden, deshalb 3 s Ruhe; reicht das nicht, Netzwerkantworten über DevTools abwarten.
  RuhigeTakte = 6;

type
  TStand = (stFeld, stSetzen, stPruefen, stAus);

  TSchreibfenster = class(TForm)
  private
    FFlaeche: TWVWindowParent;
    FBrowser: TWVBrowser;
    FUhr: TTimer;
    FStand: TStand;
    FSeite, FZustand: string;
    FTakte, FRuhig: Integer;
    FGestartet: Boolean;
    FJson, FBasis: string;
    FMail: TMail;
    procedure Tick(Sender: TObject);
    procedure Erstellt(Sender: TObject);
    procedure Geladen(Sender: TObject; const aWebView: ICoreWebView2;
      const aArgs: ICoreWebView2NavigationCompletedEventArgs);
    procedure Devtools(Sender: TObject; aErrorCode: HRESULT; const aResult: wvstring; aExecutionID: Integer);
    procedure Skript(Sender: TObject; aErrorCode: HRESULT; const aResult: wvstring; aExecutionID: Integer);
    procedure Geschlossen(Sender: TObject; var Aktion: TCloseAction);
    procedure Fertig;
    procedure Aufgeben(const Grund: string);
  public
    constructor Oeffne(const Json, Basis: string; const Mail: TMail);
  end;

  TWaechter = class(TComponent)
  private
    FOrdner, FBasis: string;
    FGesehen: TStringList;
    procedure Tick(Sender: TObject);
  public
    destructor Destroy; override;
  end;

var
  Waechter: TWaechter = nil;

procedure Melde(const Text: string);
begin
  if Assigned(MailBrueckeMeldung) then MailBrueckeMeldung(Text)
  else ShowMessage(Text);
end;

procedure Protokoll(const Text: string);
begin
  if Assigned(MailBrueckeProtokoll) then MailBrueckeProtokoll(Text);
end;

constructor TSchreibfenster.Oeffne(const Json, Basis: string; const Mail: TMail);
var
  Url: string;
begin
  inherited CreateNew(Application);
  FJson := Json;
  FBasis := Basis;
  FMail := Mail;
  Caption := 'Neue Nachricht';
  Position := poScreenCenter;
  Width := Scale96ToForm(1100);
  Height := Scale96ToForm(800);
  OnClose := @Geschlossen;

  Url := BuildMailtoUrl(Basis, Mail, True);
  if Length(Url) > MaxUrlLength then
  begin
    Clipboard.AsText := Mail.Body;
    Url := BuildMailtoUrl(Basis, Mail, False);
    Melde('Der Text ist zu lang für die Übergabe. Er liegt in der Zwischenablage und kann mit Strg+V eingefügt werden.');
  end;

  FFlaeche := TWVWindowParent.Create(Self);
  FFlaeche.Parent := Self;
  FFlaeche.Align := alClient;
  FBrowser := TWVBrowser.Create(Self);
  FFlaeche.Browser := FBrowser;
  FBrowser.DefaultURL := UTF8Decode(Url);
  FBrowser.OnAfterCreated := @Erstellt;
  FBrowser.OnNavigationCompleted := @Geladen;
  FBrowser.OnCallDevToolsProtocolMethodCompleted := @Devtools;
  FBrowser.OnExecuteScriptCompleted := @Skript;

  FUhr := TTimer.Create(Self);
  FUhr.Interval := Takt;
  FUhr.OnTimer := @Tick;
  ShowInTaskBar := stAlways;  // kein Hauptformular: sonst fehlt das Fenster in der Taskleiste
  Show;
  if Assigned(MailBrueckeFensterAuf) then MailBrueckeFensterAuf();
end;

procedure TSchreibfenster.Tick(Sender: TObject);
var
  Seite: string;
begin
  if not GlobalWebView2Loader.Initialized then Exit;
  if not FGestartet then
  begin
    FGestartet := True;
    FBrowser.CreateBrowser(FFlaeche.Handle);
    Exit;
  end;
  Inc(FTakte);
  if FBrowser.Initialized then
  begin
    // Nur die Adresse ohne Abfrage protokollieren.
    Seite := UTF8Encode(FBrowser.Source);
    if Pos('?', Seite) > 0 then Seite := Copy(Seite, 1, Pos('?', Seite) - 1);
    if Seite <> FSeite then Protokoll('Seite ' + Seite);
    FSeite := Seite;
  end;
  if FTakte > MailBrueckeZeitlimit * 1000 div Takt then
  begin
    Aufgeben('Die Anhänge konnten nicht angehängt werden.');
    Exit;
  end;
  if FBrowser.Initialized and Assigned(MailBrueckeProtokoll) and (FTakte mod 10 = 0) then
    FBrowser.ExecuteScript(UTF8Decode(Zustand), 4);
  // Nie Dateien in eine fremde Seite legen (z. B. ein Anmeldedienst mit gleich aussehendem Feld).
  if not FBrowser.Initialized or (Pos(FBasis + '/', UTF8Encode(FBrowser.Source)) <> 1) then Exit;
  case FStand of
    stFeld: FBrowser.CallDevToolsProtocolMethod('Runtime.evaluate',
              UTF8Decode('{"expression":"' + StringToJSONString(Feld) + '"}'), 1);
    stPruefen: FBrowser.ExecuteScript(UTF8Decode(FertigeNamen), 3);
  end;
end;

// Ohne diesen Aufruf zeichnet WebView2 nicht: die Seite läuft, das Fenster bleibt grau.
procedure TSchreibfenster.Erstellt(Sender: TObject);
begin
  FFlaeche.UpdateSize;
end;

procedure TSchreibfenster.Geladen(Sender: TObject; const aWebView: ICoreWebView2;
  const aArgs: ICoreWebView2NavigationCompletedEventArgs);
var
  Gelungen: Integer;
  Status: COREWEBVIEW2_WEB_ERROR_STATUS;
begin
  aArgs.Get_IsSuccess(Gelungen);
  aArgs.Get_WebErrorStatus(Status);
  Protokoll(Format('Geladen gelungen=%d fehlerstatus=%d', [Gelungen, Ord(Status)]));
end;

procedure TSchreibfenster.Devtools(Sender: TObject; aErrorCode: HRESULT; const aResult: wvstring; aExecutionID: Integer);
var
  Antwort, Id: TJSONData;
  Auftrag: TJSONObject;
  Dateien: TJSONArray;
  i: Integer;
begin
  if aExecutionID = 2 then
  begin
    if aErrorCode <> 0 then Aufgeben('Das Anhang-Feld hat die Dateien nicht angenommen.');
    Exit;
  end;
  if (aErrorCode <> 0) or (FStand <> stFeld) then Exit;
  Antwort := GetJSON(UTF8Encode(aResult));
  try
    Id := Antwort.FindPath('result.objectId');
    if Id = nil then Exit;                         // Feld noch nicht da
    if Length(FMail.Attach) = 0 then
    begin
      Fertig;
      Exit;
    end;
    FStand := stSetzen;
    Protokoll('Anhang-Feld gefunden, setze Dateien');
    Dateien := TJSONArray.Create;
    for i := 0 to High(FMail.Attach) do
      Dateien.Add(ExpandFileName(FMail.Attach[i].Path));
    Auftrag := TJSONObject.Create(['objectId', Id.AsString, 'files', Dateien]);
    try
      FBrowser.CallDevToolsProtocolMethod('DOM.setFileInputFiles', UTF8Decode(Auftrag.AsJSON), 2);
    finally
      Auftrag.Free;
    end;
    FStand := stPruefen;
  finally
    Antwort.Free;
  end;
end;

procedure TSchreibfenster.Skript(Sender: TObject; aErrorCode: HRESULT; const aResult: wvstring; aExecutionID: Integer);
var
  Daten: TJSONData;
  Namen: TStringList;
  i, k: Integer;
  Alle: Boolean;
begin
  if aExecutionID = 4 then
  begin
    if UTF8Encode(aResult) <> FZustand then Protokoll('Zustand ' + UTF8Encode(aResult));
    FZustand := UTF8Encode(aResult);
    Exit;
  end;
  if (aErrorCode <> 0) or (FStand <> stPruefen) then Exit;
  Daten := GetJSON(UTF8Encode(aResult));
  Namen := TStringList.Create;
  try
    if not (Daten is TJSONArray) then Exit;
    for i := 0 to Daten.Count - 1 do
      Namen.Add(TJSONArray(Daten).Strings[i]);
    Alle := True;
    for i := 0 to High(FMail.Attach) do
    begin
      k := Namen.IndexOf(ExtractFileName(FMail.Attach[i].Path));
      if k < 0 then Alle := False
      else Namen.Delete(k);
    end;
    if Alle then Inc(FRuhig) else FRuhig := 0;
    if FRuhig >= RuhigeTakte then Fertig;
  finally
    Namen.Free;
    Daten.Free;
  end;
end;

procedure TSchreibfenster.Fertig;
begin
  FStand := stAus;
  FUhr.Enabled := False;
  Protokoll('Anhänge stehen, Eintrag wird gelöscht');
  try
    DeleteEntry(FJson, FMail);
  except
    on E: Exception do Melde(E.Message);
  end;
end;

procedure TSchreibfenster.Aufgeben(const Grund: string);
var
  i: Integer;
  Hinweis: string;
begin
  FStand := stAus;
  FUhr.Enabled := False;
  Hinweis := Grund + LineEnding + 'Die Mail bleibt in der Warteschlange und wird beim nächsten Start erneut geöffnet.';
  for i := 0 to High(FMail.Attach) do
    Hinweis := Hinweis + LineEnding + '- ' + FMail.Attach[i].FileName;
  Melde(Hinweis);
end;

procedure TSchreibfenster.Geschlossen(Sender: TObject; var Aktion: TCloseAction);
begin
  // Vorzeitig geschlossen: nichts löschen.
  Protokoll('Fenster geschlossen');
  FStand := stAus;
  FUhr.Enabled := False;
  Aktion := caFree;
  if Assigned(MailBrueckeFensterZu) then MailBrueckeFensterZu();
end;

procedure TWaechter.Tick(Sender: TObject);
var
  Suche: TSearchRec;
  Json: string;
begin
  if FindFirst(FOrdner + '*.json', faAnyFile, Suche) <> 0 then Exit;
  try
    repeat
      Json := FOrdner + Suche.Name;
      if FGesehen.IndexOf(Json) >= 0 then Continue;
      // Vor dem Öffnen merken: die Meldung lässt den Timer weiterlaufen.
      FGesehen.Add(Json);
      try
        TSchreibfenster.Oeffne(Json, FBasis, LoadEntry(Json));
      except
        on E: Exception do Melde(Suche.Name + ': ' + E.Message);
      end;
    until FindNext(Suche) <> 0;
  finally
    FindClose(Suche);
  end;
end;

destructor TWaechter.Destroy;
begin
  FGesehen.Free;
  inherited Destroy;
end;

procedure StarteMailBruecke(const MailUrl: string; const QueueDir: string);
var
  Uhr: TTimer;
  Basis, Ordner: string;
begin
  if Waechter <> nil then Exit;
  Basis := BaseFromMailUrl(MailUrl);
  if not IsAllowedBaseUrl(Basis) then
  begin
    Melde('Mail-Brücke nicht gestartet: Die Adresse muss mit https:// beginnen.');
    Exit;
  end;
  Ordner := QueueDir;
  if Ordner = '' then
    Ordner := GetEnvironmentVariable('LOCALAPPDATA') + '\go-mapi\queue';
  Waechter := TWaechter.Create(Application);
  Waechter.FBasis := Basis;
  Waechter.FOrdner := IncludeTrailingPathDelimiter(Ordner);
  Waechter.FGesehen := TStringList.Create;
  Uhr := TTimer.Create(Waechter);
  Uhr.Interval := 1000;
  Uhr.OnTimer := @Waechter.Tick;
end;

end.
