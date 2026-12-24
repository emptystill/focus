# Pruebas de Focus Guard (Windows). No tocan el sistema real: cada prueba carga
# guard.ps1 con -LibraryOnly y simula DNS, hosts, firewall, registro y procesos.
#   powershell -ExecutionPolicy Bypass -File tool\test_guard.ps1
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$scripts = Join-Path $root 'assets\windows'
$guard = Join-Path $scripts 'guard.ps1'
$failed = 0

foreach ($f in Get-ChildItem $scripts -Filter *.ps1) {
  $tokens = $null; $errors = $null
  [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
  if ($errors.Count) {
    $failed++
    Write-Host "FAIL sintaxis de $($f.Name):" -ForegroundColor Red
    $errors | ForEach-Object { Write-Host "  L$($_.Extent.StartLineNumber): $($_.Message)" }
  }
}

foreach ($t in Get-ChildItem (Join-Path $PSScriptRoot 'guard_tests') -Filter *.ps1 | Sort-Object Name) {
  $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $t.FullName -Guard $guard 2>&1 | ForEach-Object { "$_" }
  $bad = @($out | Where-Object { $_ -like 'FAIL *' })
  $summary = $out | Where-Object { $_ -match '^(\d+) fallos$' } | Select-Object -Last 1
  $ok = @($out | Where-Object { $_ -like 'OK   *' }).Count
  if ($bad.Count -or -not $summary -or $summary -ne '0 fallos') {
    $failed++
    Write-Host "FAIL $($t.BaseName): $ok bien, $($bad.Count) mal" -ForegroundColor Red
    $bad | ForEach-Object { Write-Host "  $_" }
    if (-not $summary) { $out | Select-Object -Last 15 | ForEach-Object { Write-Host "  $_" } }
  } else {
    Write-Host "OK   $($t.BaseName): $ok comprobaciones"
  }
}

if ($failed) { Write-Host "`nFocus Guard: $failed pruebas fallaron." -ForegroundColor Red; exit 1 }
Write-Host "`nFocus Guard: todas las pruebas pasaron." -ForegroundColor Green
