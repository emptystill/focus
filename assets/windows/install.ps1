# Instala Focus Guard (se ejecuta como administrador, una sola vez).
# -Source: carpeta que contiene guard.ps1 (dentro de la app).
param([Parameter(Mandatory = $true)][string]$Source)

$ErrorActionPreference = 'Stop'
try {
  $Base = Join-Path $env:ProgramData 'FocusApp'
  $UserDir = Join-Path $Base 'user'
  New-Item -ItemType Directory -Force -Path $Base, $UserDir | Out-Null

  # Permisos: la carpeta principal solo la modifican SYSTEM y Administradores
  # (el guardian se ejecuta como SYSTEM: nadie sin permisos debe poder cambiarlo).
  # Los usuarios solo pueden leerla, y escribir en "user" (ajustes de la app).
  $system = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-18')
  $admins = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')
  $users = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-545')
  $inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
  $none = [System.Security.AccessControl.PropagationFlags]::None
  $allow = [System.Security.AccessControl.AccessControlType]::Allow

  $acl = New-Object System.Security.AccessControl.DirectorySecurity
  $acl.SetAccessRuleProtection($true, $false)
  $acl.SetOwner($admins)
  $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($system, 'FullControl', $inherit, $none, $allow)))
  $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($admins, 'FullControl', $inherit, $none, $allow)))
  $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($users, 'ReadAndExecute', $inherit, $none, $allow)))
  Set-Acl -LiteralPath $Base -AclObject $acl

  # Cualquier archivo previo pasa a heredar los permisos nuevos (y deja de tener
  # permisos propios que alguien sin privilegios pudiera haber puesto).
  Get-ChildItem -LiteralPath $Base -Recurse -Force | ForEach-Object {
    & icacls.exe $_.FullName /reset /C /Q | Out-Null
  }

  # DESPUES del /reset (antes, el /reset borraba este permiso y la app no podia
  # escribir sus ajustes): los usuarios pueden modificar la carpeta "user".
  & icacls.exe $UserDir /grant '*S-1-5-32-545:(OI)(CI)M' /Q | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "icacls user: $LASTEXITCODE" }
  Get-ChildItem -LiteralPath $UserDir -Force | ForEach-Object {
    & icacls.exe $_.FullName /reset /C /Q | Out-Null
  }

  $guardDest = Join-Path $Base 'guard.ps1'
  if (Test-Path -LiteralPath $guardDest) { Remove-Item -LiteralPath $guardDest -Force }
  Copy-Item -LiteralPath (Join-Path $Source 'guard.ps1') -Destination $guardDest -Force

  # La app pide encender la proteccion.
  $settingsPath = Join-Path $UserDir 'settings.json'
  $settings = $null
  if (Test-Path -LiteralPath $settingsPath) {
    try { $settings = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json } catch { $settings = $null }
  }
  if ($null -eq $settings) { $settings = [pscustomobject]@{} }
  $settings | Add-Member -NotePropertyName enabled -NotePropertyValue $true -Force
  [System.IO.File]::WriteAllText($settingsPath, ($settings | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))

  # Tarea del sistema: al arrancar y cada minuto, como SYSTEM.
  $guard = Join-Path $Base 'guard.ps1'
  $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$guard`""
  $atStartup = New-ScheduledTaskTrigger -AtStartup
  $everyMinute = New-ScheduledTaskTrigger -Once -At (Get-Date).AddSeconds(30) -RepetitionInterval (New-TimeSpan -Minutes 1)
  $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
  $taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
  Register-ScheduledTask -TaskName 'Focus Guard' -TaskPath '\Focus\' -Action $action `
    -Trigger @($atStartup, $everyMinute) -Principal $principal -Settings $taskSettings `
    -Description 'Mantiene la proteccion de Focus (DNS filtrado y reglas de navegadores).' -Force | Out-Null

  # Primera ejecucion ahora mismo, para que la proteccion quede activa al instante.
  & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $guard
  exit 0
} catch {
  try {
    $msg = "$(Get-Date -Format o) $_"
    Add-Content -LiteralPath (Join-Path $env:TEMP 'focus-install-error.txt') -Value $msg
  } catch {}
  exit 1
}
