# Focus Guard (Windows) - se ejecuta como SYSTEM cada minuto y al arrancar.
#
# Mantiene la proteccion mientras este activa:
#   1. DNS filtrado (CleanBrowsing Adult + Cloudflare Family) en todos los adaptadores.
#   2. Reglas de Chrome, Edge, Brave y Firefox: sin "DNS seguro" y busqueda segura.
#      (YouTube NO se restringe: ocultaba comentarios y videos normales.)
#   3. Archivo hosts: servidores DoH y los dominios que el usuario bloquea.
#   4. Firewall: bloquea DNS publicos no filtrados y DNS-over-TLS (puerto 853).
#   5. Apps bloqueadas (siempre o en horario nocturno): las cierra en ~3 s.
#   6. Modo concentracion (lo inicia la persona): bloquea sitios y cierra apps
#      solo mientras dura la sesion. Funciona aunque la proteccion este apagada.
#      Las sesiones estrictas se guardan en state.json y se cumplen hasta su fin
#      (las pausas, de 30 min como maximo, alargan la sesion).
#      En Chrome, Edge y Brave con URLBlocklist; en Firefox con WebsiteFilter.
#      Ademas de los .exe de la lista, cierra los programas de las carpetas de
#      juegos (p. ej. steamapps\common), salvo las excepciones (Wallpaper Engine).
#   7. Repara el permiso de escritura de la carpeta "user" si falta.
#   8. Anota en status.json (tamper) lo que tuvo que reparar porque alguien lo
#      cambio: DNS, reglas de navegadores, firewall o el bloque de Focus en hosts.
#      La app lo avisa con una notificacion.
#
# La app (sin permisos de administrador) solo puede escribir user\settings.json.
# Ese archivo NO es de confianza: la espera de 45 min se mide con el reloj
# propio del guardian (state.json, solo escribible por SYSTEM/Administradores).

# -LibraryOnly: solo carga las funciones (para pruebas), no toca nada.
param([switch]$LibraryOnly)

$ErrorActionPreference = 'Continue'
$Version = 8
$FocusMaxHours = 12
$FocusMaxPauseMinutes = 31   # 30 min de la app + margen
$WaitMinutes = 45
$ConfirmMinutes = 12   # 10 min de la app + margen por la ejecucion cada minuto

$Base = Join-Path $env:ProgramData 'FocusApp'
$SettingsPath = Join-Path $Base 'user\settings.json'
$StatePath = Join-Path $Base 'state.json'
$StatusPath = Join-Path $Base 'status.json'
$Errors = New-Object System.Collections.Generic.List[string]

$Dns4 = @('185.228.168.10', '185.228.169.11', '1.1.1.3', '1.0.0.3')
$Dns6 = @('2a0d:2a00:1::1', '2a0d:2a00:2::1', '2606:4700:4700::1113', '2606:4700:4700::1003')

$DohDomains = @(
  'use-application-dns.net', 'dns.google', 'dns.google.com',
  'cloudflare-dns.com', 'mozilla.cloudflare-dns.com',
  'chrome.cloudflare-dns.com', 'one.one.one.one', '1dot1dot1dot1.cloudflare-dns.com',
  'doh.opendns.com', 'dns.quad9.net', 'dns9.quad9.net', 'dns10.quad9.net',
  'dns11.quad9.net', 'dns.nextdns.io', 'dns.adguard.com',
  'dns.adguard-dns.com', 'unfiltered.adguard-dns.com', 'doh.dns.sb',
  'dns.sb', 'doh.mullvad.net', 'dns.mullvad.net', 'dns.controld.com',
  'freedns.controld.com', 'doh.libredns.gr', 'dns.alidns.com'
)

$UnfilteredDns = @(
  '8.8.8.8', '8.8.4.4', '1.1.1.1', '1.0.0.1', '9.9.9.9', '149.112.112.112',
  '208.67.222.222', '208.67.220.220', '94.140.14.14', '94.140.15.15',
  '45.90.28.0', '45.90.30.0', '76.76.2.0', '76.76.10.0',
  '2001:4860:4860::8888', '2001:4860:4860::8844',
  '2606:4700:4700::1111', '2606:4700:4700::1001', '2620:fe::fe', '2620:fe::9'
)

$FwGroup = 'Focus'
$HostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$HostsBegin = '# >>> Focus (no editar: lo gestiona Focus)'
$HostsEnd = '# <<< Focus'

# ---------------------------------------------------------------- utilidades

function Read-JsonFile($path) {
  try {
    if (Test-Path -LiteralPath $path) {
      $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8
      if ($raw) { return $raw | ConvertFrom-Json }
    }
  } catch { $Errors.Add("leer $path : $_") }
  return $null
}

function Write-JsonFile($path, $obj) {
  try {
    $json = $obj | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText($path, $json, (New-Object System.Text.UTF8Encoding($false)))
  } catch { $Errors.Add("escribir $path : $_") }
}

function Parse-Date($s) {
  if (-not $s) { return $null }
  try {
    return [datetime]::Parse([string]$s, [Globalization.CultureInfo]::InvariantCulture,
      [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
  } catch { return $null }
}

function Get-Prop($obj, $name, $default) {
  if ($null -ne $obj -and $obj.PSObject.Properties.Name -contains $name -and $null -ne $obj.$name) { return $obj.$name }
  return $default
}

# Dominio valido para el hosts: solo letras, numeros, guiones y puntos.
$DomainRegex = '^(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'

# ---------------------------------------------------------------- permisos

# La app (sin privilegios) escribe sus ajustes en "user". Versiones anteriores del
# instalador quitaban ese permiso sin querer: se repara aqui.
function Repair-UserDirAcl {
  try {
    $dir = Split-Path -Parent $SettingsPath
    if (-not (Test-Path -LiteralPath $dir)) { return }
    $users = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-545')
    $modify = [System.Security.AccessControl.FileSystemRights]::Modify
    $acl = Get-Acl -LiteralPath $dir
    $ok = @($acl.Access | Where-Object {
        $_.AccessControlType -eq 'Allow' -and ($_.FileSystemRights -band $modify) -eq $modify -and
        $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]) -eq $users
      }).Count -gt 0
    if ($ok) { return }
    # icacls solo toca la lista de permisos (Set-Acl pide privilegios de auditoria).
    & icacls.exe $dir /grant '*S-1-5-32-545:(OI)(CI)M' /Q | Out-Null
    if ($LASTEXITCODE -ne 0) { $Errors.Add("permisos user: icacls $LASTEXITCODE"); return }
    Get-ChildItem -LiteralPath $dir -Force | ForEach-Object { & icacls.exe $_.FullName /reset /C /Q | Out-Null }
  } catch { $Errors.Add("permisos user: $_") }
}

# ---------------------------------------------------------------- DNS

function Get-TargetAdapters {
  Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' }
}

function Get-StaticDns($adapter) {
  # NameServer en el registro: vacio = DNS automatico (DHCP).
  $guid = $adapter.InterfaceGuid
  $v4 = (Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guid" -Name NameServer -ErrorAction SilentlyContinue).NameServer
  $v6 = (Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters\Interfaces\$guid" -Name NameServer -ErrorAction SilentlyContinue).NameServer
  return @{ v4 = [string]$v4; v6 = [string]$v6 }
}

function Apply-Dns($state) {
  $changed = $false
  foreach ($a in Get-TargetAdapters) {
    try {
      $key = [string]$a.InterfaceGuid
      $saved = Get-Prop $state.savedDns $key $null
      $cur = Get-StaticDns $a
      $want4 = $Dns4 -join ','
      $want6 = $Dns6 -join ','
      if ($cur.v4 -eq $want4 -and $cur.v6 -eq $want6) { continue }
      if ($null -eq $saved) {
        # Guardamos lo que tenia para devolverlo al desactivar.
        $state.savedDns | Add-Member -NotePropertyName $key -NotePropertyValue $cur -Force
      } else {
        # Ya lo habiamos puesto y alguien lo cambio.
        $script:DnsTampered = $true
      }
      Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses ($Dns4 + $Dns6) -ErrorAction Stop
      $changed = $true
    } catch { $Errors.Add("dns $($a.Name): $_") }
  }
  return $changed
}

function Restore-Dns($state) {
  foreach ($a in Get-NetAdapter -ErrorAction SilentlyContinue) {
    try {
      $key = [string]$a.InterfaceGuid
      $saved = Get-Prop $state.savedDns $key $null
      $cur = Get-StaticDns $a
      if ($cur.v4 -ne ($Dns4 -join ',') -and $null -eq $saved) { continue }
      $servers = @()
      if ($saved) {
        foreach ($s in @([string]$saved.v4, [string]$saved.v6)) {
          if ($s) { $servers += ($s -split '[,\s]+' | Where-Object { $_ }) }
        }
      }
      if ($servers.Count -gt 0) {
        Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses $servers -ErrorAction Stop
      } else {
        Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ResetServerAddresses -ErrorAction Stop
      }
    } catch { $Errors.Add("restaurar dns $($a.Name): $_") }
  }
  $state.savedDns = New-Object psobject
}

# ---------------------------------------------------------------- navegadores

$Policies = @(
  @{ Path = 'HKLM:\SOFTWARE\Policies\Google\Chrome'; Name = 'DnsOverHttpsMode'; Value = 'off'; Type = 'String' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\Google\Chrome'; Name = 'ForceGoogleSafeSearch'; Value = 1; Type = 'DWord' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name = 'DnsOverHttpsMode'; Value = 'off'; Type = 'String' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name = 'ForceGoogleSafeSearch'; Value = 1; Type = 'DWord' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name = 'ForceBingSafeSearch'; Value = 2; Type = 'DWord' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'; Name = 'DnsOverHttpsMode'; Value = 'off'; Type = 'String' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'; Name = 'ForceGoogleSafeSearch'; Value = 1; Type = 'DWord' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'; Name = 'TorDisabled'; Value = 1; Type = 'DWord' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS'; Name = 'Enabled'; Value = 0; Type = 'DWord' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS'; Name = 'Locked'; Value = 1; Type = 'DWord' }
)

# Reglas que versiones anteriores ponian y ya no se usan: se quitan.
$OldPolicies = @(
  @{ Path = 'HKLM:\SOFTWARE\Policies\Google\Chrome'; Name = 'ForceYouTubeRestrict' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name = 'ForceYouTubeRestrict' },
  @{ Path = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'; Name = 'ForceYouTubeRestrict' }
)

function Apply-Policies {
  $fixed = $false
  foreach ($p in $OldPolicies) {
    Remove-ItemProperty -Path $p.Path -Name $p.Name -ErrorAction SilentlyContinue
  }
  foreach ($p in $Policies) {
    try {
      if (-not (Test-Path $p.Path)) { New-Item -Path $p.Path -Force | Out-Null }
      $cur = (Get-ItemProperty -Path $p.Path -Name $p.Name -ErrorAction SilentlyContinue).($p.Name)
      if ($cur -ne $p.Value) {
        New-ItemProperty -Path $p.Path -Name $p.Name -Value $p.Value -PropertyType $p.Type -Force | Out-Null
        $fixed = $true
      }
    } catch { $Errors.Add("politica $($p.Name): $_") }
  }
  return $fixed
}

function Remove-Policies {
  foreach ($p in $Policies + $OldPolicies) {
    Remove-ItemProperty -Path $p.Path -Name $p.Name -ErrorAction SilentlyContinue
  }
}

# ---------------------------------------------------------------- hosts

function Set-HostsBlock([string[]]$domains) {
  try {
    $lines = @()
    if (Test-Path -LiteralPath $HostsPath) { $lines = @(Get-Content -LiteralPath $HostsPath -Encoding ASCII) }
    $out = New-Object System.Collections.Generic.List[string]
    $inside = $false
    foreach ($l in $lines) {
      if ($l -eq $HostsBegin) { $inside = $true; continue }
      if ($l -eq $HostsEnd) { $inside = $false; continue }
      if (-not $inside) { $out.Add($l) }
    }
    while ($out.Count -gt 0 -and $out[$out.Count - 1] -eq '') { $out.RemoveAt($out.Count - 1) }
    if ($domains.Count -gt 0) {
      $out.Add('')
      $out.Add($HostsBegin)
      foreach ($d in $domains) { $out.Add("0.0.0.0 $d") }
      $out.Add($HostsEnd)
    }
    $new = ($out -join "`r`n") + "`r`n"
    $old = if ($lines.Count) { ($lines -join "`r`n") + "`r`n" } else { '' }
    if ($new -ne $old) {
      [System.IO.File]::WriteAllText($HostsPath, $new, [System.Text.Encoding]::ASCII)
      return $true
    }
  } catch { $Errors.Add("hosts: $_") }
  return $false
}

# Huella del bloque de Focus en hosts (para notar si alguien lo edita).
function Get-HostsBlockHash {
  try {
    if (-not (Test-Path -LiteralPath $HostsPath)) { return '' }
    $inside = $false
    $block = New-Object System.Collections.Generic.List[string]
    foreach ($l in @(Get-Content -LiteralPath $HostsPath -Encoding ASCII)) {
      if ($l -eq $HostsBegin) { $inside = $true; continue }
      if ($l -eq $HostsEnd) { $inside = $false; continue }
      if ($inside) { $block.Add($l.Trim()) }
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes(($block -join "`n")))
    return [System.BitConverter]::ToString($bytes).Replace('-', '').Substring(0, 16)
  } catch { return $null }
}

# ---------------------------------------------------------------- manipulacion

$TamperMax = 20
$TamperQuietMinutes = 10   # el mismo tipo no se repite antes de este tiempo

# Anota que alguien cambio algo de la proteccion (Focus ya lo reparo).
function Add-Tamper($state, [string]$what, [datetime]$now) {
  $list = @($state.tamper | Where-Object { $null -ne $_ })
  foreach ($e in $list) {
    $at = Parse-Date $e.at
    if ($e.what -eq $what -and $null -ne $at -and ($now - $at).TotalMinutes -lt $TamperQuietMinutes) { return }
  }
  $list += [pscustomobject]@{ at = $now.ToString('o'); what = $what }
  $state.tamper = @($list | Select-Object -Last $TamperMax)
}

function Get-BlockedDomains($settings) {
  $list = New-Object System.Collections.Generic.List[string]
  foreach ($d in $DohDomains) { $list.Add($d) }
  foreach ($d in @(Get-Prop $settings 'customDomains' @())) {
    $d = ([string]$d).Trim().ToLowerInvariant()
    if ($d -match $DomainRegex) {
      $list.Add($d)
      if (-not $d.StartsWith('www.')) { $list.Add("www.$d") }
    }
  }
  return @($list | Select-Object -Unique)
}

# ---------------------------------------------------------------- firewall

function Apply-Firewall {
  try {
    $rules = @(Get-NetFirewallRule -Group $FwGroup -ErrorAction SilentlyContinue)
    if ($rules.Count -ge 3 -and -not ($rules | Where-Object { $_.Enabled -ne 'True' })) { return $false }
    $rules | Remove-NetFirewallRule -ErrorAction SilentlyContinue
    New-NetFirewallRule -DisplayName 'Focus - DNS no filtrado' -Group $FwGroup -Direction Outbound -Action Block `
      -RemoteAddress $UnfilteredDns -Profile Any -ErrorAction Stop | Out-Null
    New-NetFirewallRule -DisplayName 'Focus - DNS sobre TLS (TCP 853)' -Group $FwGroup -Direction Outbound -Action Block `
      -Protocol TCP -RemotePort 853 -Profile Any -ErrorAction Stop | Out-Null
    New-NetFirewallRule -DisplayName 'Focus - DNS sobre QUIC (UDP 853)' -Group $FwGroup -Direction Outbound -Action Block `
      -Protocol UDP -RemotePort 853 -Profile Any -ErrorAction Stop | Out-Null
  } catch { $Errors.Add("firewall: $_") }
  return $true
}

function Remove-Firewall {
  Get-NetFirewallRule -Group $FwGroup -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------- apps bloqueadas

# Nunca se cierran (romperian Windows o Focus).
$NeverBlock = @(
  'explorer.exe', 'focus_app.exe', 'svchost.exe', 'csrss.exe', 'winlogon.exe', 'lsass.exe',
  'dwm.exe', 'services.exe', 'smss.exe', 'wininit.exe', 'sihost.exe', 'ctfmon.exe',
  'runtimebroker.exe', 'searchhost.exe', 'startmenuexperiencehost.exe', 'shellexperiencehost.exe',
  'textinputhost.exe', 'conhost.exe', 'powershell.exe', 'pwsh.exe', 'cmd.exe', 'taskmgr.exe',
  'msiexec.exe', 'system', 'registry'
)
$ExeRegex = '^[a-z0-9][a-z0-9 ._()+-]{0,80}\.exe$'

function Test-Night($settings, [datetime]$local) {
  $start = [int](Get-Prop $settings 'nightStart' 1380)
  $end = [int](Get-Prop $settings 'nightEnd' 360)
  $m = $local.Hour * 60 + $local.Minute
  if ($start -le $end) { return ($m -ge $start -and $m -lt $end) }
  return ($m -ge $start -or $m -lt $end)
}

# Nombres de .exe que hay que cerrar ahora mismo.
function Get-ActiveBlockedApps($settings, [datetime]$local) {
  $apps = Get-Prop $settings 'blockedApps' $null
  $result = New-Object System.Collections.Generic.List[string]
  if ($null -eq $apps) { return @() }
  $night = Test-Night $settings $local
  foreach ($p in $apps.PSObject.Properties) {
    $exe = ([string]$p.Name).Trim().ToLowerInvariant()
    if ($exe -notmatch $ExeRegex -or $NeverBlock -contains $exe) { continue }
    $mode = [string]$p.Value
    if ($mode -eq 'always' -or ($mode -eq 'night' -and $night)) { $result.Add($exe) }
  }
  return @($result)
}

$script:Notified = @{}

# Cierra las apps de la lista que esten abiertas y avisa (una vez cada 5 min por app).
# $apps: hashtable exe -> motivo (texto del aviso).
function Stop-BlockedApps([hashtable]$apps) {
  if (-not $apps -or $apps.Count -eq 0) { return }
  foreach ($exe in @($apps.Keys)) {
    $name = $exe.Substring(0, $exe.Length - 4)
    $procs = @(Get-Process -Name $name -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) { continue }
    $procs | Stop-Process -Force -ErrorAction SilentlyContinue
    $last = $script:Notified[$exe]
    if ($null -eq $last -or ((Get-Date) - $last).TotalMinutes -ge 5) {
      $script:Notified[$exe] = Get-Date
      $msgExe = Join-Path $env:SystemRoot 'System32\msg.exe'
      if (Test-Path -LiteralPath $msgExe) {
        & $msgExe '*' /TIME:30 "Focus cerro $exe $($apps[$exe])" 2>$null
      }
    }
  }
}

# Cierra los programas de las carpetas de juegos de la sesion (salvo excepciones).
function Stop-FolderApps($session) {
  if ($null -eq $session -or $session.paused -or @($session.paths).Count -eq 0) { return }
  foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) {
    $path = $null
    try { $path = $p.Path } catch {}
    if (-not $path) { continue }
    $lp = $path.ToLowerInvariant()
    $exe = [IO.Path]::GetFileName($lp)
    if ($NeverBlock -contains $exe) { continue }
    $hit = $false
    foreach ($f in $session.paths) { if ($lp.Contains($f)) { $hit = $true; break } }
    if (-not $hit) { continue }
    foreach ($x in $session.except) { if ($lp.Contains($x)) { $hit = $false; break } }
    if (-not $hit) { continue }
    try { Stop-Process -Id $p.Id -Force -ErrorAction Stop } catch { continue }
    $last = $script:Notified[$exe]
    if ($null -eq $last -or ((Get-Date) - $last).TotalMinutes -ge 5) {
      $script:Notified[$exe] = Get-Date
      $msgExe = Join-Path $env:SystemRoot 'System32\msg.exe'
      if (Test-Path -LiteralPath $msgExe) {
        & $msgExe '*' /TIME:30 "Focus cerro $exe porque estas en una sesion de concentracion. Tu puedes!" 2>$null
      }
    }
  }
}

# Apps que hay que cerrar ahora: las bloqueadas (con la proteccion activa) y las de la sesion.
function Get-AppsToClose($ctx) {
  $result = @{}
  if ($ctx.active) {
    $why = if (Test-Night $ctx.settings (Get-Date)) { 'porque la bloqueaste (horario nocturno). Si sientes ganas, abre Focus y usa el SOS.' } else { 'porque la bloqueaste. Si sientes ganas, abre Focus y usa el SOS.' }
    foreach ($exe in @(Get-ActiveBlockedApps $ctx.settings (Get-Date))) { $result[$exe] = $why }
  }
  $s = $ctx.session
  if ($null -ne $s -and -not $s.paused) {
    foreach ($exe in $s.apps) { $result[$exe] = 'porque estas en una sesion de concentracion. Tu puedes!' }
  }
  return $result
}

# ---------------------------------------------------------------- concentracion

# Carpetas (fragmentos de ruta) de juegos: con barras invertidas, sin comodines.
$PathRegex = '^(?=.{6,200}$)[^*?"<>|]*\\[^*?"<>|]*$'

function ConvertTo-CleanList($items, [string]$regex) {
  $out = New-Object System.Collections.Generic.List[string]
  foreach ($i in @($items)) {
    $v = ([string]$i).Trim().ToLowerInvariant()
    if ($v -match $regex -and -not $out.Contains($v)) { $out.Add($v) }
  }
  return $out.ToArray()
}

# Sesion de concentracion vigente (o $null). Actualiza $state.focus (sesion estricta)
# y $state.focusPause. La sesion devuelta tiene: id, end, strict, paused, domains, allow, apps.
function Get-FocusSession($settings, $state, [datetime]$now) {
  $req = Get-Prop $settings 'focus' $null
  $stored = $state.focus
  if ($null -ne $stored) {
    $se = Parse-Date (Get-Prop $stored 'end' $null)
    if ($null -eq $se -or $now -ge $se) { $stored = $null }
  }

  $session = $null
  if ($null -ne $req) {
    $id = [string](Get-Prop $req 'id' '')
    $end = Parse-Date (Get-Prop $req 'end' $null)
    $limit = $now.AddHours($FocusMaxHours)
    if ($null -ne $end -and $end -gt $limit) { $end = $limit }
    $strict = [bool](Get-Prop $req 'strict' $false) -and $null -ne $end
    if ($id -and ($null -eq $end -or $now -lt $end)) {
      $session = [pscustomobject]@{
        id      = $id
        end     = if ($null -ne $end) { $end.ToString('o') } else { $null }
        strict  = $strict
        paused  = $false
        domains = @(ConvertTo-CleanList (Get-Prop $req 'domains' @()) $DomainRegex)
        allow   = @(ConvertTo-CleanList (Get-Prop $req 'allow' @()) $DomainRegex)
        apps    = @(ConvertTo-CleanList (Get-Prop $req 'apps' @()) $ExeRegex | Where-Object { $NeverBlock -notcontains $_ })
        paths   = @(ConvertTo-CleanList (Get-Prop $req 'paths' @()) $PathRegex)
        except  = @(ConvertTo-CleanList (Get-Prop $req 'pathExceptions' @()) $PathRegex)
      }
      if ($null -ne $stored -and $stored.id -eq $id) {
        # Misma sesion estricta: las listas no se pueden cambiar y solo se acepta alargarla.
        if ($null -ne $end -and $end -gt (Parse-Date $stored.end)) { $stored.end = $end.ToString('o') }
        $session.end = $stored.end
        $session.strict = $true
        $session.domains = @($stored.domains)
        $session.allow = @($stored.allow)
        $session.apps = @($stored.apps)
        $session.paths = @(Get-Prop $stored 'paths' @())
        $session.except = @(Get-Prop $stored 'except' @())
      } elseif ($strict -and $null -eq $stored) {
        $stored = [pscustomobject]@{
          id = $id; end = $session.end; domains = $session.domains; allow = $session.allow; apps = $session.apps
          paths = $session.paths; except = $session.except
        }
      }
    }
  }
  # Una sesion estricta sigue aunque la app la quite o la cambie.
  if ($null -ne $stored -and ($null -eq $session -or $session.id -ne $stored.id)) {
    $session = [pscustomobject]@{
      id = $stored.id; end = $stored.end; strict = $true; paused = $false
      domains = @($stored.domains); allow = @($stored.allow); apps = @($stored.apps)
      paths = @(Get-Prop $stored 'paths' @()); except = @(Get-Prop $stored 'except' @())
    }
  }

  # Pausa (emergencias). En sesiones estrictas, 30 min como maximo cada vez.
  if ($null -ne $session -and $null -ne $req -and [string](Get-Prop $req 'id' '') -eq $session.id) {
    $pu = Parse-Date (Get-Prop $req 'pausedUntil' $null)
    if ($null -ne $pu -and $pu -gt $now) {
      $session.paused = (-not $session.strict) -or ($pu -le $now.AddMinutes($FocusMaxPauseMinutes))
    }
  }

  $state.focus = $stored
  return $session
}

# Lineas del hosts para los sitios de la sesion (dominio, www. y m.).
# Si el sitio tiene una excepcion (youtube.com -> music.youtube.com) no va al hosts,
# que cortaria recursos compartidos: lo bloquea solo la lista de los navegadores.
function Get-FocusHosts($session) {
  if ($null -eq $session -or $session.paused) { return @() }
  $list = New-Object System.Collections.Generic.List[string]
  foreach ($d in $session.domains) {
    if (@($session.allow | Where-Object { $_.EndsWith(".$d") }).Count -gt 0) { continue }
    foreach ($h in @($d, "www.$d", "m.$d")) {
      if ($session.allow -notcontains $h -and -not $list.Contains($h)) { $list.Add($h) }
    }
  }
  return $list.ToArray()
}

$FocusPolicyRoots = @(
  'HKLM:\SOFTWARE\Policies\Google\Chrome',
  'HKLM:\SOFTWARE\Policies\Microsoft\Edge',
  'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'
)

# Firefox tiene su propio filtro (WebsiteFilter, con patrones de coincidencia).
# Lo lee al arrancar: un Firefox ya abierto solo queda frenado por el hosts.
$FirefoxFilterRoot = 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox\WebsiteFilter'

# Lo que debe haber en cada clave de lista para la sesion (vacio = sin sesion).
function Get-FocusPolicyLists($session) {
  $block = @(); $allow = @()
  if ($null -ne $session -and -not $session.paused) { $block = @($session.domains); $allow = @($session.allow) }
  $lists = [ordered]@{}
  foreach ($root in $FocusPolicyRoots) {
    $lists[(Join-Path $root 'URLBlocklist')] = $block
    $lists[(Join-Path $root 'URLAllowlist')] = $allow
  }
  # "*.dominio" tambien cubre el dominio sin subdominio.
  $lists[(Join-Path $FirefoxFilterRoot 'Block')] = @($block | ForEach-Object { "*://*.$_/*" })
  $lists[(Join-Path $FirefoxFilterRoot 'Exceptions')] = @($allow | ForEach-Object { "*://$_/*" })
  return $lists
}

# Lista de bloqueo de los navegadores Chromium (muestra una pagina de "bloqueado").
# Chrome, Edge y Brave solo releen sus politicas cuando Windows avisa de una
# actualizacion de directivas (o cada ~15 min). Sin este aviso, un navegador ya
# abierto sigue dejando entrar a los sitios hasta reiniciarlo.
function Update-BrowserPolicies {
  try {
    if (-not ('FocusGuard.GroupPolicy' -as [type])) {
      Add-Type -Namespace FocusGuard -Name GroupPolicy -MemberDefinition '[DllImport("userenv.dll", SetLastError = true)] public static extern bool RefreshPolicyEx(bool bMachine, uint dwOptions);'
    }
    if (-not [FocusGuard.GroupPolicy]::RefreshPolicyEx($true, 0)) { $Errors.Add('aviso de politicas: ' + [Runtime.InteropServices.Marshal]::GetLastWin32Error()) }
  } catch { $Errors.Add("aviso de politicas: $_") }
}

function Set-FocusUrlPolicies($session) {
  $changed = $false
  $lists = Get-FocusPolicyLists $session
  foreach ($key in @($lists.Keys)) {
    $want = @($lists[$key])
    try {
      $cur = @()
      if (Test-Path $key) {
        $props = Get-ItemProperty -Path $key
        $cur = @($props.PSObject.Properties | Where-Object { $_.Name -match '^\d+$' } | Sort-Object { [int]$_.Name } | ForEach-Object { [string]$_.Value })
      }
      if (($cur -join '|') -eq ($want -join '|')) { continue }
      $changed = $true
      if (Test-Path $key) { Remove-Item -Path $key -Recurse -Force }
      if ($want.Count -gt 0) {
        New-Item -Path $key -Force | Out-Null
        for ($i = 0; $i -lt $want.Count; $i++) {
          New-ItemProperty -Path $key -Name ([string]($i + 1)) -Value $want[$i] -PropertyType String -Force | Out-Null
        }
      }
    } catch { $Errors.Add("politica $(Split-Path -Leaf $key): $_") }
  }
  if ($changed) { Update-BrowserPolicies }
}

# ---------------------------------------------------------------- proteccion

# $watch: la proteccion ya estaba aplicada por esta version, asi que cualquier
# cosa que haya que reparar la cambio alguien.
function Apply-Protection($state, $settings, [bool]$watch = $false, [datetime]$now = (Get-Date).ToUniversalTime()) {
  $script:DnsTampered = $false
  $dnsChanged = Apply-Dns $state
  $policiesFixed = Apply-Policies
  $firewallFixed = Apply-Firewall
  if ($dnsChanged) { Clear-DnsClientCache -ErrorAction SilentlyContinue }
  if ($watch) {
    if ($script:DnsTampered) { Add-Tamper $state 'dns' $now }
    if ($policiesFixed) { Add-Tamper $state 'policies' $now }
    if ($firewallFixed) { Add-Tamper $state 'firewall' $now }
  }
  $state.appliedVersion = $Version
}

function Remove-Protection($state) {
  $state.appliedVersion = 0
  Restore-Dns $state
  Remove-Policies
  Remove-Firewall
  Clear-DnsClientCache -ErrorAction SilentlyContinue
}

# hosts y listas de bloqueo: lo de la proteccion (si esta activa) + lo de la sesion.
function Apply-Blocks($state, $settings, $session, [datetime]$now = (Get-Date).ToUniversalTime()) {
  if ($state.hostsHash) {
    $cur = Get-HostsBlockHash
    if ($null -ne $cur -and $cur -ne $state.hostsHash) { Add-Tamper $state 'hosts' $now }
  }
  $domains = @()
  if ($state.active) { $domains += @(Get-BlockedDomains $settings) }
  $domains += @(Get-FocusHosts $session)
  $hostsChanged = Set-HostsBlock @($domains | Select-Object -Unique)
  $state.hostsHash = Get-HostsBlockHash
  Set-FocusUrlPolicies $session
  if ($hostsChanged) { Clear-DnsClientCache -ErrorAction SilentlyContinue }
}

function Write-Status($state, $session, [datetime]$now) {
  Write-JsonFile $StatusPath ([pscustomobject]@{
    version       = $Version
    active        = $state.active
    lastRun       = $now.ToString('o')
    requestSeenAt = $state.requestSeenAt
    focusId       = if ($null -ne $session) { $session.id } else { $null }
    focusEnd      = if ($null -ne $session) { $session.end } else { $null }
    focusStrict   = ($null -ne $session -and $session.strict)
    focusPaused   = ($null -ne $session -and $session.paused)
    tamper        = @($state.tamper | Where-Object { $null -ne $_ })
    errors        = @($Errors | Select-Object -First 10)
  })
}

# ---------------------------------------------------------------- principal

# Un ciclo del guardian. $now se puede pasar para probar la espera.
function Invoke-Guard([datetime]$now = (Get-Date).ToUniversalTime()) {
  Repair-UserDirAcl

  $settings = Read-JsonFile $SettingsPath
  if ($null -eq $settings) { $settings = [pscustomobject]@{ enabled = $false } }

  $state = Read-JsonFile $StatePath
  if ($null -eq $state) { $state = [pscustomobject]@{} }
  $state = [pscustomobject]@{
    active        = [bool](Get-Prop $state 'active' $false)
    requestSeenAt = Get-Prop $state 'requestSeenAt' $null
    savedDns      = Get-Prop $state 'savedDns' (New-Object psobject)
    focus         = Get-Prop $state 'focus' $null
    appliedVersion = [int](Get-Prop $state 'appliedVersion' 0)
    hostsHash     = Get-Prop $state 'hostsHash' $null
    tamper        = @(Get-Prop $state 'tamper' @())
  }

  $wantOn = [bool](Get-Prop $settings 'enabled' $false)
  $request = Get-Prop $settings 'disableRequest' $null
  $confirm = [bool](Get-Prop $settings 'confirmDisable' $false)
  $settingsDirty = $false

  if ($state.active) {
    if ($request) {
      $seen = Parse-Date $state.requestSeenAt
      if ($null -eq $seen) { $seen = $now; $state.requestSeenAt = $now.ToString('o') }
      $elapsed = ($now - $seen).TotalMinutes
      if ($elapsed -gt ($WaitMinutes + $ConfirmMinutes)) {
        # Paso el tiempo para confirmar: la peticion caduca y la proteccion sigue.
        $state.requestSeenAt = $null
        $settings | Add-Member -NotePropertyName disableRequest -NotePropertyValue $null -Force
        $settings | Add-Member -NotePropertyName confirmDisable -NotePropertyValue $false -Force
        $settingsDirty = $true
      } elseif ($confirm -and $elapsed -ge $WaitMinutes) {
        Remove-Protection $state
        $state.active = $false
        $state.requestSeenAt = $null
        $settings | Add-Member -NotePropertyName enabled -NotePropertyValue $false -Force
        $settings | Add-Member -NotePropertyName disableRequest -NotePropertyValue $null -Force
        $settings | Add-Member -NotePropertyName confirmDisable -NotePropertyValue $false -Force
        $settingsDirty = $true
      }
    } else {
      $state.requestSeenAt = $null
      if ($confirm) {
        $settings | Add-Member -NotePropertyName confirmDisable -NotePropertyValue $false -Force
        $settingsDirty = $true
      }
    }
    if ($state.active) { Apply-Protection $state $settings ($state.appliedVersion -eq $Version) $now }
  } elseif ($wantOn) {
    Apply-Protection $state $settings $false $now
    $state.active = $true
    $state.requestSeenAt = $null
  }

  $session = Get-FocusSession $settings $state $now
  Apply-Blocks $state $settings $session $now

  if ($settingsDirty) { Write-JsonFile $SettingsPath $settings }
  Write-JsonFile $StatePath $state
  Write-Status $state $session $now

  return [pscustomobject]@{ state = $state; settings = $settings; session = $session; active = $state.active }
}

# Vigila durante ~50 s (la tarea se repite cada minuto): cierra apps al instante y
# aplica enseguida las sesiones de concentracion que se inicien, pausen o terminen.
function Watch-Guard($ctx, [int]$seconds = 50) {
  $until = (Get-Date).AddSeconds($seconds)
  $lastRaw = $null
  $lastKey = Get-SessionKey $ctx.session
  while ((Get-Date) -lt $until) {
    $raw = $null
    try { if (Test-Path -LiteralPath $SettingsPath) { $raw = [IO.File]::ReadAllText($SettingsPath) } } catch {}
    $now = (Get-Date).ToUniversalTime()
    if ($raw -ne $lastRaw -or $null -ne $ctx.session) {
      $lastRaw = $raw
      $settings = Read-JsonFile $SettingsPath
      if ($null -eq $settings) { $settings = $ctx.settings }
      $ctx.settings = $settings
      $session = Get-FocusSession $settings $ctx.state $now
      $key = Get-SessionKey $session
      if ($key -ne $lastKey) {
        $lastKey = $key
        $ctx.session = $session
        Apply-Blocks $ctx.state $settings $session $now
        Write-JsonFile $StatePath $ctx.state
        Write-Status $ctx.state $session $now
      }
    }
    Stop-BlockedApps (Get-AppsToClose $ctx)
    Stop-FolderApps $ctx.session
    Start-Sleep -Seconds 3
  }
}

function Get-SessionKey($session) {
  if ($null -eq $session) { return '' }
  return "$($session.id)|$($session.paused)|$($session.end)"
}

if (-not $LibraryOnly) {
  $ctx = Invoke-Guard
  Watch-Guard $ctx
}
