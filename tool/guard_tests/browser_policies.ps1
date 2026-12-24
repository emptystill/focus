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
$script:n = 0
function Update-BrowserPolicies { $script:n++ }
$s = [pscustomobject]@{ domains = @('temu.com','amazon.com'); allow = @(); paused = $false }
Set-FocusUrlPolicies $s
Check 'escribe y avisa al cambiar' ($script:n -eq 1 -and (Get-ItemProperty "$root\URLBlocklist").'2' -eq 'amazon.com')
Set-FocusUrlPolicies $s
Check 'sin cambios: no avisa' ($script:n -eq 1)
Set-FocusUrlPolicies $null
Check 'al terminar: borra y avisa' ($script:n -eq 2 -and -not (Test-Path "$root\URLBlocklist"))
Remove-Item 'HKCU:\Software\FocusGuardTest' -Recurse -Force
"$fail fallos"
