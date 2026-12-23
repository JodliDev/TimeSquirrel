; Inno Setup script for the TimeSquirrel Windows installer.
; Compiled by build-windows-exe.ps1, which passes these defines:
;   AppVersion      display version, e.g. 1.0.0+1
;   NumericVersion  four-part numeric version for the file properties, e.g. 1.0.0.1
;   SourceDir       Flutter release folder (TimeSquirrel.exe, *.dll, data\)
;   IconFile        .ico used for the installer
;   OutputDir       where the setup .exe is written
;   OutputName      setup file name without .exe

#define AppName "TimeSquirrel"
#define AppExeName "TimeSquirrel.exe"
#define AppPublisher "JodliDev"
#define AppURL "https://timesquirrel.app"

[Setup]
; Never change AppId: Windows uses it to recognise updates of an installed version.
AppId={{5E43FBC1-6C37-4990-A345-F9D8AC4F5005}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}/issues
AppUpdatesURL={#AppURL}/releases
VersionInfoVersion={#NumericVersion}
VersionInfoProductName={#AppName}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\{#AppExeName}
UninstallDisplayName={#AppName}
SetupIconFile={#IconFile}
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; Installs per user without admin rights; the user can choose an install for all users.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
; Close a running TimeSquirrel (it may sit in the tray) before files are replaced.
CloseApplications=force
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "german"; MessagesFile: "compiler:Languages\German.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
