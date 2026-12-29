; Instalador de Focus para Windows (Inno Setup 7).
; Compilar:  C:\src\InnoSetup\ISCC.exe installer\focus.iss
; Antes:     flutter build windows --release
; Resultado: dist\Focus-Setup-<versión>.exe

#define AppName "Focus"
#define AppVersion "0.12.0"
#define AppExe "focus_app.exe"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{8C1E5B7A-3F2D-4A6B-9E0C-5D7F1A2B3C4D}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppName}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; Archivos de programa: solo un administrador puede modificar la app,
; así Focus Guard copia sus scripts desde un lugar seguro.
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=Focus-Setup-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; Sin AppMutex: en modo silencioso cancelaba la actualización si Focus seguía abierto.
; Ver InitializeSetup: espera a que Focus se cierre.
CloseApplications=yes

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "Crear un acceso directo en el escritorio"; GroupDescription: "Accesos directos:"; Flags: unchecked

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
; Sincronizar con los teléfonos por Wi-Fi: permite conexiones a Focus solo desde la red local.
Filename: "netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Focus (sincronizar)"""; Flags: runhidden waituntilterminated
Filename: "netsh.exe"; Parameters: "advfirewall firewall add rule name=""Focus (sincronizar)"" dir=in action=allow program=""{app}\{#AppExe}"" remoteip=localsubnet profile=any enable=yes"; Flags: runhidden waituntilterminated
Filename: "{app}\{#AppExe}"; Description: "Abrir Focus"; Flags: nowait postinstall skipifsilent runasoriginaluser
; Actualización desde la app (instalación silenciosa): vuelve a abrir Focus al terminar.
Filename: "{app}\{#AppExe}"; Flags: nowait runasoriginaluser; Check: WizardSilent

[UninstallRun]
; Quita Focus Guard (solo llega aquí con la protección apagada; ver InitializeUninstall).
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\data\flutter_assets\assets\windows\uninstall.ps1"""; Flags: runhidden waituntilterminated; RunOnceId: "RemoveGuard"
; Quita la regla del cortafuegos de la sincronización.
Filename: "netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Focus (sincronizar)"""; Flags: runhidden waituntilterminated; RunOnceId: "RemoveSyncFirewall"
; Quita el inicio automático con Windows.
Filename: "reg.exe"; Parameters: "delete HKCU\Software\Microsoft\Windows\CurrentVersion\Run /v Focus /f"; Flags: runhidden waituntilterminated; RunOnceId: "RemoveAutostart"

[Code]
// Con la protección activa no se puede desinstalar: sería una forma de
// saltarse la espera de 45 minutos.
function ProtectionActive(): Boolean;
var
  Raw: AnsiString;
  Text: String;
begin
  Result := False;
  if LoadStringFromFile(ExpandConstant('{commonappdata}\FocusApp\state.json'), Raw) then
  begin
    Text := String(Raw);
    StringChangeEx(Text, ' ', '', True);
    StringChangeEx(Text, #13, '', True);
    StringChangeEx(Text, #10, '', True);
    StringChangeEx(Text, #9, '', True);
    Result := Pos('"active":true', Text) > 0;
  end;
end;

// Sesión de concentración estricta en curso (state.json tiene "focus":{...}).
function StrictFocusActive(): Boolean;
var
  Raw: AnsiString;
  Text: String;
begin
  Result := False;
  if LoadStringFromFile(ExpandConstant('{commonappdata}\FocusApp\state.json'), Raw) then
  begin
    Text := String(Raw);
    StringChangeEx(Text, ' ', '', True);
    StringChangeEx(Text, #13, '', True);
    StringChangeEx(Text, #10, '', True);
    StringChangeEx(Text, #9, '', True);
    Result := Pos('"focus":{', Text) > 0;
  end;
end;

const
  FocusMutex = 'FocusApp.SingleInstance';

// Actualización desde la app (silenciosa): Focus se cierra justo después de abrir
// el instalador, así que se espera hasta 20 s a que termine. Instalación normal:
// se pide cerrar Focus, como hacía AppMutex.
function InitializeSetup(): Boolean;
var
  I: Integer;
begin
  Result := True;
  if WizardSilent() then
  begin
    I := 0;
    while CheckForMutexes(FocusMutex) and (I < 80) do
    begin
      Sleep(250);
      I := I + 1;
    end;
    Log(Format('Esperé %d ms a que Focus se cerrara', [I * 250]));
  end
  else
  begin
    while CheckForMutexes(FocusMutex) do
    begin
      if MsgBox('Focus está abierto. Ciérralo (clic derecho en su icono junto al reloj › Salir) y pulsa Aceptar.',
        mbError, MB_OKCANCEL) <> IDOK then
      begin
        Result := False;
        exit;
      end;
    end;
  end;
end;

function InitializeUninstall(): Boolean;
begin
  Result := True;
  if CheckForMutexes(FocusMutex) then
  begin
    MsgBox('Focus está abierto. Ciérralo (clic derecho en su icono junto al reloj › Salir) y vuelve a intentarlo.',
      mbError, MB_OK);
    Result := False;
    exit;
  end;
  if StrictFocusActive() then
  begin
    MsgBox('Tienes una sesión de concentración estricta en curso.' + #13#10 + #13#10 +
      'Podrás desinstalar Focus cuando termine.', mbError, MB_OK);
    Result := False;
    exit;
  end;
  if ProtectionActive() then
  begin
    MsgBox('La protección de Focus está activa.' + #13#10 + #13#10 +
      'Para desinstalar Focus, primero desactívala desde la app ' +
      '(Protección › Desactivar, con la espera de 45 minutos).',
      mbError, MB_OK);
    Result := False;
  end;
end;
