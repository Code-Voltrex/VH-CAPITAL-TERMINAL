; Instalador de Windows de VH Capital Terminal (Inno Setup). Lo compila GitHub en cada versión.
#ifndef Version
  #define Version "2.0.0"
#endif
[Setup]
AppId={{7E3C2B6A-5F1D-4C8E-9A2B-VHCAPITAL0001}
AppName=VH Capital
AppVersion={#Version}
AppPublisher=VH Capital · Víctor Henríquez
DefaultDirName={localappdata}\VH Capital
DefaultGroupName=VH Capital
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
OutputDir=..
OutputBaseFilename=VH-Capital-Instalador-Windows-{#Version}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\VHCapital.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "escritorio"; Description: "Crear ícono en el Escritorio"; Flags: checkedonce

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\VH Capital"; Filename: "{app}\VHCapital.exe"
Name: "{userdesktop}\VH Capital"; Filename: "{app}\VHCapital.exe"; Tasks: escritorio

[Run]
Filename: "{app}\VHCapital.exe"; Description: "Abrir VH Capital"; Flags: nowait postinstall skipifsilent
