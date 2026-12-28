; Instalador do Celacanto Relatorios.
; Compile com o Inno Setup Compiler (ISCC.exe) depois de executar flutter build windows --release.
#define AppName "Celacanto Relatorios"
; scripts/publicar_windows.ps1 passa a versão do pubspec.yaml (/DAppVersion=...).
#ifndef AppVersion
  #define AppVersion "1.3.3"
#endif
#define AppPublisher "Celacanto"
#define AppExeName "celacantoapp.exe"

[Setup]
AppId={{B9E0B2E8-2C40-4A90-9D77-CEB0B7D9A001}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
; Instala na pasta do usuário (%LOCALAPPDATA%\Programs), sem pedir administrador: a atualização
; automática roda sem a janela de permissão do Windows.
DefaultDirName={userpf}\Celacanto Relatorios
DefaultGroupName={#AppName}
OutputDir=..\..\build\windows\installer
OutputBaseFilename=CelacantoRelatorios-Setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\{#AppExeName}
WizardStyle=modern
; Atualização automática: o app roda este instalador com /VERYSILENT e fecha; o instalador fecha o
; que ainda estiver aberto e reabre o app no fim.
CloseApplications=yes
RestartApplications=no

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"

[Run]
Filename: "{app}\{#AppExeName}"; Description: "Abrir {#AppName}"; Flags: nowait postinstall skipifsilent runasoriginaluser
Filename: "{app}\{#AppExeName}"; Flags: nowait postinstall skipifnotsilent runasoriginaluser

[Code]
const
  ChaveInstalacaoAntiga = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{B9E0B2E8-2C40-4A90-9D77-CEB0B7D9A001}_is1';

{ Até a 1.3.1 o app era instalado para todos os usuários em Program Files (com administrador). }
function DesinstaladorAntigo(): String;
begin
  Result := '';
  if not RegQueryStringValue(HKLM64, ChaveInstalacaoAntiga, 'UninstallString', Result) then
    RegQueryStringValue(HKLM32, ChaveInstalacaoAntiga, 'UninstallString', Result);
  Result := RemoveQuotes(Result);
end;

{ Na primeira instalação por usuário, remove a versão antiga para não ficar com dois atalhos/instalações.
  Pede a permissão do Windows uma última vez; se recusada, segue a instalação nova assim mesmo.
  Os dados do app não são apagados: o banco é copiado para a pasta do usuário na primeira abertura. }
procedure CurStepChanged(CurStep: TSetupStep);
var
  Desinstalador: String;
  Codigo: Integer;
begin
  if (CurStep <> ssInstall) or WizardSilent() then Exit;
  Desinstalador := DesinstaladorAntigo();
  if (Desinstalador = '') or not FileExists(Desinstalador) then Exit;
  MsgBox('Encontramos a versão antiga do {#AppName}, instalada para todos os usuários.' + #13#10 +
    'Ela será removida agora (o Windows vai pedir permissão uma última vez). Seus dados são mantidos.' + #13#10#13#10 +
    'A partir desta versão o app se atualiza sozinho, sem pedir permissão de administrador.', mbInformation, MB_OK);
  if not ShellExec('runas', Desinstalador, '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART', '', SW_SHOW,
    ewWaitUntilTerminated, Codigo) then
    Log('Versão antiga não removida: ' + SysErrorMessage(Codigo));
end;
