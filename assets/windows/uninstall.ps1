# Quita Focus Guard del sistema (como administrador).
# Solo se ofrece cuando la proteccion ya esta apagada (tras la espera de 45 min);
# aun asi, por seguridad, se niega si el guardian sigue con la proteccion activa.
$ErrorActionPreference = 'Stop'
try {
  $Base = Join-Path $env:ProgramData 'FocusApp'
  $state = $null
  $statePath = Join-Path $Base 'state.json'
  if (Test-Path -LiteralPath $statePath) {
    try { $state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json } catch {}
  }
  if ($state -and $state.active) { exit 2 }
  # Sesion de concentracion estricta en curso: tampoco (seria una forma de saltarla).
  if ($state -and $state.focus -and $state.focus.end) {
    try {
      $end = [datetime]::Parse([string]$state.focus.end, [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
      if ($end -gt (Get-Date).ToUniversalTime()) { exit 3 }
    } catch {}
  }

  Unregister-ScheduledTask -TaskName 'Focus Guard' -TaskPath '\Focus\' -Confirm:$false -ErrorAction SilentlyContinue
  # Quita lo que pudo dejar una sesion de concentracion (hosts y listas de los navegadores).
  $guard = Join-Path $Base 'guard.ps1'
  if (Test-Path -LiteralPath $guard) {
    try {
      . $guard -LibraryOnly
      [void](Set-HostsBlock @())
      Set-FocusUrlPolicies $null
    } catch {}
  }
  Remove-Item -LiteralPath $Base -Recurse -Force -ErrorAction SilentlyContinue
  exit 0
} catch {
  exit 1
}
