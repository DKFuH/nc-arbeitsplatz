; Installer für alle Benutzer. Bauen: installer\bauen.ps1
#define Name "Nextcloud-Fenster"
#define Version "0.1.0"
#define Exe "NextcloudFenster.exe"

[Setup]
AppId={{7B1E4C52-9A0D-4F2B-9E8E-2C5B7D1A6F43}
AppName={#Name}
AppVersion={#Version}
AppPublisher=Klas Küchen
DefaultDirName={autopf}\{#Name}
DefaultGroupName={#Name}
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=NextcloudFenster-Setup-{#Version}
SetupIconFile=..\NextcloudFenster.ico
UninstallDisplayIcon={app}\{#Exe}
CloseApplications=yes
WizardStyle=modern

[Languages]
Name: "de"; MessagesFile: "compiler:Languages\German.isl"

[Tasks]
Name: "mail"; Description: "Als Windows-Mailprogramm eintragen (""Senden"" öffnet Nextcloud Mail)"
Name: "autostart"; Description: "Mit Windows starten (nötig, damit ""Senden"" sofort öffnet)"

[Files]
Source: "..\bin\{#Exe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\bin\WebView2Loader.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\vendor\go-mapi\AMD64\go-mapi.dll"; DestDir: "{app}\mapi\AMD64"; Flags: ignoreversion restartreplace uninsrestartdelete
Source: "..\vendor\go-mapi\x86\go-mapi.dll"; DestDir: "{app}\mapi\x86"; Flags: ignoreversion restartreplace uninsrestartdelete
Source: "..\vendor\go-mapi\LICENSE.txt"; DestDir: "{app}\mapi"
Source: "mailclient.ps1"; DestDir: "{tmp}"; Flags: deleteafterinstall; Tasks: mail
Source: "LIZENZEN.txt"; DestDir: "{app}"

[Icons]
Name: "{group}\NC Arbeitsplatz"; Filename: "{app}\{#Exe}"
Name: "{group}\NC Mail"; Filename: "{app}\{#Exe}"; Parameters: "Mail"
Name: "{group}\NC Kalender"; Filename: "{app}\{#Exe}"; Parameters: "Kalender"
Name: "{group}\NC Deck"; Filename: "{app}\{#Exe}"; Parameters: "Deck"
Name: "{group}\NC Tasks"; Filename: "{app}\{#Exe}"; Parameters: "Tasks"

[Registry]
Root: HKLM; Subkey: "SOFTWARE\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "NextcloudFenster"; ValueData: """{app}\{#Exe}"""; Flags: uninsdeletevalue; Tasks: autostart
Root: HKLM; Subkey: "SOFTWARE\Clients\Mail\{#Name}"; ValueType: string; ValueData: "{#Name}"; Flags: uninsdeletekey; Tasks: mail
; %PROCESSOR_ARCHITECTURE% löst Windows je nach 32- oder 64-Bit-Programm auf.
Root: HKLM; Subkey: "SOFTWARE\Clients\Mail\{#Name}"; ValueType: expandsz; ValueName: "DLLPath"; ValueData: "{app}\mapi\%PROCESSOR_ARCHITECTURE%\go-mapi.dll"; Tasks: mail

[Run]
; Ein Mailprogramm im Benutzerprofil (z. B. Betterbird) geht dem für alle vor, deshalb auch dort umstellen.
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{tmp}\mailclient.ps1"""; Flags: runasoriginaluser runhidden; Tasks: mail
Filename: "{app}\{#Exe}"; Description: "{#Name} starten"; Flags: postinstall nowait skipifsilent runasoriginaluser

[Code]
const
  Mail = 'Software\Clients\Mail';
  Merker = 'Software\NextcloudFenster';

procedure CurStepChanged(CurStep: TSetupStep);
var
  Vorher: String;
begin
  // Vor dem Überschreiben das bisherige Mailprogramm aller Benutzer merken.
  if (CurStep = ssInstall) and WizardIsTaskSelected('mail') then
    if RegQueryStringValue(HKLM, Mail, '', Vorher) and (Vorher <> '') and (Vorher <> '{#Name}') then
      RegWriteStringValue(HKLM, Merker, 'PreviousMailClient', Vorher);
  if (CurStep = ssPostInstall) and WizardIsTaskSelected('mail') then
    RegWriteStringValue(HKLM, Mail, '', '{#Name}');
end;

procedure Zuruecksetzen(Wurzel: Integer);
var
  Jetzt, Vorher: String;
begin
  if not RegQueryStringValue(Wurzel, Mail, '', Jetzt) or (Jetzt <> '{#Name}') then exit;
  if RegQueryStringValue(Wurzel, Merker, 'PreviousMailClient', Vorher) then
    RegWriteStringValue(Wurzel, Mail, '', Vorher)
  else
    RegDeleteValue(Wurzel, Mail, '');
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep <> usUninstall then exit;
  Zuruecksetzen(HKLM);
  Zuruecksetzen(HKCU);
  RegDeleteKeyIncludingSubkeys(HKLM, Merker);
  RegDeleteKeyIncludingSubkeys(HKCU, Merker);
end;
