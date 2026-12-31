#define MyAppName "ZERYNX VPN CLIENT"
#define MyAppVersion "1.1.0"
#define MyAppExeName "zvc.exe"

[Setup]
AppId={{D9C4B8E7-7B31-4D2E-9A70-8B7D4E4B1A11}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher=ZERYNX
DefaultDirName={autopf}\ZERYNX VPN CLIENT
DefaultGroupName=ZERYNX VPN CLIENT
OutputDir=..\..\dist
OutputBaseFilename=ZERYNX-VPN-CLIENT-Setup-{#MyAppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
UninstallDisplayIcon={app}\{#MyAppExeName}
SetupLogging=yes
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"; Flags: unchecked

[Files]
Source: "..\..\apps\zvc_flutter\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion

[Icons]
Name: "{group}\ZERYNX VPN CLIENT"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\ZERYNX VPN CLIENT"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch ZERYNX VPN CLIENT"; Flags: postinstall nowait skipifsilent
