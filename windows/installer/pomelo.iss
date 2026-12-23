; Pomelo Windows Setup Installer Script (Inno Setup 6)

#ifndef MyAppVersion
  #define MyAppVersion "1.1.11"
#endif
#ifndef MyAppTag
  #define MyAppTag "v1.1.11"
#endif
#ifndef BuildDir
  #define BuildDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\dist"
#endif
#ifndef ArchAllowed
  #define ArchAllowed "x64compatible"
#endif
#ifndef ChineseIslPath
  #define ChineseIslPath "ChineseSimplified.isl"
#endif

[Setup]
AppId={{7F4D8C6B-2E91-4B3A-9C5D-8A1E3F6B4D20}
AppName=Pomelo
AppVersion={#MyAppVersion}
AppVerName=Pomelo {#MyAppVersion}
AppPublisher=Pomelo
AppPublisherURL=https://github.com/ivan0525/Pomelo
AppSupportURL=https://github.com/ivan0525/Pomelo/issues
AppUpdatesURL=https://github.com/ivan0525/Pomelo/releases
DefaultDirName={autopf}\Pomelo
DefaultGroupName=Pomelo
AllowNoIcons=yes
LicenseFile=..\..\LICENSE
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog commandline
ArchitecturesAllowed={#ArchAllowed}
ArchitecturesInstallIn64BitMode={#ArchAllowed}
OutputDir={#OutputDir}
OutputBaseFilename=Pomelo-{#MyAppTag}-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\pomelo.exe
UninstallDisplayName=Pomelo
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
DisableWelcomePage=no
DisableDirPage=no
DisableReadyPage=no
DisableProgramGroupPage=auto
ShowLanguageDialog=auto
UsePreviousAppDir=yes
UsePreviousGroup=yes
UsePreviousTasks=yes
CloseApplications=yes
CloseApplicationsFilter=*.exe,*.dll
RestartApplications=no
VersionInfoVersion={#MyAppVersion}.0
VersionInfoProductName=Pomelo
VersionInfoCompany=Pomelo
VersionInfoDescription=Pomelo Setup

[Languages]
Name: "chinesesimplified"; MessagesFile: "{#ChineseIslPath}"
Name: "english"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
english.AdditionalIcons=Additional shortcuts & options:
chinesesimplified.AdditionalIcons=附加快捷方式与选项：
english.CreateDesktopIcon=Create a &desktop shortcut
chinesesimplified.CreateDesktopIcon=创建桌面快捷方式(&D)
english.LaunchAtStartup=Launch Pomelo automatically when Windows starts (minimized to tray)
chinesesimplified.LaunchAtStartup=开机自动启动 Pomelo（最小化到系统托盘）
english.LaunchProgram=Launch %1
chinesesimplified.LaunchProgram=立即运行 %1
english.UninstallProgram=Uninstall %1
chinesesimplified.UninstallProgram=卸载 %1
english.RemoveUserDataPrompt=Do you also want to remove saved profiles, subscriptions, and settings?
chinesesimplified.RemoveUserDataPrompt=是否同时删除已保存的订阅配置和应用设置？

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "startup"; Description: "{cm:LaunchAtStartup}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#BuildDir}\pomelo.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#BuildDir}\pomelo-core.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#BuildDir}\wintun.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#BuildDir}\*.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#BuildDir}\data\*"; DestDir: "{app}\data"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Pomelo\Pomelo"; Filename: "{app}\pomelo.exe"
Name: "{autoprograms}\Pomelo\{cm:UninstallProgram,Pomelo}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Pomelo"; Filename: "{app}\pomelo.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Pomelo"; ValueData: """{app}\pomelo.exe"" --minimized"; Flags: uninsdeletevalue; Tasks: startup
Root: HKCU; Subkey: "Software\Classes\clash"; ValueType: string; ValueName: ""; ValueData: "URL:clash Protocol"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\clash"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\clash\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\pomelo.exe"",0"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\clash\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\pomelo.exe"" ""%1"""; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\mihomo"; ValueType: string; ValueName: ""; ValueData: "URL:mihomo Protocol"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\mihomo"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\mihomo\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\pomelo.exe"",0"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\mihomo\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\pomelo.exe"" ""%1"""; Flags: uninsdeletekey

[Run]
Filename: "{app}\pomelo.exe"; Description: "{cm:LaunchProgram,Pomelo}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\pomelo.exe"; Flags: nowait runasoriginaluser skipifnotsilent

[Code]
function RegisterWindowMessage(lpString: string): UINT;
  external 'RegisterWindowMessageW@user32.dll stdcall';

procedure CloseRunningPomelo();
var
  Hwnd: HWND;
  Msg: UINT;
  Retries: Integer;
  ResultCode: Integer;
begin
  Hwnd := FindWindowByWindowName('Pomelo');
  if Hwnd <> 0 then
  begin
    Msg := RegisterWindowMessage('PomeloGracefulQuit');
    if Msg <> 0 then
      PostMessage(Hwnd, Msg, 0, 0);
  end;

  Retries := 0;
  while CheckForMutexes('Local\PomeloDesktopSingleInstance') and (Retries < 25) do
  begin
    Sleep(200);
    Retries := Retries + 1;
  end;

  if CheckForMutexes('Local\PomeloDesktopSingleInstance') then
  begin
    Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM pomelo-core.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
    Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM pomelo.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
    Sleep(300);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  CloseRunningPomelo();
  Result := '';
end;

function InitializeUninstall(): Boolean;
begin
  CloseRunningPomelo();
  Result := True;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
  begin
    RegDeleteValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'Pomelo');
  end
  else if (CurUninstallStep = usPostUninstall) and (not UninstallSilent) then
  begin
    if MsgBox(ExpandConstant('{cm:RemoveUserDataPrompt}'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
    begin
      DelTree(ExpandConstant('{userappdata}\Pomelo\pomelo'), True, True, True);
      RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Pomelo');
    end;
  end;
end;
