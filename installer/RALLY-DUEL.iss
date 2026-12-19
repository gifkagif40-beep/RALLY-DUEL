[Setup]
AppId={{A7B3D2F1-6C84-4D9A-9E31-7B2C5F8A1046}
AppName=RALLY DUEL
AppVersion=0.1.0
AppPublisher=RALLY DUEL
DefaultDirName={autopf}\RALLY DUEL
DefaultGroupName=RALLY DUEL
DisableProgramGroupPage=yes
OutputDir=output
OutputBaseFilename=RALLY-DUEL-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
UninstallDisplayIcon={app}\RALLY-DUEL.exe

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: checkedonce

[Files]
Source: "..\payload\RALLY-DUEL.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\payload\RALLY-DUEL.pck"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\RALLY DUEL"; Filename: "{app}\RALLY-DUEL.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\RALLY DUEL"; Filename: "{app}\RALLY-DUEL.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\RALLY-DUEL.exe"; Description: "Launch RALLY DUEL"; Flags: postinstall nowait skipifsilent
