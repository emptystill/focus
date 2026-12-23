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

  Unregister-ScheduledTask -TaskName 'Focus Guard' -TaskPath '\Focus\' -Confirm:$false -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $Base -Recurse -Force -ErrorAction SilentlyContinue
  exit 0
} catch {
  exit 1
}
