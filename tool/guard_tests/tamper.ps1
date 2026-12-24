param([Parameter(Mandatory)][string]$Guard)
# Avisos de manipulacion: el guardian anota lo que tuvo que reparar.
# Todo el sistema esta simulado (DNS, reglas, firewall, hosts).
. $Guard -LibraryOnly
$fail = 0
function Check($name, $cond) { if ($cond) { "OK   $name" } else { "FAIL $name"; $script:fail++ } }
function Repair-UserDirAcl { }
function Update-BrowserPolicies { }
function Clear-DnsClientCache { }
function Set-FocusUrlPolicies($s) { }
function Restore-Dns($s) { }
function Remove-Policies { }
function Remove-Firewall { }

$tmp = Join-Path $env:TEMP ("focus-tamper-test-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path (Join-Path $tmp 'user') -Force | Out-Null
$SettingsPath = Join-Path $tmp 'user\settings.json'; $StatePath = Join-Path $tmp 'state.json'; $StatusPath = Join-Path $tmp 'status.json'

# Lo que "alguien" rompe antes del siguiente ciclo.
$script:breakDns = $false; $script:breakPolicies = $false; $script:breakFirewall = $false; $script:hostsEdited = $false
function Apply-Dns($state) { if ($script:breakDns) { $script:DnsTampered = $true; return $true }; return $false }
function Apply-Policies { return $script:breakPolicies }
function Apply-Firewall { return $script:breakFirewall }
function Set-HostsBlock([string[]]$d) { $script:hosts = $d; $script:hostsEdited = $false; return $false }
function Get-HostsBlockHash { $h = (@($script:hosts) -join ',').GetHashCode().ToString(); if ($script:hostsEdited) { return "$h-editado" }; return $h }
function Save($o) { $o | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $SettingsPath -Encoding UTF8 }
function Tamper { @((Get-Content $StatusPath -Raw | ConvertFrom-Json).tamper | Where-Object { $_ } | ForEach-Object { $_.what }) }
function Reset { $script:breakDns = $false; $script:breakPolicies = $false; $script:breakFirewall = $false }

$t0 = (Get-Date).ToUniversalTime()
Save @{ enabled = $true; customDomains = @('malo.com') }

$script:breakDns = $true; $script:breakPolicies = $true; $script:breakFirewall = $true
Invoke-Guard $t0 | Out-Null
Check 'al activar no hay avisos (lo pone Focus)' ((Tamper).Count -eq 0)
Reset
Invoke-Guard $t0.AddMinutes(1) | Out-Null
Check 'todo en orden: sin avisos' ((Tamper).Count -eq 0)

$script:breakDns = $true
Invoke-Guard $t0.AddMinutes(2) | Out-Null
Check 'DNS cambiados: se anota' ((Tamper) -contains 'dns')
Reset

$script:breakPolicies = $true; $script:breakFirewall = $true
Invoke-Guard $t0.AddMinutes(3) | Out-Null
Check 'reglas y firewall: se anotan' (((Tamper) -contains 'policies') -and ((Tamper) -contains 'firewall'))
Invoke-Guard $t0.AddMinutes(4) | Out-Null
Check 'el mismo tipo no se repite en 10 min' (@(Tamper | Where-Object { $_ -eq 'policies' }).Count -eq 1)
Invoke-Guard $t0.AddMinutes(15) | Out-Null
Check 'pasados 10 min se vuelve a anotar' (@(Tamper | Where-Object { $_ -eq 'policies' }).Count -eq 2)
Reset

$script:hostsEdited = $true
Invoke-Guard $t0.AddMinutes(16) | Out-Null
Check 'hosts editado: se anota' ((Tamper) -contains 'hosts')
$before = (Tamper).Count
Invoke-Guard $t0.AddMinutes(17) | Out-Null
Check 'hosts reparado: no se repite' ((Tamper).Count -eq $before)

# Desactivar con la espera y volver a activar no es manipulacion.
$state = Get-Content $StatePath -Raw | ConvertFrom-Json
Remove-Protection $state
$state.active = $false
$state | ConvertTo-Json -Depth 6 | Set-Content $StatePath -Encoding UTF8
$script:breakDns = $true; $script:breakPolicies = $true
Invoke-Guard $t0.AddMinutes(30) | Out-Null
Check 'reactivar no cuenta como manipulacion' ((Tamper).Count -eq $before)
Reset

# Lista acotada.
$state = Get-Content $StatePath -Raw | ConvertFrom-Json
for ($i = 0; $i -lt 30; $i++) { Add-Tamper $state "x$i" $t0 }
Check 'guarda como maximo 20' (@($state.tamper).Count -eq 20 -and $state.tamper[-1].what -eq 'x29')

Remove-Item $tmp -Recurse -Force
"`n$fail fallos"
