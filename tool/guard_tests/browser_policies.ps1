param([Parameter(Mandatory)][string]$Guard)
# Prueba de Focus Guard. Carga solo las funciones (-LibraryOnly) y simula todo lo
# que tocaria el sistema real: nunca cambia DNS, hosts, registro, firewall ni procesos.
. $Guard -LibraryOnly
$fail = 0
function Check($name, $cond) { if ($cond) { "OK   $name" } else { "FAIL $name"; $script:fail++ } }
function Repair-UserDirAcl { }
function Stop-BlockedApps($a) { }
function Stop-FolderApps($s) { }
function Clear-DnsClientCache { }
$root = 'HKCU:\Software\FocusGuardTest\' + [guid]::NewGuid()
$FocusPolicyRoots = @($root)
$FirefoxFilterRoot = "$root\Firefox"
$script:n = 0
function Update-BrowserPolicies { $script:n++ }
$s = [pscustomobject]@{ domains = @('temu.com','amazon.com'); allow = @(); paused = $false }
Set-FocusUrlPolicies $s
Check 'escribe y avisa al cambiar' ($script:n -eq 1 -and (Get-ItemProperty "$root\URLBlocklist").'2' -eq 'amazon.com')
$ff = Get-ItemProperty "$root\Firefox\Block"
Check 'firefox: patrones que cubren el dominio y sus subdominios' ($ff.'1' -eq '*://*.temu.com/*' -and $ff.'2' -eq '*://*.amazon.com/*')
Check 'firefox: sin excepciones no crea la clave' (-not (Test-Path "$root\Firefox\Exceptions"))
Set-FocusUrlPolicies $s
Check 'sin cambios: no avisa' ($script:n -eq 1)
$yt = [pscustomobject]@{ domains = @('youtube.com'); allow = @('music.youtube.com'); paused = $false }
Set-FocusUrlPolicies $yt
Check 'firefox: YouTube Music como excepcion' ((Get-ItemProperty "$root\Firefox\Exceptions").'1' -eq '*://music.youtube.com/*')
Set-FocusUrlPolicies $null
Check 'al terminar: borra y avisa' ($script:n -eq 3 -and -not (Test-Path "$root\URLBlocklist") -and -not (Test-Path "$root\Firefox\Block") -and -not (Test-Path "$root\Firefox\Exceptions"))
Remove-Item 'HKCU:\Software\FocusGuardTest' -Recurse -Force
"$fail fallos"
