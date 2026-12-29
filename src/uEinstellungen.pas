unit uEinstellungen;
// Einstellungsfenster (Menuepunkte, Startfenster, Autostart) und die Windows-Eintraege dazu.
{$mode objfpc}{$H+}

interface

// True, wenn gespeichert wurde.
function BearbeiteEinstellungen(const ListenDatei: string): Boolean;
// Vom Installer abgefragte Nextcloud-Adresse, sonst leer.
function InstallierteAdresse: string;

implementation

uses
  Classes, SysUtils, Forms, Controls, Graphics, Grids, StdCtrls, ExtCtrls, Dialogs, Registry, Windows,
  uWerkzeuge;

const
  RunPfad = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RunName = 'NCArbeitsplatz';
  SpalteStart = 0;
  SpalteName = 1;
  SpalteAdresse = 2;

function LiesRegistry(Wurzel: HKEY; const Pfad, Name: string): string;
var
  R: TRegistry;
begin
  Result := '';
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := Wurzel;
    if R.OpenKeyReadOnly(Pfad) and R.ValueExists(Name) then Result := R.ReadString(Name);
  finally
    R.Free;
  end;
end;

function InstallierteAdresse: string;
begin
  Result := LiesRegistry(HKEY_LOCAL_MACHINE, 'Software\NCArbeitsplatz', 'Adresse');
end;

function FuerAlleEingetragen: Boolean;
begin
  Result := LiesRegistry(HKEY_LOCAL_MACHINE, RunPfad, RunName) <> '';
end;

// Den Eintrag fuer alle Benutzer kann nur der Installer aendern; abschalten laesst er sich
// trotzdem, weil das Programm bei "--autostart" die Zeile "Autostart=Nein" beachtet.
procedure SetzeAutostart(An: Boolean);
var
  R: TRegistry;
begin
  R := TRegistry.Create;
  try
    R.RootKey := HKEY_CURRENT_USER;
    if not R.OpenKey(RunPfad, True) then Exit;
    if An and not FuerAlleEingetragen then
      R.WriteString(RunName, '"' + ParamStr(0) + '" --autostart')
    else if R.ValueExists(RunName) then
      R.DeleteValue(RunName);
  finally
    R.Free;
  end;
end;

type
  TDialog = class(TForm)
  private
    FTabelle: TStringGrid;
    FHaupt, FAutostart: TCheckBox;
    FDatei, FAdresseAlt: string;
    FAdresse: TEdit;
    procedure Lade;
    function Werkzeuge: TWerkzeuge;
    function Startfenster: TStringArray;
    procedure NeuKlick(Sender: TObject);
    procedure WegKlick(Sender: TObject);
    procedure HochKlick(Sender: TObject);
    procedure RunterKlick(Sender: TObject);
    procedure SpeichernKlick(Sender: TObject);
    function Knopf(Eltern: TWinControl; const Aufschrift: string; Klick: TNotifyEvent): TButton;
  public
    constructor Neu(const Datei: string);
  end;

function TDialog.Knopf(Eltern: TWinControl; const Aufschrift: string; Klick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := Eltern;
  Result.Caption := Aufschrift;
  Result.Width := Scale96ToForm(110);
  Result.Height := Scale96ToForm(32);
  Result.BorderSpacing.Right := Scale96ToForm(8);
  Result.OnClick := Klick;
end;

constructor TDialog.Neu(const Datei: string);
var
  Leiste, Fuss: TPanel;
  Hinweis, Aufschrift: TLabel;
  Kopf: TPanel;
  B: TButton;

  function Zeile(Ausrichtung: TAlign; Hoehe: Integer): TPanel;
  begin
    Result := TPanel.Create(Self);
    Result.Parent := Self;
    Result.Align := Ausrichtung;
    Result.Height := Scale96ToForm(Hoehe);
    Result.BevelOuter := bvNone;
    Result.BorderSpacing.Left := Scale96ToForm(12);
    Result.BorderSpacing.Right := Scale96ToForm(12);
  end;

  function Haken(const Aufschrift: string; Oben: Integer): TCheckBox;
  begin
    Result := TCheckBox.Create(Self);
    Result.Parent := Fuss;
    Result.Caption := Aufschrift;
    Result.SetBounds(0, Scale96ToForm(Oben), Scale96ToForm(500), Scale96ToForm(24));
  end;

  procedure Spalte(const Titel: string; Breite: Integer; Stil: TColumnButtonStyle);
  var
    S: TGridColumn;
  begin
    S := FTabelle.Columns.Add;
    S.Title.Caption := Titel;
    S.Width := Scale96ToForm(Breite);
    S.ButtonStyle := Stil;
  end;

begin
  inherited CreateNew(nil);
  FDatei := Datei;
  Caption := 'Einstellungen - NC Arbeitsplatz';
  Position := poScreenCenter;
  ShowInTaskBar := stAlways;
  Font.Name := 'Segoe UI';
  Font.Height := -Scale96ToForm(14);
  Width := Scale96ToForm(760);
  Height := Scale96ToForm(520);

  Hinweis := TLabel.Create(Self);
  Hinweis.Parent := Self;
  Hinweis.Align := alTop;
  Hinweis.BorderSpacing.Around := Scale96ToForm(12);
  Hinweis.WordWrap := True;
  Hinweis.Caption := 'Eine neue Nextcloud-Adresse übernehmen alle Menüpunkte der alten. Darunter die Menüpunkte ' +
    'in der Reihenfolge der Seitenleiste. „Senden“ aus anderen Programmen braucht den Eintrag „Mail“ und ' +
    'nutzt eine neue Adresse erst nach einem Neustart.';

  Kopf := Zeile(alTop, 32);
  Kopf.BorderSpacing.Top := Scale96ToForm(12);
  Aufschrift := TLabel.Create(Self);
  Aufschrift.Parent := Kopf;
  Aufschrift.Caption := 'Nextcloud-Adresse';
  Aufschrift.SetBounds(0, Scale96ToForm(6), Scale96ToForm(140), Scale96ToForm(22));
  FAdresse := TEdit.Create(Self);
  FAdresse.Parent := Kopf;
  FAdresse.SetBounds(Scale96ToForm(150), Scale96ToForm(2), Kopf.Width - Scale96ToForm(150), Scale96ToForm(28));
  FAdresse.Anchors := [akLeft, akTop, akRight];
  Aufschrift.FocusControl := FAdresse;

  Fuss := Zeile(alBottom, 108);
  FHaupt := Haken('Arbeitsplatz (Hauptfenster) beim Start öffnen', 4);
  FAutostart := Haken('Mit Windows starten', 30);
  B := Knopf(Fuss, 'Abbrechen', nil);
  B.ModalResult := mrCancel;
  B.Cancel := True;
  B.SetBounds(Fuss.Width - B.Width, Scale96ToForm(64), B.Width, B.Height);
  B.Anchors := [akTop, akRight];
  B := Knopf(Fuss, 'Speichern', @SpeichernKlick);
  B.Default := True;
  B.SetBounds(Fuss.Width - 2 * B.Width - Scale96ToForm(8), Scale96ToForm(64), B.Width, B.Height);
  B.Anchors := [akTop, akRight];

  Leiste := Zeile(alBottom, 40);
  Leiste.BorderSpacing.Top := Scale96ToForm(8);
  // alLeft schiebt den zuletzt angelegten Knopf nach links, deshalb von hinten.
  Knopf(Leiste, 'Nach unten', @RunterKlick).Align := alLeft;
  Knopf(Leiste, 'Nach oben', @HochKlick).Align := alLeft;
  Knopf(Leiste, 'Entfernen', @WegKlick).Align := alLeft;
  Knopf(Leiste, 'Neu', @NeuKlick).Align := alLeft;

  FTabelle := TStringGrid.Create(Self);
  FTabelle.Parent := Self;
  FTabelle.Align := alClient;
  FTabelle.BorderSpacing.Left := Scale96ToForm(12);
  FTabelle.BorderSpacing.Right := Scale96ToForm(12);
  FTabelle.FixedCols := 0;
  FTabelle.RowCount := 1;
  FTabelle.DefaultRowHeight := Scale96ToForm(28);
  FTabelle.Options := FTabelle.Options + [goEditing, goColSizing, goAlwaysShowEditor] - [goRangeSelect];
  Spalte('Beim Start', 90, cbsCheckboxColumn);
  Spalte('Name', 140, cbsAuto);
  Spalte('Adresse', 460, cbsAuto);
  FTabelle.AutoFillColumns := False;

  Lade;
end;

procedure TDialog.Lade;
var
  Zeilen: TStringList;
  W: TWerkzeuge;
  Start: TStringArray;
  i: Integer;
  s: string;
begin
  Zeilen := TStringList.Create;
  try
    Zeilen.LoadFromFile(FDatei);
    W := LeseListe(Zeilen);
    Start := StartNamen(Zeilen);
    FAutostart.Checked := AutostartGewollt(Zeilen) and
      (FuerAlleEingetragen or (LiesRegistry(HKEY_CURRENT_USER, RunPfad, RunName) <> ''));
  finally
    Zeilen.Free;
  end;
  FAdresseAlt := NextcloudAdresse(W);
  FAdresse.Text := FAdresseAlt;
  FTabelle.RowCount := Length(W) + 1;
  for i := 0 to High(W) do
  begin
    FTabelle.Cells[SpalteStart, i + 1] := '0';
    for s in Start do
      if SameText(s, W[i].Name) then FTabelle.Cells[SpalteStart, i + 1] := '1';
    FTabelle.Cells[SpalteName, i + 1] := W[i].Name;
    FTabelle.Cells[SpalteAdresse, i + 1] := W[i].Adresse;
  end;
  for s in Start do
    if SameText(s, 'Arbeitsplatz') then FHaupt.Checked := True;
end;

function TDialog.Werkzeuge: TWerkzeuge;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, FTabelle.RowCount - 1);
  for i := 0 to High(Result) do
  begin
    Result[i].Name := Trim(FTabelle.Cells[SpalteName, i + 1]);
    Result[i].Adresse := Trim(FTabelle.Cells[SpalteAdresse, i + 1]);
  end;
end;

function TDialog.Startfenster: TStringArray;
var
  i: Integer;
begin
  Result := nil;
  for i := 1 to FTabelle.RowCount - 1 do
    if FTabelle.Cells[SpalteStart, i] = '1' then
      Insert(Trim(FTabelle.Cells[SpalteName, i]), Result, Length(Result));
  if FHaupt.Checked then Insert('Arbeitsplatz', Result, Length(Result));
end;

procedure TDialog.NeuKlick(Sender: TObject);
begin
  FTabelle.RowCount := FTabelle.RowCount + 1;
  FTabelle.Cells[SpalteStart, FTabelle.RowCount - 1] := '0';
  FTabelle.Cells[SpalteAdresse, FTabelle.RowCount - 1] := 'https://';
  FTabelle.Row := FTabelle.RowCount - 1;
  FTabelle.Col := SpalteName;
  FTabelle.SetFocus;
end;

procedure TDialog.WegKlick(Sender: TObject);
begin
  FTabelle.EditorMode := False;
  if FTabelle.Row > 0 then FTabelle.DeleteRow(FTabelle.Row);
end;

procedure TDialog.HochKlick(Sender: TObject);
begin
  FTabelle.EditorMode := False;
  if FTabelle.Row < 2 then Exit;
  FTabelle.ExchangeColRow(False, FTabelle.Row, FTabelle.Row - 1);
  FTabelle.Row := FTabelle.Row - 1;
end;

procedure TDialog.RunterKlick(Sender: TObject);
begin
  FTabelle.EditorMode := False;
  if (FTabelle.Row < 1) or (FTabelle.Row >= FTabelle.RowCount - 1) then Exit;
  FTabelle.ExchangeColRow(False, FTabelle.Row, FTabelle.Row + 1);
  FTabelle.Row := FTabelle.Row + 1;
end;

procedure TDialog.SpeichernKlick(Sender: TObject);
var
  W: TWerkzeuge;
  Zeilen: TStringList;
  Fehler, Basis: string;
begin
  // Uebernimmt die Zelle, in der gerade getippt wird.
  FTabelle.EditorMode := False;
  W := Werkzeuge;
  Basis := BasisAus(FAdresse.Text);
  if Basis = '' then
  begin
    ShowMessage('Bitte eine Nextcloud-Adresse angeben, z. B. cloud.example.de.');
    Exit;
  end;
  if Basis <> FAdresseAlt then Umbasieren(W, FAdresseAlt, Basis);
  Fehler := EintragFehler(W);
  if Fehler <> '' then
  begin
    ShowMessage(Fehler);
    Exit;
  end;
  Zeilen := TStringList.Create;
  try
    SchreibeListe(W, Startfenster, FAutostart.Checked, Zeilen);
    try
      // Erst vollstaendig daneben schreiben, damit ein Abbruch die alte Liste nicht zerstoert.
      Zeilen.SaveToFile(FDatei + '.neu');
      if not MoveFileExW(PWideChar(UTF8Decode(FDatei + '.neu')), PWideChar(UTF8Decode(FDatei)), MOVEFILE_REPLACE_EXISTING) then
        RaiseLastOSError;
      SetzeAutostart(FAutostart.Checked);
    except
      on E: Exception do
      begin
        ShowMessage('Speichern fehlgeschlagen: ' + E.Message);
        Exit;
      end;
    end;
  finally
    Zeilen.Free;
  end;
  ModalResult := mrOk;
end;

var
  Offen: TDialog = nil;

function BearbeiteEinstellungen(const ListenDatei: string): Boolean;
begin
  // Tray-Menue und Seitenleiste koennen denselben Aufruf ausloesen.
  if Offen <> nil then
  begin
    Offen.BringToFront;
    Exit(False);
  end;
  Offen := TDialog.Neu(ListenDatei);
  try
    Result := Offen.ShowModal = mrOk;
  finally
    FreeAndNil(Offen);
  end;
end;

end.
