; Installeur Windows 11 x64 — WHITE-TEK DiVisit (Inno Setup 6)
; Compilé par scripts\build_windows.ps1 :  ISCC /DBundleDir=... /DOutDir=... divisit.iss
#ifndef BundleDir
  #define BundleDir "..\..\app\build\windows\x64\runner\Release"
#endif
#ifndef OutDir
  #define OutDir "..\..\dist"
#endif
#define AppVersion "1.0.0"

[Setup]
AppId={{6C1E7C4B-2F0A-4E3B-9B47-0D1A5E9F7C21}
AppName=WHITE-TEK DiVisit
AppVersion={#AppVersion}
AppPublisher=WHITE-TEK Engineering & Consulting
DefaultDirName={autopf}\WHITE-TEK DiVisit
DefaultGroupName=WHITE-TEK DiVisit
OutputDir={#OutDir}
OutputBaseFilename=WHITE-TEK-DiVisit-{#AppVersion}-setup-x64
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.22000
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequiredOverridesAllowed=dialog
UninstallDisplayIcon={app}\divisit.exe
; Les données (base, photos, sauvegardes) sont dans %APPDATA%\WHITE-TEK Engineering & Consulting\WHITE-TEK DiVisit :
; elles ne sont PAS supprimées à la désinstallation.

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "firewall"; Description: "Autoriser la synchronisation sur le réseau local (pare-feu Windows, port 47820, profil Privé uniquement)"; GroupDescription: "Synchronisation"

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\WHITE-TEK DiVisit"; Filename: "{app}\divisit.exe"
Name: "{autodesktop}\WHITE-TEK DiVisit"; Filename: "{app}\divisit.exe"; Tasks: desktopicon

[Run]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""WHITE-TEK DiVisit (LAN)"" dir=in action=allow protocol=TCP localport=47820 profile=private program=""{app}\divisit.exe"""; Flags: runhidden; Tasks: firewall
Filename: "{app}\divisit.exe"; Description: "{cm:LaunchProgram,WHITE-TEK DiVisit}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""WHITE-TEK DiVisit (LAN)"""; Flags: runhidden; RunOnceId: "fwdel"
