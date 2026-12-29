unit uBridge;
{$mode objfpc}{$H+}
interface
uses SysUtils;

// Alle Strings sind UTF-8; das Programm setzt DefaultSystemCodePage := CP_UTF8.
type
  EBridge = class(Exception);
  TAttach = record
    Path, FileName: string;
    Size: Int64;
  end;
  TMail = record
    ToList, CcList, BccList, Subject, Body: string;
    Attach: array of TAttach;
  end;
const
  MaxUrlLength = 8000;
function ParseDescriptor(const Json, AttachDir: string): TMail;
// Liest den Eintrag und prüft, dass jede Anhangdatei da ist.
function LoadEntry(const JsonFile: string): TMail;
procedure DeleteEntry(const JsonFile: string; const M: TMail);
function BaseFromMailUrl(const MailUrl: string): string;
function BuildMailtoUrl(const BaseUrl: string; const M: TMail; IncludeBody: Boolean): string;
function IsAllowedBaseUrl(const Url: string): Boolean;
implementation

uses
  Classes, fpjson, jsonparser;

function Recipients(List: TJSONArray): string;
var
  i: Integer;
  Name, Address, C: string;
begin
  Result := '';
  if List = nil then Exit;
  for i := 0 to List.Count - 1 do
  begin
    Address := List.Objects[i].Get('address', '');
    if Address = '' then
      raise EBridge.Create('Empfänger ohne Adresse');
    Name := List.Objects[i].Get('name', '');
    for C in ['"', '\', '<', '>'] do
      Name := StringReplace(Name, C, '', [rfReplaceAll]);
    if (Name <> '') and (Name <> Address) then
      Address := '"' + Name + '" <' + Address + '>';
    if Result <> '' then Result := Result + ',';
    Result := Result + Address;
  end;
end;

function ParseDescriptor(const Json, AttachDir: string): TMail;
var
  Data: TJSONData;
  Root, Rec, Item: TJSONObject;
  List: TJSONArray;
  Base: string;
  i: Integer;
begin
  Result := Default(TMail);
  Base := IncludeTrailingPathDelimiter(ExpandFileName(AttachDir));
  Data := nil;
  try
    try
      Data := GetJSON(Json);
      Root := Data as TJSONObject;
      if Root.Get('version', 0) <> 1 then
        raise EBridge.Create('Unbekannte Version der Warteschlange');
      Result.Subject := Root.Get('subject', '');
      Result.Body := Root.Get('body', '');
      Rec := Root.Find('recipients', jtObject) as TJSONObject;
      if Rec <> nil then
      begin
        Result.ToList := Recipients(Rec.Find('to', jtArray) as TJSONArray);
        Result.CcList := Recipients(Rec.Find('cc', jtArray) as TJSONArray);
        Result.BccList := Recipients(Rec.Find('bcc', jtArray) as TJSONArray);
      end;
      List := Root.Find('attachments', jtArray) as TJSONArray;
      if List <> nil then
      begin
        SetLength(Result.Attach, List.Count);
        for i := 0 to List.Count - 1 do
        begin
          Item := List.Objects[i];
          Result.Attach[i].Path := Item.Get('path', '');
          // Nur Kopien aus dem eigenen Ordner hochladen, sonst könnte ein Eintrag beliebige Dateien nennen.
          if (Result.Attach[i].Path = '') or
             (Pos(AnsiUpperCase(Base), AnsiUpperCase(ExpandFileName(Result.Attach[i].Path))) <> 1) then
            raise EBridge.Create('Anhang fehlt oder liegt außerhalb der Warteschlange: ' + Item.Get('filename', ''));
          Result.Attach[i].FileName := Item.Get('filename', '');
          if Result.Attach[i].FileName = '' then
            Result.Attach[i].FileName := ExtractFileName(Result.Attach[i].Path);
        end;
      end;
    except
      on E: EBridge do raise;
      on E: Exception do raise EBridge.Create('Eintrag nicht lesbar: ' + E.Message);
    end;
  finally
    Data.Free;
  end;
end;

function Encode(const S: string): string;
var
  C: Char;
begin
  Result := '';
  for C in S do
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'] then
      Result := Result + C
    else
      Result := Result + '%' + IntToHex(Ord(C), 2);
end;

function BuildMailtoUrl(const BaseUrl: string; const M: TMail; IncludeBody: Boolean): string;
var
  Query: string = '';

  procedure Add(const Key, Value: string);
  begin
    if Value = '' then Exit;
    if Query <> '' then Query := Query + '&';
    Query := Query + Key + '=' + Encode(Value);
  end;

begin
  Add('to', M.ToList);
  Add('cc', M.CcList);
  Add('bcc', M.BccList);
  Add('subject', M.Subject);
  if IncludeBody then Add('body', M.Body);
  Result := BaseUrl + '/apps/mail/mailto?' + Query;
end;

function LoadEntry(const JsonFile: string): TMail;
var
  Lines: TStringList;
  F: TFileStream;
  i: Integer;
begin
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(JsonFile);
    Result := ParseDescriptor(Lines.Text, ChangeFileExt(JsonFile, ''));
  finally
    Lines.Free;
  end;
  // Alle Dateien vorab prüfen, damit keine halbe Mail aufgeht.
  for i := 0 to High(Result.Attach) do
  begin
    if not FileExists(Result.Attach[i].Path) then
      raise EBridge.Create('Anhang nicht gefunden: ' + Result.Attach[i].FileName);
    F := TFileStream.Create(Result.Attach[i].Path, fmOpenRead or fmShareDenyWrite);
    try
      Result.Attach[i].Size := F.Size;
    finally
      F.Free;
    end;
  end;
end;

procedure DeleteEntry(const JsonFile: string; const M: TMail);
var
  i: Integer;
begin
  // Die Beschreibung zuerst: ohne sie wird der Eintrag nie ein zweites Mal geöffnet.
  if not SysUtils.DeleteFile(JsonFile) then
    raise EBridge.Create('Eintrag lässt sich nicht löschen: ' + JsonFile);
  for i := 0 to High(M.Attach) do
    SysUtils.DeleteFile(M.Attach[i].Path);
  RemoveDir(ChangeFileExt(JsonFile, ''));
end;

function BaseFromMailUrl(const MailUrl: string): string;
begin
  Result := MailUrl;
  if Pos('/apps/', Result) > 0 then
    Result := Copy(Result, 1, Pos('/apps/', Result) - 1);
  while (Result <> '') and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
end;

function IsAllowedBaseUrl(const Url: string): Boolean;
var
  Host: string;
begin
  if Pos('@', Url) > 0 then Exit(False);
  if Pos('https://', Url) = 1 then Exit(Length(Url) > 8);
  if Pos('http://', Url) <> 1 then Exit(False);
  Host := Copy(Url, 8, MaxInt);
  if Pos('/', Host) > 0 then Host := Copy(Host, 1, Pos('/', Host) - 1);
  if Pos(':', Host) > 0 then Host := Copy(Host, 1, Pos(':', Host) - 1);
  Result := Host = 'localhost';
end;

end.
