# Compila Focus para Windows y genera el instalador en dist\.
# Uso:  powershell -ExecutionPolicy Bypass -File tool\build_windows_installer.ps1
# Requiere: Modo de desarrollador, NuGet en C:\src\nuget, ATL de VS Build Tools,
#           Inno Setup en C:\src\InnoSetup.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

# La versión del instalador sale de pubspec.yaml (version: X.Y.Z+N).
$version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value
$iss = Join-Path $root 'installer\focus.iss'
$text = [IO.File]::ReadAllText($iss) -replace '#define AppVersion "[^"]*"', "#define AppVersion `"$version`""
[IO.File]::WriteAllText($iss, $text, (New-Object Text.UTF8Encoding($true)))

$env:Path = "$env:Path;C:\src\nuget"
& C:\src\flutter\bin\flutter.bat build windows --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build windows falló' }

& C:\src\InnoSetup\ISCC.exe /Q $iss
if ($LASTEXITCODE -ne 0) { throw 'Inno Setup falló' }
Write-Host "Instalador: dist\Focus-Setup-$version.exe"
