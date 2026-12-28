# Focus

App **gratuita y de código abierto** para Android y Windows que **bloquea el contenido sexual explícito** y te ayuda a **mantener tu racha**: modo SOS para los momentos difíciles, tus razones a la vista, revisión diaria, patrones de riesgo y, en el teléfono, rutinas de gimnasio para cuidar también el cuerpo.

Sin cuentas, sin anuncios y sin servidores propios: tus datos se quedan en tu dispositivo.

## Descargar

👉 **[Última versión](../../releases/latest)**

| Plataforma | Archivo |
|---|---|
| Android 7 o superior | `Focus-x.y.z.apk` |
| Windows 10/11 (64 bits) | `Focus-Setup-x.y.z.exe` |

## Instalar en Android

1. Descarga el `.apk` desde el teléfono y ábrelo. Android pedirá permitir **instalar apps de esta fuente** (el navegador o la app de archivos).
2. **Play Protect** puede avisar de que no reconoce la app (no está en la Play Store y usa VPN y accesibilidad). Toca **Más detalles › Instalar de todas formas**.
3. Abre Focus › **Protección** › **Activar protección** y acepta el permiso de VPN.
4. Recomendado:
   - En **Ajustes › Red › VPN › Focus (⚙️)** activa **"VPN siempre activa"**. Deja **desactivado** "Bloquear conexiones sin VPN": Focus solo filtra DNS y esa opción cortaría todo internet.
   - Si tu teléfono cierra apps para ahorrar batería (Infinix, Tecno, Xiaomi, Oppo, Vivo, Huawei…), sigue la tarjeta **"Que el teléfono no apague Focus"** en Protección: quita el ahorro de batería, activa el inicio automático y fija Focus en Recientes. Si aun así se apaga, Focus vuelve a encender la protección sola o te avisa.
   - En **Ajustes › Red › DNS privado**, elige **"Automático"** o **"Desactivado"**.
   - **Escudo avanzado** (detecta búsquedas explícitas e impide quitar Focus sin la espera): en Android 13 o superior primero ve a **Ajustes › Apps › Focus › ⋮ › Permitir ajustes restringidos**, y luego actívalo desde Focus › Protección.
5. Escribe **tus razones** (Inicio › Mis razones).

Desde la versión 0.3.0, Focus te avisa cuando hay una versión nueva y se actualiza desde la propia app (**Ajustes › Actualizaciones**). La primera vez Android te pedirá permitir que Focus instale apps. Las versiones nuevas se instalan encima sin perder tus datos.

## Instalar en Windows

1. Descarga `Focus-Setup-x.y.z.exe` y ábrelo. Como el instalador no tiene firma digital de pago, Windows mostrará **"Windows protegió tu PC"**: toca **Más información › Ejecutar de todas formas**.
2. Abre Focus (vive en la **bandeja del sistema**, junto al reloj) › **Protección** › **Activar protección** y acepta el permiso de administrador.
3. Cierra y vuelve a abrir tus navegadores una vez para que tomen las reglas.

Para llevar tu racha del teléfono al PC (o al revés): **Ajustes › Copia de seguridad › Guardar copia** en uno y **Restaurar copia** en el otro.

## Qué hace

### Android

| Función | Detalle |
|---|---|
| **Bloqueo en todo el teléfono** | VPN local que solo filtra DNS: funciona en todos los navegadores y apps. No envía tus datos a ningún servidor propio. |
| **Doble filtro** | Lista local (dominios, palabras clave y tus sitios) + DNS familiar gratuito ([CleanBrowsing Adult Filter](https://cleanbrowsing.org/filters/), con Cloudflare 1.1.1.3 de respaldo), que además fuerza la búsqueda segura en Google y Bing. |
| **Anti-evasión** | Bloquea los "DNS seguros" (DoH) de Chrome y Firefox, se reactiva al reiniciar el teléfono y avisa si se apaga desde Ajustes. |
| **Espera obligatoria** | Para desactivar hay que esperar 45 min. Si te arrepientes o no confirmas a tiempo, cuenta como *tentación superada*. |
| **Racha** | Días, horas y minutos limpios, anillo hacia el siguiente hito (1, 3, 7, 14, 21, 30, 60, 90, 180 y 365 días) y mejor racha. |
| **Modo SOS** | Respiración guiada, tu carta y tus razones, una frase y acciones concretas para cortar el impulso. |
| **Mis razones** | Hasta 7 razones con tus palabras (una distinta cada día en Inicio, todas en el SOS) y una carta a ti mismo para leer en el momento de la tentación. |
| **Aviso al bloquear** | Notificación "Focus te protegió" con botón directo al SOS (máximo una cada 3 min). |
| **Huella / PIN** | Bloquea la app al abrirla y tras 30 s en segundo plano. |
| **Widget** | Días limpios y estado de la protección en la pantalla de inicio. |
| **Escudo avanzado** (accesibilidad) | Detecta búsquedas explícitas en cualquier app, bloquea apps (siempre o en horario nocturno) e impide quitar la VPN, el escudo o desinstalar Focus sin la espera de 45 min. |
| **Revisión diaria** | Compromiso por la mañana (con plan si aparecen las ganas) y repaso por la noche: ánimo, energía y ganas de 1 a 5. Recordatorios a la hora que elijas. |
| **Detonantes y patrones** | Al superar una tentación o registrar una recaída marcas qué la provocó. Gráficos por franja horaria y día de la semana, detonantes más frecuentes y promedios de la semana. |
| **Avisos preventivos** | Si una franja (p. ej. domingos 20–24 h) acumula 3 o más momentos difíciles, Focus te avisa 30 min antes. |
| **Cuerpo** (Mi Rutina integrada) | Rutinas de gimnasio, modo Entrenar, nutrición, medidas y fotos. Focus lee tus entrenamientos, agua y proteína: racha física en Inicio, "entrena ahora" en el SOS, actividad en la revisión nocturna y el efecto del ejercicio en tus ganas. |
| **Copia de seguridad** | Ajustes › Copia de seguridad: un archivo `.focus` cifrado con todo Focus y Mi Rutina (con fotos). Restaurar nunca baja la protección: palabras, dominios y apps bloqueadas se suman a las actuales. |
| **Progreso** | Estadísticas, hitos e historial de recaídas con sus detonantes. Las recaídas se registran sin culpa. |
| **Resumen semanal** | Los domingos a las 19:00: tu racha, los 7 días de la semana, tentaciones superadas, recaídas, compromisos y revisiones, ánimo medio, entrenos o tiempo de concentración, comparados con la semana anterior, y tu detonante de la semana. También en Progreso. |
| **Aviso de versión nueva** | Notificación cuando sale una versión nueva (Android revisa cada ~3 h aunque la app esté cerrada; Windows, cada 2 h desde la bandeja). Una sola vez por versión; se apaga con *Buscar actualizaciones automáticamente*. |
| **Pasos** (Inicio y Cuerpo) | Pasos y kilómetros del día con el contador del teléfono (funciona con Focus cerrado), meta diaria, racha, últimos 7 días y en el resumen semanal. El largo del paso sale de tu altura en Mi Rutina o lo pones tú. Incluye una prueba de 100 pasos para ver lo preciso que es tu teléfono donde lo llevas. |
| **Sueño** (Inicio › Sueño) | Eliges hora de dormir, de despertar y los días. **Modo noche**: de la hora de dormir a la de despertar solo funcionan llamadas, mensajes, reloj, Ajustes y las apps que permitas (escudo de accesibilidad). **Despertador con QR**: sin posponer, suena con el volumen de alarma al máximo y solo se apaga escaneando tu código impreso (o su código de respaldo); 5 min después pregunta "¿Sigues despierto?". Relajar el horario tiene la espera de 45 min. Registro de tus mañanas y racha despertando a tiempo. |
| **Modo concentración** (pestaña Enfoque) | Igual que en Windows: tiempo fijo, Pomodoro o sin límite, sesiones estrictas y pausa para emergencias. Bloquea las apps de cada grupo y **cualquier app que el teléfono marque como juego** (escudo de accesibilidad) y los sitios (VPN de la protección; en los navegadores conocidos, también sin ella). Sigue aunque cierres Focus: una notificación muestra la cuenta atrás y pasa sola a los descansos. YouTube Music sigue permitido. |

### Windows

- **Focus Guard**: DNS filtrado en todas tus conexiones, Chrome/Edge/Brave sin "DNS seguro" y con búsqueda segura (YouTube funciona normal, con comentarios), firewall contra DNS públicos sin filtro y tus dominios bloqueados. Si algo se cambia a mano, se vuelve a aplicar en un minuto.
- **Bloqueo de apps y juegos** siempre o en horario nocturno.
- **Modo concentración** (pestaña Enfoque, con temporizador flotante siempre visible): cuando trabajas, dibujas o estudias, bloquea redes sociales, YouTube y streaming (YouTube Music sigue permitido), juegos, chats, noticias y compras, más tus propios sitios y apps. Solo mientras dura la sesión. Tiempo fijo, Pomodoro o sin límite; pausa para emergencias; y sesiones **estrictas** que no se pueden terminar antes (la pausa, de 30 min como máximo, se suma al final). Al terminar suena una **alarma** hasta que la detienes (se puede apagar).
- **Misma espera de 45 min** para desactivar, medida por el propio guardián del sistema. Con la protección activa tampoco se puede desinstalar.
- Racha, SOS, Mis razones, revisión diaria, patrones, recordatorios, Windows Hello y copia de seguridad.

## Privacidad

- No hay cuentas ni servidores de Focus. Todo se guarda en tu dispositivo.
- Para buscar actualizaciones, Focus consulta la página pública de versiones en GitHub cada 2 o 3 horas (se puede apagar en Ajustes). No envía ningún dato tuyo.
- Para filtrar, las consultas DNS (los nombres de los sitios que visitas, no su contenido) van a [CleanBrowsing](https://cleanbrowsing.org/) (filtro "Adult") y, de respaldo, a Cloudflare 1.1.1.3. Son servicios gratuitos de terceros con sus propias políticas de privacidad.
- Las palabras clave que añades al escudo se guardan ocultas: la app no permite verlas, editarlas ni borrarlas.

## Limitaciones (honestas)

- El filtro trabaja por **dominio**: bloquea sitios enteros, no publicaciones concretas dentro de redes como X/Twitter o Reddit. Si una red te hace caer, bloquéala entera.
- Quien es dueño del dispositivo puede, con decisión y conocimientos, quitar la protección. Focus no busca ser imposible de saltar, sino que la decisión sea **consciente y no impulsiva**: la espera de 45 min, los avisos y la motivación están para eso.
- Android: el escudo avanzado no funciona en modo seguro, y una VPN de terceros reemplaza a Focus (Android solo permite una VPN a la vez).
- Windows: no hay detección de palabras clave en cualquier app.
- El código es público, incluida la forma en que se cifran las copias de seguridad. El cifrado evita leerlas o editarlas a mano, pero no es una caja fuerte.

## Licencia

[GPL-3.0](LICENSE): puedes usar, estudiar, modificar y compartir Focus, siempre que las versiones modificadas también sean libres. Componentes de terceros: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

¿Quieres compilarla o contribuir? Mira [docs/DESARROLLO.md](docs/DESARROLLO.md).
