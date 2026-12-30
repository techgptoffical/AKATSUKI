; Installer for one Windows user, without administrator rights. Built by tools/build.sh: ISCC /DV=<version> /DFROM=<folder> /DTO=<folder> akatsuki.iss
#ifndef V
  #define V "0.0.0"
#endif
[Setup]
AppId={{6B0B6C2E-6E0B-4E0C-9F57-0A6A4B5C2D11}
AppName=AKATSUKI
AppVersion={#V}
AppVerName=AKATSUKI {#V}
AppPublisher=TECH GPT
AppPublisherURL=https://github.com/techgptoffical/AKATSUKI
AppSupportURL=https://github.com/techgptoffical/AKATSUKI/issues
AppUpdatesURL=https://github.com/techgptoffical/AKATSUKI/releases/latest
VersionInfoVersion={#V}.0
DefaultDirName={autopf}\AKATSUKI
DefaultGroupName=AKATSUKI
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.18362
LicenseFile=..\LICENSE
OutputDir={#TO}
OutputBaseFilename=AKATSUKI-Setup-{#V}
SetupIconFile=..\game\icon.ico
UninstallDisplayIcon={app}\AKATSUKI.exe
UninstallDisplayName=AKATSUKI
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#FROM}\AKATSUKI.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#FROM}\AKATSUKI.pck"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#FROM}\AkatsukiHelper.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#FROM}\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#FROM}\CHARACTERS.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#FROM}\THIRD_PARTY.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\AKATSUKI"; Filename: "{app}\AKATSUKI.exe"
Name: "{autodesktop}\AKATSUKI"; Filename: "{app}\AKATSUKI.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\AKATSUKI.exe"; Description: "{cm:LaunchProgram,AKATSUKI}"; Flags: nowait postinstall skipifsilent

[Code]
// Conversations, missions and encrypted keys stay unless the user says otherwise. A silent uninstall always keeps them.
procedure CurUninstallStepChanged(Step: TUninstallStep);
var D: String;
begin
  D := ExpandConstant('{userappdata}\Godot\app_userdata\AKATSUKI');
  if (Step = usPostUninstall) and (not UninstallSilent) and DirExists(D) then
    if MsgBox('Delete your conversations, missions, settings and saved keys as well?' + #13#10 + 'This cannot be undone. Choose No to keep them.', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
      DelTree(D, True, True, True);
end;
