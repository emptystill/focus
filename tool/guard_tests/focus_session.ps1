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
function S($obj) { $obj | ConvertTo-Json -Depth 6 | ConvertFrom-Json }  # simula pasar por settings.json
$t0 = [datetime]::Parse('2026-12-23T20:00:00Z').ToUniversalTime()
$state = [pscustomobject]@{ focus = $null }

# 1. Sesion normal
$set = S @{ focus = @{ id='a'; end=$t0.AddMinutes(50).ToString('o'); strict=$false; domains=@('youtube.com','instagram.com','bad domain'); allow=@('music.youtube.com'); apps=@('Discord.exe','explorer.exe','x') } }
$s = Get-FocusSession $set $state $t0
Check 'normal: activa' ($null -ne $s -and -not $s.paused -and -not $s.strict)
Check 'normal: limpia dominios' (($s.domains -join ',') -eq 'youtube.com,instagram.com')
Check 'normal: nunca cierra explorer' (($s.apps -join ',') -eq 'discord.exe')
$h = Get-FocusHosts $s
Check 'hosts: instagram y www y m' ($h -contains 'instagram.com' -and $h -contains 'www.instagram.com' -and $h -contains 'm.instagram.com')
Check 'hosts: youtube solo por el navegador (tiene excepcion)' ($h -notcontains 'youtube.com' -and $h -notcontains 'www.youtube.com')
Check 'hosts: music.youtube.com permitido' ($h -notcontains 'music.youtube.com')
Check 'normal: no se guarda como estricta' ($null -eq $state.focus)
$set2 = S @{ }
Check 'normal: se puede terminar' ($null -eq (Get-FocusSession $set2 $state $t0.AddMinutes(5)))
$set3 = S @{ focus = @{ id='a'; end=$t0.AddMinutes(50).ToString('o'); pausedUntil=$t0.AddHours(3).ToString('o'); domains=@('youtube.com') } }
Check 'normal: pausa sin limite' ((Get-FocusSession $set3 $state $t0.AddMinutes(5)).paused)
Check 'normal: caduca' ($null -eq (Get-FocusSession $set $state $t0.AddMinutes(51)))

# 2. Sesion estricta
$state = [pscustomobject]@{ focus = $null }
$strict = S @{ focus = @{ id='b'; end=$t0.AddMinutes(60).ToString('o'); strict=$true; domains=@('youtube.com'); allow=@('music.youtube.com'); apps=@('steam.exe') } }
$s = Get-FocusSession $strict $state $t0
Check 'estricta: activa y guardada' ($s.strict -and $state.focus.id -eq 'b')
$state = S $state   # simula pasar por state.json
$s = Get-FocusSession (S @{}) $state $t0.AddMinutes(10)
Check 'estricta: sigue aunque la app la quite' ($null -ne $s -and $s.id -eq 'b' -and ($s.domains -contains 'youtube.com'))
$state.focus | Add-Member -NotePropertyName paths -NotePropertyValue @('\steamapps\common\') -Force
$state.focus | Add-Member -NotePropertyName except -NotePropertyValue @('\steamapps\common\wallpaper_engine\') -Force
$s = Get-FocusSession (S @{}) $state $t0.AddMinutes(10)
Check 'estricta: conserva las carpetas de juegos' (($s.paths -contains '\steamapps\common\') -and ($s.except -contains '\steamapps\common\wallpaper_engine\'))
$hack = S @{ focus = @{ id='b'; end=$t0.AddMinutes(15).ToString('o'); strict=$false; domains=@(); apps=@() } }
$s = Get-FocusSession $hack $state $t0.AddMinutes(10)
Check 'estricta: no se puede acortar ni vaciar' ($s.end -eq $t0.AddMinutes(60).ToString('o') -and ($s.domains -contains 'youtube.com') -and ($s.apps -contains 'steam.exe'))
$other = S @{ focus = @{ id='zzz'; end=$t0.AddMinutes(20).ToString('o'); domains=@('x.com') } }
$s = Get-FocusSession $other $state $t0.AddMinutes(10)
Check 'estricta: otra sesion no la reemplaza' ($s.id -eq 'b')
$pause = S @{ focus = @{ id='b'; end=$t0.AddMinutes(85).ToString('o'); strict=$true; pausedUntil=$t0.AddMinutes(35).ToString('o'); domains=@('youtube.com') } }
$s = Get-FocusSession $pause $state $t0.AddMinutes(10)
Check 'estricta: pausa de 25 min aceptada' ($s.paused)
Check 'estricta: pausa alarga el fin' ($state.focus.end -eq $t0.AddMinutes(85).ToString('o'))
Check 'estricta: en pausa no bloquea' ((Get-FocusHosts $s).Count -eq 0)
$longPause = S @{ focus = @{ id='b'; end=$t0.AddMinutes(85).ToString('o'); strict=$true; pausedUntil=$t0.AddMinutes(100).ToString('o') } }
Check 'estricta: pausa de 90 min rechazada' (-not (Get-FocusSession $longPause $state $t0.AddMinutes(10)).paused)
Check 'estricta: termina a su hora' ($null -eq (Get-FocusSession (S @{}) $state $t0.AddMinutes(86)))
Check 'estricta: se borra al terminar' ($null -eq $state.focus)
$far = S @{ focus = @{ id='c'; end=$t0.AddDays(3).ToString('o'); strict=$true; domains=@('x.com') } }
$s = Get-FocusSession $far $state $t0
Check 'estricta: maximo 12 h' ((Parse-Date $s.end) -le $t0.AddHours(12))
$unl = S @{ focus = @{ id='d'; strict=$true; domains=@('x.com') } }
$state = [pscustomobject]@{ focus = $null }
$s = Get-FocusSession $unl $state $t0
Check 'sin limite: nunca estricta' ($null -ne $s -and -not $s.strict -and $null -eq $state.focus)
"`n$fail fallos"
