# Desarrollo

## Requisitos

- [Flutter](https://docs.flutter.dev/get-started/install) (estable) y Android Studio (SDK de Android, `flutter doctor --android-licenses`).
- Windows: **Modo de desarrollador** activado, **NuGet** en el PATH, **Visual Studio Build Tools** con "Desarrollo para el escritorio con C++" y el componente **ATL**, e [Inno Setup](https://jrsoftware.org/isinfo.php) para el instalador.

```bash
flutter pub get
flutter test
flutter run            # teléfono con depuración USB o emulador
flutter run -d windows
```

Pruebas de Focus Guard (Windows, no tocan el sistema: simulan DNS, hosts, firewall, registro y procesos). `tool\release.ps1` las ejecuta antes de publicar:

```powershell
powershell -ExecutionPolicy Bypass -File tool\test_guard.ps1
```

## Publicar una versión

1. Sube la versión (actualiza `pubspec.yaml`, `lib/version.dart` e `installer/focus.iss`):
   ```powershell
   powershell -ExecutionPolicy Bypass -File tool\bump_version.ps1 0.3.0
   ```
2. Haz commit y push.
3. Publica:
   ```powershell
   powershell -ExecutionPolicy Bypass -File tool\release.ps1 -Notes "Qué cambió"
   ```
   Pasa las pruebas, compila el APK firmado y el instalador de Windows, y crea la release `vX.Y.Z` en GitHub con ambos archivos (requiere `gh` con sesión iniciada).

Las apps instaladas (desde la 0.3.0) consultan `releases/latest` cada 12 horas y ofrecen la actualización: descargan el archivo de su plataforma (`Focus-X.Y.Z.apk` o `Focus-Setup-X.Y.Z.exe`; **no cambies esos nombres**), comprueban la huella SHA-256 que publica GitHub y lo instalan. Android pide confirmación y exige la misma firma; en Windows el instalador corre en modo silencioso y vuelve a abrir Focus.

### Firma de Android

Las versiones publicadas se firman con la llave de `android/key.properties` (no está en git). Sin ese archivo, `flutter build apk --release` firma con la llave de pruebas: sirve para probar, pero **no se instala encima** de las versiones publicadas.

Formato de `android/key.properties`:

```
storePassword=...
keyPassword=...
keyAlias=focus
storeFile=C:/ruta/a/focus-release.jks
```

## Windows: Focus Guard (detalles)

Al pulsar **Activar protección**, Windows pide permiso de administrador una vez y se instala *Focus Guard*: una tarea del sistema (`\Focus\Focus Guard`, cuenta SYSTEM) que se ejecuta al arrancar y cada minuto (`assets/windows/guard.ps1`, copiado a `C:\ProgramData\FocusApp`). Mientras la protección está activa mantiene:

| Capa | Qué hace |
|---|---|
| DNS | CleanBrowsing Adult + Cloudflare Family (IPv4 e IPv6) en todos los adaptadores conectados; guarda los DNS anteriores para devolverlos al desactivar. |
| Navegadores | Políticas de Chrome, Edge y Brave: sin "DNS seguro", SafeSearch de Google (y Bing en Edge); YouTube **no** se restringe (desde guard v3: ocultaba comentarios y videos normales); Brave sin ventanas Tor; Firefox sin DoH. El modo incógnito **se permite** (decisión del usuario). |
| hosts | Servidores DoH y tus dominios bloqueados, en un bloque marcado `# >>> Focus`. |
| Firewall | Bloquea DNS públicos sin filtro (Google, Cloudflare 1.1.1.1, Quad9, OpenDNS, AdGuard, NextDNS…) y DNS sobre TLS/QUIC (puerto 853). |
| Apps bloqueadas | Protección › Bloqueo de apps: programas o juegos siempre o solo de noche. Mientras hay alguno activo, el guardián vigila ~50 s de cada minuto y los cierra en ~3 s con un aviso (`msg.exe`). Nunca cierra Explorer, Focus ni procesos del sistema. |
| Modo concentración (v4) | La app escribe `focus` en settings.json: `id`, `end`, `strict`, `domains`, `allow`, `apps`, `pausedUntil`. El guardián lo aplica con el hosts (dominio, `www.` y `m.`, salvo los que tienen excepciones), `URLBlocklist`/`URLAllowlist` de Chrome, Edge y Brave (v6: tras cambiarlas llama a `RefreshPolicyEx` para que los navegadores abiertos las relean al momento), `WebsiteFilter` de Firefox (v8, patrones `*://*.dominio/*`; Firefox lo lee al arrancar), el cierre de apps y (v5) de los programas en carpetas de juegos. Revisa settings.json cada 3 s, así que inicio, pausa y fin se aplican enseguida. Funciona aunque la protección esté apagada. Las sesiones **estrictas** se copian en state.json: no se pueden acortar, vaciar ni reemplazar, duran como máximo 12 h, solo aceptan pausas de hasta 30 min y bloquean la desinstalación hasta su fin. |
| Avisos de manipulación (v7) | Si la protección ya estaba aplicada y el guardián tiene que reparar DNS, reglas de navegadores o firewall, o su bloque de hosts no coincide con la huella que guardó (`hostsHash` en state.json), lo anota en `tamper` (status.json; máximo 20, el mismo tipo no se repite en 10 min). La app avisa con una notificación y lo muestra en Protección; también avisa si el guardián lleva más de 10 min sin ejecutarse (tras 3 min con la app despierta, por si el PC acaba de salir de suspensión). En Android se avisa si el escudo de accesibilidad se apaga sin la espera. |

**Espera de 45 min:** la app (sin privilegios) solo puede escribir `C:\ProgramData\FocusApp\user\settings.json`. El guardián mide la espera con su propio reloj (`state.json`, solo SYSTEM/Administradores), así que editar fechas a mano no la acorta. Al confirmar, la quita en ≤1 min. Con la protección apagada aparece *Quitar Focus Guard del sistema*.

**Bandeja del sistema:** Focus vive junto al reloj. Clic en el icono: la ventana se despliega abajo a la derecha (en la pantalla del cursor) y se esconde al hacer clic fuera; clic derecho: Abrir, SOS, Salir. Cerrar la ventana solo la esconde. Arranca con Windows con `--tray` (Ajustes › Windows › Iniciar con Windows; clave `HKCU\...\Run\Focus`). Una sola instancia: abrir Focus otra vez muestra la ventana existente.

**También en Windows:** recordatorios con notificaciones del sistema (se programan los próximos 14 días al abrir Focus), y bloqueo de la app con Windows Hello. Si hay una versión nueva del guardián, Protección muestra *Actualizar Focus Guard*.

**Compilar:** requiere Modo de desarrollador, NuGet en el PATH (`C:\src\nuget`) y el componente ATL de Visual Studio Build Tools.

**Instalador:** `powershell -ExecutionPolicy Bypass -File tool\build_windows_installer.ps1` genera `dist\Focus-Setup-<versión>.exe` (Inno Setup, `installer\focus.iss`). Instala en Archivos de programa (requiere administrador), crea el acceso en el menú Inicio y, al desinstalar, quita Focus Guard y el inicio automático. **Con la protección activa la desinstalación se niega** (si no, sería una forma de saltarse la espera). El instalador no está firmado: SmartScreen mostrará "Windows protegió tu PC" › *Más información* › *Ejecutar de todas formas*.

**Limitación:** eres administrador de tu PC; alguien decidido puede borrar la tarea. Si eso pasa, Focus muestra "Focus Guard dejó de funcionar". No hay detección de palabras (escudo de accesibilidad) en Windows.

**Probar el guardián sin tocar la red:** `. .\assets\windows\guard.ps1 -LibraryOnly` carga las funciones; `Invoke-Guard` acepta una hora simulada.

## Mi Rutina (pestaña Cuerpo)

Mi Rutina sigue siendo su propio proyecto (`../Mi Rutina Project`). Focus guarda una copia en
`assets/rutina/`, recoloreada con los tonos de Focus. Cuando mejores Mi Rutina, actualiza la copia con:

```bash
python tool/sync_rutina.py
```

Se muestra con un navegador interno desde `https://appassets.androidplatform.net/…` (sin internet).
Focus no modifica su código: escucha cada vez que guarda sus datos (`localStorage`) para leer
entrenamientos, agua y proteína.

**Pasar tus datos actuales**: en la Mi Rutina que tienes instalada desde Chrome → Progreso →
*💾 Guardar copia* (guárdala en Drive o en el teléfono); luego en Focus → Cuerpo → Progreso → *📂 Restaurar copia*.

## Estructura

```
lib/
  main.dart                  arranque
  state/app_state.dart       racha, recaídas, espera obligatoria, dominios
  services/blocker_service.dart  puente Flutter ⇄ nativo
  screens/                   inicio, SOS, protección, progreso
  data/quotes.dart           frases y acciones anti-impulso
android/app/src/main/kotlin/com/focusapp/focus_app/
  BlockerVpnService.kt       VPN DNS local
  DnsPacket.kt               lectura/escritura de paquetes DNS
  Blocklist.kt               lista local + anti-DoH
  BootReceiver.kt            reactivación al reiniciar
  MainActivity.kt            canal de métodos con Flutter
```

## Modo concentración en Android

`FocusController.nativePayload()` pasa a `FocusMode.kt` (canal `setFocusSession`) la sesión entera: ventanas de trabajo (`windows`, en ms; `e = -1` sin límite), `pausedUntil`, dominios, excepciones, paquetes y `games`. Desde ahí se aplica aunque Focus esté cerrado: la VPN responde NXDOMAIN a los dominios de la sesión (salvo los que tienen una excepción dentro, como youtube.com, que se frenan en la barra del navegador); el escudo de accesibilidad manda al inicio con un aviso al abrir una app de la sesión o un juego (`ApplicationInfo.CATEGORY_GAME`); y una notificación fija con cuenta atrás cambia sola entre concentración, descanso y pausa con alarmas exactas en cada cambio (se reprograma al reiniciar).

## Vigilante de la VPN (Android)

Algunas capas (XOS de Infinix/Tecno, MIUI, ColorOS…) matan el servicio VPN. `VpnWatchdog.kt` lo comprueba con una alarma exacta cada 10 min (se programa al iniciar o parar la VPN y al reiniciar) y en los eventos del escudo de accesibilidad (como mucho una vez por minuto). Si la protección debería estar activa y la VPN no corre, la vuelve a encender si el permiso sigue concedido (`VpnService.prepare() == null`) y suma el reinicio; si no puede, notifica "La protección se apagó" (id 1005). `getStatus` devuelve `batteryOk`, `restarts` y `maker`; Protección muestra la tarjeta de batería e inicio automático (`openAutostart` abre Phone Master en Transsion o la pantalla del fabricante, con la información de la app como respaldo). El escudo ya no frena la pantalla "VPN siempre activa": activarla ayuda.

## Sueño (Android)

`SleepController` (`lib/state/sleep.dart`) guarda el horario y aplica la regla de la espera: `SleepSettings.isWeaker` decide si un cambio relaja el horario (apagar, acostarse o levantarse más tarde, quitar días, permitir apps) y entonces queda pendiente 45 min más 10 para confirmarlo. Lo aprobado va a `SleepMode.kt` (canal `setSleepConfig`):

- **Modo noche**: la noche que termina en la próxima alarma (`nextWake`). El escudo manda al inicio con un aviso al abrir cualquier app con icono que no sea lo esencial (inicio, marcador y SMS predeterminados, teclado, reloj, Ajustes) ni esté en `allow`. Notificación 30 min antes y fija durante la noche.
- **Despertador**: `setAlarmClock` → `SleepReceiver` → `WakeAlarmService` (servicio en primer plano `specialUse`): tono de alarma en bucle, volumen de alarma al máximo cada 2 s, vibración y notificación a pantalla completa que abre `MainActivity` encima del bloqueo (`showOverLock`). Mientras suena, el escudo devuelve a Focus desde cualquier otra app. Se apaga con `submitWakeCode` (contenido del QR o código de respaldo); 5 min después suena otra vez para "Estoy despierto". Sin respuesta, para a los 30 min y cuenta como no cumplida. Si el teléfono se reinicia mientras suena, vuelve a sonar.
- **Registro**: una entrada por mañana (alarma, apagado, confirmación, intentos de abrir apps esa noche); `getSleepState` lo devuelve junto con el estado.

El QR (`qr_flutter`) se guarda como PNG para imprimir y se escanea con `mobile_scanner` (ML Kit incluido en la APK, funciona sin internet).

## Pasos (Android)

`Steps.kt` lee `TYPE_STEP_COUNTER` (total desde que se encendió el teléfono) cada ~15 min con una alarma inexacta (`StepsReceiver`), a las 23:59:30, al reiniciar, desde el escudo (cada 5 min como mucho) y al abrir la app (`getSteps`), y suma la diferencia al día en curso (`days`, JSON fecha -> pasos, 120 días). Si el contador baja es que se reinició el teléfono. La prueba de 100 pasos usa `TYPE_STEP_DETECTOR` en vivo (`startLiveSteps` / `liveSteps`). Permiso `ACTIVITY_RECOGNITION`. En Dart, `StepsController` guarda la meta y el largo de paso (por defecto 41 % de la altura de Mi Rutina) y calcula kilómetros y racha.

