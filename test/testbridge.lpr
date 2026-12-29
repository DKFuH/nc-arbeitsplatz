program testbridge;
{$mode objfpc}{$H+}
uses
  Classes, SysUtils, fpcunit, testregistry, consoletestrunner, uBridge;

const
  Dir = 'C:\q\msg1';

type
  TEntryTest = class(TTestCase)
  private
    Json, Files: string;
    procedure Queue(Count: Integer);
  protected
    procedure SetUp; override;
  published
    procedure LoadsSizes;
    procedure LoadFailsOnMissingFile;
    procedure DeleteRemovesJsonAndFolder;
  end;

  TBridgeTest = class(TTestCase)
  private
    function Desc(const Version, Address, Path: string): string;
    procedure AssertRejected(const Json: string);
    function Mail: TMail;
  published
    procedure ParsesFixture;
    procedure RejectsVersion0And2;
    procedure RejectsEmptyAddress;
    procedure RejectsPathOutsideStem;
    procedure EncodesSpecialChars;
    procedure NoAttachmentParam;
    procedure BaseFromMail;
    procedure OmitsBody;
    procedure AllowedUrls;
  end;

function TBridgeTest.Desc(const Version, Address, Path: string): string;
begin
  Result := '{"version":' + Version + ',"subject":"Angebot Küche","body":"Hallo","bodyFormat":"plain",' +
    '"recipients":{"to":[{"name":"Müller, Hans","address":"' + Address + '"}],"cc":[{"address":"c@example.org"}],"bcc":[]},' +
    '"attachments":[{"filename":"a.pdf","path":"' + StringReplace(Path, '\', '\\', [rfReplaceAll]) + '","size":5}]}';
end;

procedure TBridgeTest.AssertRejected(const Json: string);
begin
  try
    ParseDescriptor(Json, Dir);
    Fail('nicht abgelehnt: ' + Json);
  except
    on EBridge do ;
  end;
end;

procedure TBridgeTest.ParsesFixture;
var M: TMail;
begin
  M := ParseDescriptor(Desc('1', 'hans@example.org', Dir + '\a.pdf'), Dir);
  AssertEquals('"Müller, Hans" <hans@example.org>', M.ToList);
  AssertEquals('c@example.org', M.CcList);
  AssertEquals('', M.BccList);
  AssertEquals('Angebot Küche', M.Subject);
  AssertEquals('Hallo', M.Body);
  AssertEquals(1, Length(M.Attach));
  AssertEquals('a.pdf', M.Attach[0].FileName);
  AssertEquals(Dir + '\a.pdf', M.Attach[0].Path);
end;

procedure TBridgeTest.RejectsVersion0And2;
begin
  AssertRejected(Desc('0', 'a@b.de', Dir + '\a.pdf'));
  AssertRejected(Desc('2', 'a@b.de', Dir + '\a.pdf'));
  AssertRejected('kein json');
end;

procedure TBridgeTest.RejectsEmptyAddress;
begin
  AssertRejected(Desc('1', '', Dir + '\a.pdf'));
end;

procedure TBridgeTest.RejectsPathOutsideStem;
begin
  AssertRejected(Desc('1', 'a@b.de', 'C:\geheim\a.pdf'));
  AssertRejected(Desc('1', 'a@b.de', Dir + '\..\a.pdf'));
  AssertRejected(Desc('1', 'a@b.de', Dir + 'x\a.pdf'));
  AssertRejected(Desc('1', 'a@b.de', ''));
end;

function TBridgeTest.Mail: TMail;
begin
  Result := Default(TMail);
  Result.ToList := 'a@b.de';
  Result.Subject := 'S';
  Result.Body := 'a&b #1 100% +' + #13#10;
end;

procedure TBridgeTest.EncodesSpecialChars;
begin
  AssertEquals('https://x.de/apps/mail/mailto?to=a%40b.de&subject=S&body=a%26b%20%231%20100%25%20%2B%0D%0A',
    BuildMailtoUrl('https://x.de', Mail, True));
end;

procedure TBridgeTest.NoAttachmentParam;
var M: TMail;
begin
  M := Mail;
  SetLength(M.Attach, 1);
  M.Attach[0].FileName := 'a.pdf';
  AssertEquals(0, Pos('attach', BuildMailtoUrl('https://x.de', M, True)));
end;

procedure TBridgeTest.BaseFromMail;
begin
  AssertEquals('https://x.de', BaseFromMailUrl('https://x.de/apps/mail/'));
  AssertEquals('https://x.de/index.php', BaseFromMailUrl('https://x.de/index.php/apps/mail/box/1'));
  AssertEquals('http://localhost:8080', BaseFromMailUrl('http://localhost:8080'));
end;

procedure TBridgeTest.OmitsBody;
begin
  AssertEquals(0, Pos('body=', BuildMailtoUrl('https://x.de', Mail, False)));
end;

procedure TBridgeTest.AllowedUrls;
begin
  AssertTrue(IsAllowedBaseUrl('https://x.de'));
  AssertTrue(IsAllowedBaseUrl('http://localhost:8080'));
  AssertTrue(IsAllowedBaseUrl('http://localhost/index.php'));
  AssertFalse(IsAllowedBaseUrl('http://x.de'));
  AssertFalse(IsAllowedBaseUrl('http://localhost.evil.de'));
  AssertFalse(IsAllowedBaseUrl('http://localhost:80@evil.de'));
  AssertFalse(IsAllowedBaseUrl('file://c/x'));
end;

procedure TEntryTest.SetUp;
var
  Root: string;
begin
  Root := GetTempFileName;
  ForceDirectories(Root);
  Json := Root + '\msg.json';
  Files := Root + '\msg';
end;

procedure TEntryTest.Queue(Count: Integer);
var
  i: Integer;
  List, Path: string;
  S: TStringList;
begin
  ForceDirectories(Files);
  S := TStringList.Create;
  try
    List := '';
    for i := 1 to Count do
    begin
      Path := Files + '\Maß' + IntToStr(i) + '.pdf';
      S.Text := 'PDF';
      S.SaveToFile(Path);
      if i > 1 then List := List + ',';
      List := List + '{"filename":"Maß' + IntToStr(i) + '.pdf","path":"' + StringReplace(Path, '\', '\\', [rfReplaceAll]) + '","size":1}';
    end;
    S.Text := '{"version":1,"subject":"S","body":"Hallo","attachments":[' + List + ']}';
    S.SaveToFile(Json);
  finally
    S.Free;
  end;
end;

procedure TEntryTest.LoadsSizes;
var
  M: TMail;
begin
  Queue(2);
  M := LoadEntry(Json);
  AssertEquals(2, Length(M.Attach));
  AssertEquals('Maß2.pdf', M.Attach[1].FileName);
  AssertEquals(5, M.Attach[1].Size);
end;

procedure TEntryTest.LoadFailsOnMissingFile;
begin
  Queue(2);
  DeleteFile(Files + '\Maß2.pdf');
  try
    LoadEntry(Json);
    Fail('keine Ausnahme');
  except
    on EBridge do ;
  end;
end;

procedure TEntryTest.DeleteRemovesJsonAndFolder;
begin
  Queue(2);
  DeleteEntry(Json, LoadEntry(Json));
  AssertFalse(FileExists(Json));
  AssertFalse(DirectoryExists(Files));
end;

var
  App: TTestRunner;
begin
  DefaultSystemCodePage := CP_UTF8;
  RegisterTest(TBridgeTest);
  RegisterTest(TEntryTest);
  App := TTestRunner.Create(nil);
  App.Initialize;
  App.Run;
  App.Free;
end.
