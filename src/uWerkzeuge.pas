unit uWerkzeuge;
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils;

type
  TWerkzeug = record
    Name, Adresse: string;
  end;
  TWerkzeuge = array of TWerkzeug;
  // Gemerkte Lage eines Fensters.
  TPlatz = record
    Links, Oben, Rechts, Unten: Integer;
    Maximiert: Boolean;
  end;

function BasisAus(const Eingabe: string): string;
procedure StandardListe(const Basis: string; Ziel: TStrings);
function LeseListe(Zeilen: TStrings): TWerkzeuge;
function FindeWerkzeug(const Liste: TWerkzeuge; const Name: string): Integer;
function StartNamen(Zeilen: TStrings): TStringArray;
function FreierPlatz(const Name: string; Belegt: TStrings): string;
function DatenOrdner(const ExeOrdner, ProfilBasis: string; NebenDerExe: Boolean): string;
function PlatzText(const P: TPlatz): string;
function PlatzAus(const Text: string; out P: TPlatz): Boolean;

implementation

function IstWeb(const s: string): Boolean;
begin
  Result := (Pos('https://', LowerCase(s)) = 1) or (Pos('http://', LowerCase(s)) = 1);
end;

function BasisAus(const Eingabe: string): string;
var
  s: string;
  p: Integer;
  Teil: string;
begin
  s := Trim(Eingabe);
  if s = '' then Exit('');
  if Pos('://', s) = 0 then s := 'https://' + s;
  if not IstWeb(s) then Exit('');
  for Teil in ['/apps/', '/login'] do
  begin
    p := Pos(Teil, s);
    if p > 0 then SetLength(s, p - 1);
  end;
  while (s <> '') and (s[Length(s)] = '/') do SetLength(s, Length(s) - 1);
  Result := s;
end;

procedure StandardListe(const Basis: string; Ziel: TStrings);
begin
  Ziel.Clear;
  Ziel.Add('# Ein Werkzeug je Zeile: Name=Adresse');
  Ziel.Add('# Fenster beim Programmstart (ohne # davor aktiv): Arbeitsplatz oder Namen von unten');
  Ziel.Add('# Start=Mail,Kalender');
  Ziel.Add('Mail=' + Basis + '/apps/mail/');
  Ziel.Add('Kalender=' + Basis + '/apps/calendar/');
  Ziel.Add('Deck=' + Basis + '/apps/deck/');
  Ziel.Add('Tasks=' + Basis + '/apps/tasks/');
end;

function LeseListe(Zeilen: TStrings): TWerkzeuge;
var
  i, p: Integer;
  w: TWerkzeug;
  z: string;
begin
  Result := nil;
  for i := 0 to Zeilen.Count - 1 do
  begin
    z := Trim(Zeilen[i]);
    p := Pos('=', z);
    if (p = 0) or (z[1] = '#') then Continue;
    w.Name := Trim(Copy(z, 1, p - 1));
    w.Adresse := Trim(Copy(z, p + 1, MaxInt));
    if (w.Name = '') or not IstWeb(w.Adresse) then Continue;
    Insert(w, Result, Length(Result));
  end;
end;

function FindeWerkzeug(const Liste: TWerkzeuge; const Name: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(Liste) do
    if SameText(Liste[i].Name, Name) then Exit(i);
  Result := -1;
end;

// Zeile "Start=Mail,Kalender": Fenster, die beim Programmstart aufgehen.
function StartNamen(Zeilen: TStrings): TStringArray;
var
  i, p: Integer;
  z, Teil: string;
begin
  Result := nil;
  for i := 0 to Zeilen.Count - 1 do
  begin
    z := Trim(Zeilen[i]);
    p := Pos('=', z);
    if (p = 0) or not SameText(Trim(Copy(z, 1, p - 1)), 'Start') then Continue;
    for Teil in Copy(z, p + 1, MaxInt).Split([',']) do
      if Trim(Teil) <> '' then Insert(Trim(Teil), Result, Length(Result));
  end;
end;

function FreierPlatz(const Name: string; Belegt: TStrings): string;
var
  i: Integer;
begin
  i := 0;
  repeat
    Inc(i);
    Result := Name + '.' + IntToStr(i);
  until Belegt.IndexOf(Result) < 0;
end;

function PlatzText(const P: TPlatz): string;
begin
  Result := Format('%d,%d,%d,%d,%d', [P.Links, P.Oben, P.Rechts, P.Unten, Ord(P.Maximiert)]);
end;

function PlatzAus(const Text: string; out P: TPlatz): Boolean;
var
  T: TStringArray;
  M: Integer;
begin
  P := Default(TPlatz);
  T := Text.Split([',']);
  Result := (Length(T) = 5) and TryStrToInt(T[0], P.Links) and TryStrToInt(T[1], P.Oben)
    and TryStrToInt(T[2], P.Rechts) and TryStrToInt(T[3], P.Unten) and TryStrToInt(T[4], M)
    // Winzige Fenster waeren nicht mehr zu greifen.
    and (P.Rechts - P.Links >= 200) and (P.Unten - P.Oben >= 150);
  if Result then P.Maximiert := M = 1;
end;

// Installiert unter "Programme" ist neben der .exe nichts schreibbar; dort liegt auch kein daten-Ordner.
function DatenOrdner(const ExeOrdner, ProfilBasis: string; NebenDerExe: Boolean): string;
begin
  if NebenDerExe then
    Result := ExeOrdner + 'daten' + PathDelim
  else
    Result := IncludeTrailingPathDelimiter(ProfilBasis) + 'NextcloudFenster' + PathDelim;
end;

end.
