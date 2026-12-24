param([Parameter(Mandatory)][string]$Guard)
# Prueba de Focus Guard. Carga solo las funciones (-LibraryOnly) y simula todo lo
# que tocaria el sistema real: nunca cambia DNS, hosts, registro, firewall ni procesos.
. $Guard -LibraryOnly
$fail = 0
function Check($name, $cond) { if ($cond) { "OK   $name" } else { "FAIL $name"; $script:fail++ } }
function Repair-UserDirAcl { }
function Update-BrowserPolicies { }
function Stop-BlockedApps($a) { }
function Stop-FolderApps($s) { }
function Clear-DnsClientCache { }
$tmp = Join-Path $env:TEMP ("focus-guard-test-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path (Join-Path $tmp 'user') -Force | Out-Null
$SettingsPath = Join-Path $tmp 'user\settings.json'; $StatePath = Join-Path $tmp 'state.json'; $StatusPath = Join-Path $tmp 'status.json'
# Simula el sistema: nada real se toca.
$script:hosts = @(); $script:urlBlock = $null; $script:calls = @()
function Apply-Dns($s) { $script:calls += 'dns'; return $false }
function Restore-Dns($s) { $script:calls += 'restore-dns' }
function Apply-Policies { $script:calls += 'policies'; return $false }
function Remove-Policies { $script:calls += 'remove-policies' }
function Apply-Firewall { $script:calls += 'fw'; return $false }
function Remove-Firewall { $script:calls += 'remove-fw' }
function Set-HostsBlock([string[]]$d) { $script:hosts = $d; return $true }
function Get-HostsBlockHash { return (@($script:hosts) -join ',').GetHashCode().ToString() }
function Set-FocusUrlPolicies($s) { $script:urlBlock = if ($s -and -not $s.paused) { @($s.domains) } else { @() } }
function Save($o) { $o | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $SettingsPath -Encoding UTF8 }
$t0 = (Get-Date).ToUniversalTime()

# A) Proteccion activa, sin sesion
Save @{ enabled = $true; customDomains = @('malo.com') }
$ctx = Invoke-Guard $t0
$st = Get-Content $StatusPath -Raw | ConvertFrom-Json
Check 'activa la proteccion' ($ctx.active -and $st.active -and $st.version -eq $Version)
Check 'hosts: DoH + dominios propios' ($script:hosts -contains 'malo.com' -and $script:hosts -contains 'dns.google')
Check 'sin sesion: sin lista de navegador' (@($script:urlBlock).Count -eq 0)
Check 'status sin sesion' ($null -eq $st.focusId)

# B) Sesion estricta con proteccion activa
Save @{ enabled = $true; customDomains = @('malo.com'); focus = @{ id='s1'; end=$t0.AddMinutes(50).ToString('o'); strict=$true; domains=@('instagram.com','youtube.com'); allow=@('music.youtube.com'); apps=@('discord.exe') } }
$ctx = Invoke-Guard $t0.AddMinutes(1)
$st = Get-Content $StatusPath -Raw | ConvertFrom-Json
Check 'sesion aplicada' ($st.focusId -eq 's1' -and $st.focusStrict)
Check 'hosts: proteccion + sesion' ($script:hosts -contains 'malo.com' -and $script:hosts -contains 'instagram.com' -and $script:hosts -notcontains 'youtube.com')
Check 'navegador: youtube en la lista' ($script:urlBlock -contains 'youtube.com')
$apps = Get-AppsToClose $ctx
Check 'cierra discord' ($apps.ContainsKey('discord.exe'))

# C) La app intenta quitar la sesion estricta y apagar la proteccion a mano
Save @{ enabled = $false }
$ctx = Invoke-Guard $t0.AddMinutes(2)
$st = Get-Content $StatusPath -Raw | ConvertFrom-Json
Check 'proteccion sigue (enabled=false se ignora)' ($st.active)
Check 'sesion estricta sigue' ($st.focusId -eq 's1' -and $script:hosts -contains 'instagram.com')

# D) Termina la sesion estricta
$ctx = Invoke-Guard $t0.AddMinutes(51)
$st = Get-Content $StatusPath -Raw | ConvertFrom-Json
Check 'sesion terminada' ($null -eq $st.focusId -and $script:hosts -notcontains 'instagram.com' -and @($script:urlBlock).Count -eq 0)
Check 'proteccion intacta' ($st.active -and $script:hosts -contains 'dns.google')

# E) Proteccion apagada (desactivada con la espera): el modo concentracion funciona igual
$state = Get-Content $StatePath -Raw | ConvertFrom-Json
$state.active = $false; $state | ConvertTo-Json -Depth 6 | Set-Content $StatePath -Encoding UTF8
Save @{ enabled = $false; focus = @{ id='s2'; end=$t0.AddMinutes(90).ToString('o'); domains=@('x.com'); apps=@('steam.exe') } }
$ctx = Invoke-Guard $t0.AddMinutes(60)
$st = Get-Content $StatusPath -Raw | ConvertFrom-Json
Check 'sin proteccion: no reactiva' (-not $st.active)
Check 'sin proteccion: la sesion bloquea' ($st.focusId -eq 's2' -and $script:hosts -contains 'x.com' -and $script:hosts -notcontains 'dns.google')
$apps = Get-AppsToClose $ctx
Check 'sin proteccion: cierra solo apps de la sesion' ($apps.ContainsKey('steam.exe') -and $apps.Count -eq 1)

# F) Bucle de vigilancia: la sesion se pausa y el bucle lo aplica en segundos
Save @{ enabled = $false; focus = @{ id='s2'; end=$t0.AddMinutes(90).ToString('o'); domains=@('x.com'); pausedUntil=(Get-Date).ToUniversalTime().AddMinutes(10).ToString('o') } }
Watch-Guard $ctx 4
$st = Get-Content $StatusPath -Raw | ConvertFrom-Json
Check 'bucle: aplica la pausa' ($st.focusPaused -and $script:hosts -notcontains 'x.com')
Remove-Item $tmp -Recurse -Force
"`n$fail fallos"
