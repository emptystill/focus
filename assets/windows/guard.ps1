# Focus Guard (Windows) - se ejecuta como SYSTEM cada minuto y al arrancar.
#
# Mantiene la proteccion mientras este activa:
#   1. DNS filtrado (CleanBrowsing Adult + Cloudflare Family) en todos los adaptadores.
#   2. Reglas de Chrome, Edge, Brave y Firefox: sin "DNS seguro" y busqueda segura.
#      (YouTube NO se restringe: ocultaba comentarios y videos normales.)
#   3. Archivo hosts: servidores DoH y los dominios que el usuario bloquea.
#   4. Firewall: bloquea DNS publicos no filtrados y DNS-over-TLS (puerto 853).
#   5. Apps bloqueadas (siempre o en horario nocturno): las cierra en ~3 s.
#
# La app (sin permisos de administrador) solo puede escribir user\settings.json.
# Ese archivo NO es de confianza: la espera de 45 min se mide con el reloj
# propio del guardian (state.json, solo escribible por SYSTEM/Administradores).

# -LibraryOnly: solo carga las funciones (para pruebas), no toca nada.
param([switch]$LibraryOnly)

$ErrorActionPreference = 'Continue'
$Version = 3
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
  foreach ($p in $OldPolicies) {
    Remove-ItemProperty -Path $p.Path -Name $p.Name -ErrorAction SilentlyContinue
  }
  foreach ($p in $Policies) {
    try {
      if (-not (Test-Path $p.Path)) { New-Item -Path $p.Path -Force | Out-Null }
      $cur = (Get-ItemProperty -Path $p.Path -Name $p.Name -ErrorAction SilentlyContinue).($p.Name)
      if ($cur -ne $p.Value) {
        New-ItemProperty -Path $p.Path -Name $p.Name -Value $p.Value -PropertyType $p.Type -Force | Out-Null
      }
    } catch { $Errors.Add("politica $($p.Name): $_") }
  }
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
    if ($rules.Count -ge 3 -and -not ($rules | Where-Object { $_.Enabled -ne 'True' })) { return }
    $rules | Remove-NetFirewallRule -ErrorAction SilentlyContinue
    New-NetFirewallRule -DisplayName 'Focus - DNS no filtrado' -Group $FwGroup -Direction Outbound -Action Block `
      -RemoteAddress $UnfilteredDns -Profile Any -ErrorAction Stop | Out-Null
    New-NetFirewallRule -DisplayName 'Focus - DNS sobre TLS (TCP 853)' -Group $FwGroup -Direction Outbound -Action Block `
      -Protocol TCP -RemotePort 853 -Profile Any -ErrorAction Stop | Out-Null
    New-NetFirewallRule -DisplayName 'Focus - DNS sobre QUIC (UDP 853)' -Group $FwGroup -Direction Outbound -Action Block `
      -Protocol UDP -RemotePort 853 -Profile Any -ErrorAction Stop | Out-Null
  } catch { $Errors.Add("firewall: $_") }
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

# Cierra las apps bloqueadas que esten abiertas y avisa (una vez cada 5 min por app).
function Stop-BlockedApps([string[]]$exes, $settings) {
  if (-not $exes -or $exes.Count -eq 0) { return }
  $night = Test-Night $settings (Get-Date)
  foreach ($exe in $exes) {
    $name = $exe.Substring(0, $exe.Length - 4)
    $procs = @(Get-Process -Name $name -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) { continue }
    $procs | Stop-Process -Force -ErrorAction SilentlyContinue
    $last = $script:Notified[$exe]
    if ($null -eq $last -or ((Get-Date) - $last).TotalMinutes -ge 5) {
      $script:Notified[$exe] = Get-Date
      $why = if ($night) { 'en tu horario nocturno' } else { 'siempre' }
      $msgExe = Join-Path $env:SystemRoot 'System32\msg.exe'
      if (Test-Path -LiteralPath $msgExe) {
        & $msgExe '*' /TIME:30 "Focus cerro $exe porque la bloqueaste ($why). Si sientes ganas, abre Focus y usa el SOS." 2>$null
      }
    }
  }
}

# Vigila durante ~50 s (la tarea se repite cada minuto) para cerrar las apps al instante.
function Watch-BlockedApps($settings, [int]$seconds = 50) {
  $until = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $until) {
    $exes = @(Get-ActiveBlockedApps $settings (Get-Date))
    if ($exes.Count -eq 0) { return }
    Stop-BlockedApps $exes $settings
    Start-Sleep -Seconds 3
  }
}

# ---------------------------------------------------------------- proteccion

function Apply-Protection($state, $settings) {
  $dnsChanged = Apply-Dns $state
  Apply-Policies
  $hostsChanged = Set-HostsBlock (Get-BlockedDomains $settings)
  Apply-Firewall
  if ($dnsChanged -or $hostsChanged) { Clear-DnsClientCache -ErrorAction SilentlyContinue }
}

function Remove-Protection($state) {
  Restore-Dns $state
  Remove-Policies
  [void](Set-HostsBlock @())
  Remove-Firewall
  Clear-DnsClientCache -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------- principal

# Un ciclo del guardian. $now se puede pasar para probar la espera.
function Invoke-Guard([datetime]$now = (Get-Date).ToUniversalTime()) {

  $settings = Read-JsonFile $SettingsPath
  if ($null -eq $settings) { $settings = [pscustomobject]@{ enabled = $false } }

  $state = Read-JsonFile $StatePath
  if ($null -eq $state) { $state = [pscustomobject]@{} }
  $state = [pscustomobject]@{
    active        = [bool](Get-Prop $state 'active' $false)
    requestSeenAt = Get-Prop $state 'requestSeenAt' $null
    savedDns      = Get-Prop $state 'savedDns' (New-Object psobject)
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
    if ($state.active) { Apply-Protection $state $settings }
  } elseif ($wantOn) {
    Apply-Protection $state $settings
    $state.active = $true
    $state.requestSeenAt = $null
  }

  if ($settingsDirty) { Write-JsonFile $SettingsPath $settings }
  Write-JsonFile $StatePath $state
  Write-JsonFile $StatusPath ([pscustomobject]@{
    version       = $Version
    active        = $state.active
    lastRun       = $now.ToString('o')
    requestSeenAt = $state.requestSeenAt
    errors        = @($Errors | Select-Object -First 10)
  })

  # Las apps bloqueadas solo cuentan con la proteccion activa.
  if ($state.active) { return $settings }
  return $null
}

if (-not $LibraryOnly) {
  $active = Invoke-Guard
  if ($null -ne $active) { Watch-BlockedApps $active }
}
