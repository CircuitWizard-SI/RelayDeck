[Setup]
AppId={{3DF1243D-B4AF-499D-A0AF-C8A82EFA6F59}
AppName=RelayDeck
AppVersion=0.1.0
AppPublisher=CircuitWizard-SI
AppPublisherURL=https://github.com/CircuitWizard-SI/RelayDeck
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DefaultDirName={autopf}\RelayDeck
DefaultGroupName=RelayDeck
UninstallDisplayIcon={app}\RelayDeck.exe
OutputDir=..\out
OutputBaseFilename=RelayDeck-Windows-Setup-x64
SetupIconFile=runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "*.pdb,*.lib,*.exp"
Source: "..\LICENSE.md"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\RelayDeck"; Filename: "{app}\RelayDeck.exe"

[Run]
Filename: "{app}\RelayDeck.exe"; Description: "{cm:LaunchProgram,RelayDeck}"; Flags: nowait postinstall skipifsilent runasoriginaluser
