; SPDX-License-Identifier: GPL-3.0-or-later
;
; The Windows installer for RbBioLab AI. It installs the staged folder built by
; build.ps1 — application, interpreter, GUI libraries and licences — and adds
; shortcuts. It installs per-user by default, so it needs no administrator and
; touches nothing outside the user's own profile unless they ask for it.
;
; Built by build.ps1; by hand:
;   ISCC.exe /DAppVersion=1.0.1 /DStageDir=C:\path\to\RbBioLabAI-1.0.1-win64 installer.iss

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef StageDir
  #error StageDir must be defined: the staged folder to install
#endif

[Setup]
AppId={{9E2C0E3A-6B1D-4F58-9F3C-7F0B5D9C1A21}
AppName=RbBioLab AI
AppVersion={#AppVersion}
AppPublisher=RbBioLab AI contributors
AppCopyright=GPL-3.0-or-later; documentation CC BY-SA 4.0
DefaultDirName={autopf}\RbBioLab AI
DefaultGroupName=RbBioLab AI
DisableProgramGroupPage=yes
LicenseFile={#StageDir}\licenses\LICENSE
OutputBaseFilename=RbBioLabAI-{#AppVersion}-x64-setup
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
WizardStyle=modern
UninstallDisplayName=RbBioLab AI {#AppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "polish"; MessagesFile: "compiler:Languages\Polish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; The whole staged tree, interpreter included: the machine this runs on is not
; expected to have Ruby, the GUI gems or GTK4.
Source: "{#StageDir}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{group}\RbBioLab AI"; Filename: "{app}\rbbiolab-gui.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\ruby\bin\rubyw.exe"
Name: "{group}\RbBioLab AI (command line)"; Filename: "{app}\rbbiolab.cmd"; WorkingDir: "{app}"
Name: "{group}\Licences and third-party notices"; Filename: "{app}\licenses"
Name: "{autodesktop}\RbBioLab AI"; Filename: "{app}\rbbiolab-gui.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\ruby\bin\rubyw.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\rbbiolab-gui.cmd"; Description: "Start RbBioLab AI"; Flags: nowait postinstall skipifsilent shellexec

[Messages]
; Research use only: the first thing the installer says, because it is the
; first thing a user of this software has to know.
WelcomeLabel2=RbBioLab AI designs genome edits in silico.%n%nRESEARCH USE ONLY. Nothing it produces has been validated or approved for use in humans, it is not medical advice, and it calculates no dose for a person.%n%nThis installs version {#AppVersion}, with its own Ruby interpreter and GTK4 libraries, so nothing else has to be installed first.
