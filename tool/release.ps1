# Publica una versión de Focus en GitHub Releases (APK firmado + instalador de Windows).
#
# Uso:
#   1. Sube la versión en pubspec.yaml (version: X.Y.Z+N, N siempre mayor).
#   2. Haz commit y push de los cambios.
#   3. powershell -ExecutionPolicy Bypass -File tool\release.ps1 [-Notes "Qué cambió"]
param([string]$Notes = '')

# En PowerShell 5.1, 'Stop' aborta cuando un programa (gh, git, flutter) escribe en
# stderr aunque termine bien: por eso se comprueba $LASTEXITCODE a mano.
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value
$tag = "v$version"
Write-Host "Publicando Focus $version"

# --- Comprobaciones antes de compilar nada
$exe = "dist\Focus-Setup-$version.exe"
if (-not (Test-Path 'android\key.properties')) {
  throw 'Falta android\key.properties: sin la llave de firma, el APK no se instalaría encima de las versiones publicadas.'
}
& gh auth status 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'gh no tiene sesión iniciada (gh auth login).' }
if (git status --porcelain) { throw 'Hay cambios sin commit. Haz commit y push antes de publicar.' }
git fetch --quiet origin 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'No se pudo conectar con GitHub (git fetch).' }
if ((git rev-parse HEAD) -ne (git rev-parse '@{u}')) { throw 'La rama local no coincide con GitHub. Haz push antes de publicar.' }
& gh release view $tag 2>&1 | Out-Null
if ($LASTEXITCODE -eq 0) { throw "La versión $tag ya existe en GitHub. Sube la versión en pubspec.yaml." }

# --- Pruebas y compilación
& C:\src\flutter\bin\flutter.bat test
if ($LASTEXITCODE -ne 0) { throw 'Las pruebas fallaron.' }
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'test_guard.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Las pruebas de Focus Guard fallaron.' }

& C:\src\flutter\bin\flutter.bat build apk --release
if ($LASTEXITCODE -ne 0) { throw 'flutter build apk falló.' }
New-Item -ItemType Directory -Force dist | Out-Null
$apk = "dist\Focus-$version.apk"
Copy-Item 'build\app\outputs\flutter-apk\app-release.apk' $apk -Force -ErrorAction Stop

& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'build_windows_installer.ps1')
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $exe)) { throw 'El instalador de Windows falló.' }

# --- Publicar
$repoUrl = (& gh repo view --json url -q .url).Trim()
$body = @"
$Notes

## Descargas

| Plataforma | Archivo |
|---|---|
| Android 7+ | ``Focus-$version.apk`` |
| Windows 10/11 (64 bits) | ``Focus-Setup-$version.exe`` |

Instrucciones de instalación: [Android]($repoUrl#instalar-en-android) · [Windows]($repoUrl#instalar-en-windows).
"@
$notesFile = Join-Path $env:TEMP "focus-release-notes-$version.md"
[IO.File]::WriteAllText($notesFile, $body.Trim(), (New-Object Text.UTF8Encoding($false)))
& gh release create $tag $apk $exe --title "Focus $version" --notes-file $notesFile
if ($LASTEXITCODE -ne 0) { throw 'gh release create falló.' }
Remove-Item $notesFile -ErrorAction SilentlyContinue
Write-Host "Listo: $tag publicado."
