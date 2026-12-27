; Makes BrainFriedSetup.exe with Inno Setup. CI runs it: ISCC /DVersion=1.2.3 Windows\Setup.iss
;
; Installs for one person, so Windows never asks for an administrator.

[Setup]
AppId={{6E0B1F0C-7C1D-4B53-9C1A-1D0E5C6B8E47}
AppName=Brain Fried
AppVersion={#Version}
AppVerName=Brain Fried
AppPublisher=Intellogic
AppPublisherURL=https://github.com/miyurusagarage/brain-fried
AppSupportURL=https://github.com/miyurusagarage/brain-fried/issues
VersionInfoVersion={#Version}
PrivilegesRequired=lowest
; The first Windows that comes with .NET Framework 4.8.
MinVersion=10.0.18362
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DefaultDirName={autopf}\Brain Fried
; Nothing to choose: one screen that says what it is, and one that says it is done.
DisableWelcomePage=no
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
WizardStyle=modern dynamic
WizardImageFile=setup.png
WizardSmallImageFile=..\App\icon.png
SetupIconFile=icon.ico
UninstallDisplayIcon={app}\BrainFried.exe
OutputDir=bin
OutputBaseFilename=BrainFriedSetup
Compression=lzma2/max
SolidCompression=yes

[Messages]
WelcomeLabel1=This is your brain
WelcomeLabel2=It’s an egg, and it sits by the clock.%n%nJuggle too many things, and it fries.
FinishedHeadingLabel=Your brain is in the pan
FinishedLabel=Look for it by the clock.
FinishedLabelNoIcons=Look for it by the clock.
ClickFinish=
ClickNext=
ButtonNext=&Install

[Files]
Source: "bin\Release\net48\BrainFried.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Brain Fried"; Filename: "{app}\BrainFried.exe"

[Run]
Filename: "{app}\BrainFried.exe"; Description: "Open Brain Fried"; Flags: nowait postinstall skipifsilent

; The app writes these itself. They leave with it, and so does the shared egg's password.
[Registry]
Root: HKCU; Subkey: "Software\Brain Fried"; Flags: dontcreatekey uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\brainfried"; Flags: dontcreatekey uninsdeletekey

[Code]
function IsRunning: Boolean;
begin
  Result := FindWindowByWindowName('Brain Fried ear') <> 0;
end;

{ Nobody can replace or remove an app that is open, so ask the egg to leave. }
procedure StopEgg;
var
  Egg: String;
  Code, Tries: Integer;
begin
  Egg := ExpandConstant('{app}\BrainFried.exe');
  if IsRunning and FileExists(Egg) then
  begin
    Exec(Egg, 'quit', '', SW_SHOWNORMAL, ewWaitUntilTerminated, Code);
    for Tries := 1 to 30 do
      if IsRunning then Sleep(100);
  end;
  { Version 1.1.0 doesn't know that word. }
  if IsRunning then
    Exec(ExpandConstant('{sys}\taskkill.exe'), '/f /im BrainFried.exe', '', SW_HIDE, ewWaitUntilTerminated, Code);
  Sleep(300);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  StopEgg;
  Result := '';
end;

procedure CurUninstallStepChanged(Step: TUninstallStep);
begin
  if Step = usUninstall then StopEgg;
end;
