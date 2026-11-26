; Instalacja per użytkownik i opcjonalny autostart przez standardowy skrót Windows.
#ifndef AppVersion
  #error AppVersion musi zawierać numer wersji wydania.
#endif
#ifndef BundleDir
  #error BundleDir musi wskazywać katalog standalone utworzony przez Nuitkę.
#endif

#define SolisAppId "pl.solis.desktop"
#define Publisher "Leon Raczyński"

[Setup]
AppId={#SolisAppId}
AppName=Solis
AppVerName=Solis
AppPublisher={#Publisher}
UninstallDisplayName=Solis
AppVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\Solis
DisableDirPage=no
AppendDefaultDirName=yes
DefaultGroupName=Solis
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
UninstallDisplayIcon={app}\Solis.exe
OutputBaseFilename=Solis-{#AppVersion}-Setup
SetupIconFile=..\..\assets\icons\solis.ico
VersionInfoProductName=Solis
VersionInfoCompany={#Publisher}
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
#ifdef SignBuild
SignTool=SolisRelease
SignedUninstaller=yes
#endif

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "autostart"; Description: "Start Solis in the system tray when I sign in"; Flags: unchecked; Check: IsFirstInstall

[InstallDelete]
; Usuń pliki sześciu opcjonalnych stylów z dotychczasowych instalacji Solis.
Type: filesandordirs; Name: "{app}\PySide6\qml\QtQuick\Controls\FluentWinUI3"
Type: files; Name: "{app}\qt6quickcontrols2fluentwinui3*.dll"
Type: filesandordirs; Name: "{app}\PySide6\qml\QtQuick\Controls\Fusion"
Type: files; Name: "{app}\qt6quickcontrols2fusion*.dll"
Type: filesandordirs; Name: "{app}\PySide6\qml\QtQuick\Controls\Imagine"
Type: files; Name: "{app}\qt6quickcontrols2imagine*.dll"
Type: filesandordirs; Name: "{app}\PySide6\qml\QtQuick\Controls\Material"
Type: files; Name: "{app}\qt6quickcontrols2material*.dll"
Type: filesandordirs; Name: "{app}\PySide6\qml\QtQuick\Controls\Universal"
Type: files; Name: "{app}\qt6quickcontrols2universal*.dll"
Type: filesandordirs; Name: "{app}\PySide6\qml\QtQuick\Controls\Windows"
Type: files; Name: "{app}\qt6quickcontrols2windows*.dll"

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Solis"; Filename: "{app}\Solis.exe"
Name: "{app}\Autostart\Solis"; Filename: "{app}\Solis.exe"; Parameters: "--tray"
Name: "{userstartup}\Solis"; Filename: "{app}\Solis.exe"; Parameters: "--tray"; Check: ShouldCreateAutostart

[UninstallDelete]
Type: files; Name: "{userstartup}\Solis.lnk"

[Run]
Filename: "{app}\Solis.exe"; Description: "Launch Solis"; Flags: nowait postinstall skipifsilent

[Code]
const
  UninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#SolisAppId}_is1';

var
  ExistingInstall: Boolean;
  AutostartWasEnabled: Boolean;

function InitializeSetup: Boolean;
begin
  ExistingInstall := RegKeyExists(HKCU, UninstallKey);
  AutostartWasEnabled := ExistingInstall and FileExists(ExpandConstant('{userstartup}\Solis.lnk'));
  Result := True;
end;

function IsFirstInstall: Boolean;
begin
  Result := not ExistingInstall;
end;

function ShouldCreateAutostart: Boolean;
begin
  if ExistingInstall then
    Result := AutostartWasEnabled
  else
    Result := WizardIsTaskSelected('autostart');
end;
