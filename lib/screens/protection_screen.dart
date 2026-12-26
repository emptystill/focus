import 'package:flutter/material.dart';

import '../data/quotes.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'app_block_screen.dart';

class ProtectionScreen extends StatefulWidget {
  const ProtectionScreen({super.key, required this.state});

  final AppState state;

  @override
  State<ProtectionScreen> createState() => _ProtectionScreenState();
}

class _ProtectionScreenState extends State<ProtectionScreen> {
  final _domainController = TextEditingController();
  final _keywordController = TextEditingController();
  bool _busy = false;

  AppState get state => widget.state;

  @override
  void dispose() {
    _domainController.dispose();
    _keywordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = state.status;
    final windows = state.blocker.isWindows;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text('Protección', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          if (!status.isSupported)
            _unsupportedCard(theme)
          else ...[
            _statusCard(theme),
            const SizedBox(height: 12),
            if (status.disabling) _disablingCard(theme),
            if (status.isActive && !status.disabling && state.disablePending) _disableCountdown(theme),
            if (status.isActive && !status.disabling && !state.disablePending)
              OutlinedButton.icon(
                icon: const Icon(Icons.timer_outlined),
                label: Text('Desactivar (espera de ${AppState.disableDelay.inMinutes} min)'),
                onPressed: _askDisable,
              ),
            if (!status.isActive)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.shield),
                label: Text(status.interrupted ? 'Reactivar protección' : 'Activar protección'),
                onPressed: _busy ? null : _enable,
              ),
            if (windows && !status.isActive)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'La primera vez Windows te pedirá permiso de administrador para instalar Focus Guard.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            const SizedBox(height: 20),
            if (windows) ...[
              if (status.guardOutdated) ...[_updateCard(theme), const SizedBox(height: 8)],
              if (state.recentTamper.isNotEmpty) ...[_tamperCard(theme), const SizedBox(height: 8)],
              _appBlockCard(),
              const SizedBox(height: 8),
              _windowsCard(theme),
            ] else ...[
              if (_showBatteryCard) ...[_batteryCard(theme), const SizedBox(height: 8)],
              _guardCard(theme),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.apps_outage_outlined),
                  title: const Text('Bloqueo de apps y horario nocturno'),
                  subtitle: Text(
                    state.blockedApps.isEmpty
                        ? 'Bloquea apps concretas siempre o solo de noche.'
                        : '${state.blockedApps.length} apps bloqueadas',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => AppBlockScreen(state: state)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _keywordsCard(theme),
              const SizedBox(height: 20),
              _tipsCard(theme),
            ],
          ],
          const SizedBox(height: 20),
          _customDomains(theme),
        ],
      ),
    );
  }

  Widget _unsupportedCard(ThemeData theme) {
    return const Card(
      child: ListTile(
        contentPadding: EdgeInsets.all(18),
        leading: Icon(Icons.construction_outlined),
        title: Text('Bloqueo en esta plataforma: próximamente'),
        subtitle: Text(
          'El bloqueo ya funciona en Android. En Windows llegará en la siguiente fase. '
          'Mientras tanto puedes usar tu racha, el modo SOS y tu progreso.',
        ),
      ),
    );
  }

  Widget _statusCard(ThemeData theme) {
    final status = state.status;
    final active = status.isActive;
    final color = active ? kSuccess : kDanger;
    final String subtitle;
    if (active && state.blocker.isWindows) {
      subtitle = 'Contenido explícito bloqueado en este PC: DNS filtrado y búsqueda segura '
          'en Chrome, Edge y Brave.';
    } else if (active) {
      subtitle = 'Contenido explícito bloqueado en todo el teléfono.\n'
          '${status.blockedCount} intentos de acceso bloqueados hasta ahora.';
    } else if (status.interrupted && state.blocker.isWindows) {
      subtitle = 'Focus Guard dejó de funcionar (alguien detuvo o borró la tarea del sistema). Vuelve a activarla.';
    } else if (status.interrupted) {
      final when = status.revokedAt;
      subtitle = 'Se apagó desde fuera de Focus'
          '${when != null ? ' (${formatDateTime(when)})' : ''}. Vuelve a activarla.';
    } else {
      subtitle = state.blocker.isWindows
          ? 'Activa la protección para bloquear el contenido explícito en este PC.'
          : 'Activa la protección para bloquear sitios y apps de contenido explícito.';
    }
    return Card(
      color: color.withAlpha(35),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(active ? Icons.verified_user : Icons.gpp_maybe_outlined, size: 44, color: color),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(active ? 'Protección activa' : 'Protección apagada',
                      style: theme.textTheme.titleLarge?.copyWith(color: color, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(subtitle),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _disableCountdown(ThemeData theme) {
    final ready = state.canConfirmDisable;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              ready ? 'La espera terminó' : 'Desactivación en espera',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              ready ? formatCountdown(state.confirmWindowRemaining) : formatCountdown(state.disableRemaining),
              style: theme.textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: state.disableProgress),
            const SizedBox(height: 14),
            Text(
              ready
                  ? 'Si aún quieres desactivarla, tienes unos minutos para confirmarlo. '
                      'Si no haces nada, la protección sigue activa.'
                  : 'Mientras esperas: ¿de verdad lo necesitas o es un impulso? Casi siempre las ganas pasan antes que este reloj.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              quoteOfTheDay(state.now),
              textAlign: TextAlign.center,
              style:
                  theme.textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: kSuccess, foregroundColor: Colors.black),
              icon: const Icon(Icons.shield),
              label: const Text('Mantener la protección'),
              onPressed: () async {
                await state.cancelDisable();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('¡Gran decisión! Cuenta como tentación superada.')),
                  );
                }
              },
            ),
            if (ready) ...[
              const SizedBox(height: 8),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: kDanger),
                onPressed: () => state.confirmDisable(),
                child: const Text('Desactivar ahora'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _appBlockCard() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.apps_outage_outlined),
        title: const Text('Bloqueo de apps y horario nocturno'),
        subtitle: Text(
          state.blockedApps.isEmpty
              ? 'Bloquea programas o juegos siempre o solo de noche.'
              : '${state.blockedApps.length} apps bloqueadas',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppBlockScreen(state: state))),
      ),
    );
  }

  Widget _updateCard(ThemeData theme) {
    return Card(
      color: theme.colorScheme.primaryContainer,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(18, 8, 12, 8),
        leading: const Icon(Icons.system_update_alt),
        title: const Text('Actualiza Focus Guard'),
        subtitle: const Text('Hay mejoras en la protección. Windows pedirá permiso de administrador.'),
        trailing: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : FilledButton(onPressed: _updateGuard, child: const Text('Actualizar')),
      ),
    );
  }

  /// Lo que Focus Guard tuvo que reparar en los últimos 7 días.
  Widget _tamperCard(ThemeData theme) {
    final items = state.recentTamper.take(5).toList();
    String when(DateTime at) {
      final l = at.toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      return '${two(l.day)}/${two(l.month)} ${two(l.hour)}:${two(l.minute)}';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.gpp_maybe_outlined, color: theme.colorScheme.tertiary),
                const SizedBox(width: 10),
                Expanded(child: Text('Cambios reparados', style: theme.textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Alguien cambió la protección y Focus Guard la volvió a poner (últimos 7 días).',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            for (final t in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    SizedBox(
                      width: 92,
                      child: Text(when(t.at),
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                    ),
                    Expanded(child: Text(t.label, style: theme.textTheme.bodyMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _updateGuard() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final ok = await state.blocker.windows.update();
    await state.refreshStatus();
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(
      SnackBar(content: Text(ok ? '✅ Focus Guard actualizado' : 'No se pudo actualizar (¿cancelaste el permiso?).')),
    );
  }

  Widget _disablingCard(ThemeData theme) {
    return const Card(
      child: ListTile(
        contentPadding: EdgeInsets.all(18),
        leading: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
        title: Text('Desactivando…'),
        subtitle: Text('Focus Guard quitará la protección en menos de un minuto.'),
      ),
    );
  }

  /// Windows: qué hace Focus Guard, consejos y desinstalar (solo con la protección apagada).
  Widget _windowsCard(ThemeData theme) {
    final status = state.status;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cómo protege Focus este PC', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              '• DNS filtrado en todas tus conexiones (Wi‑Fi y cable).\n'
              '• Chrome, Edge y Brave sin "DNS seguro", con búsqueda segura.\n'
              '• Firewall: bloquea los DNS públicos que no filtran.\n'
              '• Si cambias algo a mano, Focus Guard lo vuelve a poner en un minuto.',
            ),
            const SizedBox(height: 12),
            Text('Ten en cuenta', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            const Text(
              'Cierra y vuelve a abrir tus navegadores una vez para que tomen las reglas. '
              'Verás "Administrado por tu organización": son las reglas de Focus.',
            ),
            if (status.issues.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Algunas reglas no se aplicaron:', style: theme.textTheme.titleSmall?.copyWith(color: kDanger)),
              const SizedBox(height: 4),
              for (final e in status.issues.take(3))
                Text(e, style: theme.textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
            if (!status.isActive && !status.disabling) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Quitar Focus Guard del sistema'),
                  onPressed: _uninstallWindows,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _uninstallWindows() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await state.blocker.windows.uninstall();
    await state.refreshStatus();
    messenger.showSnackBar(
      SnackBar(
          content: Text(ok ? 'Focus Guard se quitó del sistema.' : 'No se pudo quitar (¿cancelaste el permiso?).')),
    );
  }

  Widget _tipsCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hazla más difícil de saltar', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'En Ajustes › Red › VPN › Focus (⚙️) activa "VPN siempre activa".\n'
              'Así Android vuelve a encender la protección solo.\n\n'
              '⚠️ Deja DESACTIVADO "Bloquear conexiones sin VPN": Focus sólo filtra DNS '
              'y esa opción cortaría todo tu internet.\n\n'
              'En "DNS privado" elige "Automático" o "Desactivado".',
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.settings_outlined),
                label: const Text('Abrir ajustes de VPN'),
                onPressed: () => state.blocker.openVpnSettings(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Android: el ahorro de batería de algunos fabricantes cierra la VPN.
  bool get _showBatteryCard => state.showBatteryCard;

  Widget _batteryCard(ThemeData theme) {
    final s = state.status;
    final transsion = const {'infinix', 'tecno', 'itel'}.contains(s.maker);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    Widget step(String n, String text, {String? button, VoidCallback? onPressed, bool done = false}) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 26,
                child: done
                    ? const Icon(Icons.check_circle, size: 20, color: kSuccess)
                    : Text(n, style: theme.textTheme.titleSmall),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(text),
                    if (button != null && !done)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: FilledButton.tonal(onPressed: onPressed, child: Text(button)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.battery_alert_outlined, color: theme.colorScheme.tertiary),
                const SizedBox(width: 10),
                Expanded(child: Text('Que el teléfono no apague Focus', style: theme.textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              s.vpnRestarts > 0
                  ? 'Tu teléfono cerró la protección ${s.vpnRestarts} ${s.vpnRestarts == 1 ? 'vez' : 'veces'} y Focus la volvió a encender. '
                      'Estos ajustes evitan que la cierre.'
                  : 'Algunos teléfonos cierran las apps en segundo plano para ahorrar batería, también la protección. '
                      'Focus la vuelve a encender sola, pero estos ajustes evitan que se apague.',
              style: muted,
            ),
            step('1', 'Quita el ahorro de batería para Focus.',
                button: 'Permitir', onPressed: state.blocker.requestIgnoreBattery, done: s.batteryOk),
            step(
              '2',
              transsion
                  ? 'En Phone Master › Inicio automático, activa Focus.'
                  : 'Activa el inicio automático de Focus (si tu teléfono lo tiene).',
              button: 'Abrir',
              onPressed: () async {
                final found = await state.blocker.openAutostart();
                if (!found && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Busca "Batería" o "Inicio automático" en la información de la app.'),
                  ));
                }
              },
            ),
            step('3', 'En Recientes, mantén pulsado Focus y toca el candado para que no se cierre.'),
            step('4', 'Ajustes › Red › VPN › ⚙ junto a Focus › activa "VPN siempre activa". '
                'No actives "Bloquear conexiones sin VPN": te dejaría sin internet.'),
            if (s.batteryOk)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: state.dismissBatteryCard, child: const Text('Ya lo hice')),
              ),
          ],
        ),
      ),
    );
  }

  Widget _guardCard(ThemeData theme) {
    final on = state.status.guardEnabled;
    final color = on ? kSuccess : kSos;
    return Card(
      color: color.withAlpha(30),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(on ? Icons.security : Icons.security_outlined, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    on ? 'Escudo avanzado activo' : 'Escudo avanzado desactivado',
                    style: theme.textTheme.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '• Detecta búsquedas explícitas en cualquier app (Google, X, Reddit…).\n'
              '• Bloquea las apps que elijas, siempre o de noche.\n'
              '• Impide quitar la VPN o desinstalar Focus sin la espera de 45 min.',
            ),
            if (!on) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.security),
                label: const Text('Activar escudo avanzado'),
                onPressed: _showGuardSetup,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showGuardSetup() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Activar escudo avanzado'),
        content: const SingleChildScrollView(
          child: Text(
            'Android protege este permiso en las apps instaladas fuera de la Play Store, así que son 3 pasos:\n\n'
            '0️⃣ Antes de nada: en Info de la app › Batería, elige "Sin restricciones". '
            'Con el escudo activo esa pantalla quedará protegida.\n\n'
            '1️⃣ En Info de la app, toca ⋮ (arriba a la derecha) › "Permitir ajustes restringidos". '
            'Si no aparece, haz primero el paso 2: Android lo mostrará tras el primer intento.\n\n'
            '2️⃣ En Accesibilidad › Apps descargadas › Focus, activa "Usar Focus" y acepta.\n\n'
            'Focus no guarda ni envía nada de lo que escribes: solo lo compara en tu teléfono.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => state.blocker.openAppInfo(),
            child: const Text('Info de la app'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              state.blocker.openAccessibilitySettings();
            },
            child: const Text('Abrir Accesibilidad'),
          ),
        ],
      ),
    );
  }

  Widget _keywordsCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Mis palabras bloqueadas', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Focus ya detecta los términos explícitos más comunes. Añade palabras, nombres o '
              'búsquedas que sean un detonante para ti. Por tu seguridad, una vez guardadas '
              'no se pueden ver, editar ni borrar.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _keywordController,
                    decoration: const InputDecoration(hintText: 'palabra o frase', isDense: true),
                    onSubmitted: (_) => _addKeyword(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(onPressed: _addKeyword, icon: const Icon(Icons.add)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.lock_outline, size: 18),
                const SizedBox(width: 6),
                Text(
                  switch (state.customKeywords.length) {
                    0 => 'Aún no has guardado palabras.',
                    1 => '1 palabra guardada y oculta',
                    final n => '$n palabras guardadas y ocultas',
                  },
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addKeyword() async {
    final word = _keywordController.text.trim();
    if (word.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe al menos 3 letras.')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Guardar esta palabra?'),
        content: Text(
          '"$word"\n\n'
          'Una vez guardada no podrás verla, editarla ni borrarla. Se bloqueará como palabra o '
          'frase completa en búsquedas y barras de direcciones.\n\n'
          'Revisa que esté bien escrita y que no sea una palabra de uso diario.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Corregir')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar para siempre')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await state.addKeyword(word);
    if (!mounted) return;
    _keywordController.clear();
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Palabra guardada y oculta. 🔒')),
    );
  }

  Widget _customDomains(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sitios que quiero bloquear', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Añade cualquier sitio o app que te haga caer (también redes sociales). Se bloquean sus subdominios.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _domainController,
                    decoration: const InputDecoration(hintText: 'ejemplo.com', isDense: true),
                    keyboardType: TextInputType.url,
                    onSubmitted: (_) => _addDomain(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(onPressed: _addDomain, icon: const Icon(Icons.add)),
              ],
            ),
            const SizedBox(height: 8),
            for (final d in state.customDomains)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.block, size: 20),
                title: Text(d),
                // Quitar un sitio también pasa por confirmación, para no hacerlo por impulso.
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => _confirmRemoveDomain(d),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _enable() async {
    setState(() => _busy = true);
    final ok = await state.enableProtection();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(state.blocker.isWindows
              ? 'Necesitas aceptar el permiso de administrador para instalar Focus Guard.'
              : 'Necesitas aceptar el permiso de VPN para activar el filtro.'),
        ),
      );
    }
  }

  Future<void> _askDisable() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Seguro?'),
        content: Text(
          'Para desactivar la protección tendrás que esperar ${AppState.disableDelay.inMinutes} minutos. '
          'Si es un impulso, pasará antes. Mientras tanto puedes usar el modo SOS.',
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Mejor no')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Empezar espera')),
        ],
      ),
    );
    if (ok == true) await state.requestDisable();
  }

  Future<void> _addDomain() async {
    final ok = await state.addCustomDomain(_domainController.text);
    if (!mounted) return;
    if (ok) {
      _domainController.clear();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe un dominio válido, por ejemplo: ejemplo.com')),
      );
    }
  }

  Future<void> _confirmRemoveDomain(String domain) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Quitar $domain?'),
        content: const Text('Si lo añadiste es porque te afectaba. ¿Seguro que quieres desbloquearlo?'),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Mantener bloqueado')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Quitar')),
        ],
      ),
    );
    if (ok == true) await state.removeCustomDomain(domain);
  }
}
