# Sube la versión de Focus en pubspec.yaml, lib/version.dart e installer/focus.iss.
#
# Uso: powershell -ExecutionPolicy Bypass -File tool\bump_version.ps1 0.3.0
# El número de compilación (+N, que Android exige que siempre crezca) sube solo.
param([Parameter(Mandatory = $true)][string]$Version)

$ErrorActionPreference = 'Stop'
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw 'La versión debe tener la forma X.Y.Z (por ejemplo 0.3.0).' }
$root = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object Text.UTF8Encoding($false)

$pubspec = Join-Path $root 'pubspec.yaml'
$text = [IO.File]::ReadAllText($pubspec)
$m = [regex]::Match($text, '(?m)^version:\s*([0-9.]+)\+(\d+)')
if (-not $m.Success) { throw 'No se encontró "version: X.Y.Z+N" en pubspec.yaml.' }
$build = [int]$m.Groups[2].Value + 1
$text = $text.Substring(0, $m.Index) + "version: $Version+$build" + $text.Substring($m.Index + $m.Length)
[IO.File]::WriteAllText($pubspec, $text, $utf8)

$dart = Join-Path $root 'lib\version.dart'
$text = [IO.File]::ReadAllText($dart)
$text = [regex]::Replace($text, "kAppVersion = '[^']*'", "kAppVersion = '$Version'")
[IO.File]::WriteAllText($dart, $text, $utf8)

$iss = Join-Path $root 'installer\focus.iss'
$text = [IO.File]::ReadAllText($iss)
$text = [regex]::Replace($text, '#define AppVersion "[^"]*"', "#define AppVersion ""$Version""")
[IO.File]::WriteAllText($iss, $text, (New-Object Text.UTF8Encoding($true)))

Write-Host "Versión $Version (compilación $build). Haz commit y push, y luego ejecuta tool\release.ps1."
