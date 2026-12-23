import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/services/blocker_service.dart';
import 'package:focus_app/state/focus_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late FocusController focus;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    focus = FocusController(await SharedPreferences.getInstance(), BlockerService());
  });

  tearDown(() => focus.dispose());

  test('las pruebas no tocan el guardián real', () {
    expect(BlockerService().isWindows, isFalse);
  });

  test('Pomodoro: 4 bloques con 3 descansos', () async {
    await focus.start(mode: FocusMode.pomodoro, cycles: 4);
    final s = focus.session!;
    expect(s.phases.where((p) => p.work).length, 4);
    expect(s.phases.where((p) => !p.work).length, 3);
    expect(focus.workBlock, 1);
    final total = s.phases.last.end!.difference(s.phases.first.start);
    expect(total, const Duration(minutes: 4 * 25 + 3 * 5));
  });

  test('YouTube bloqueado pero YouTube Music permitido', () async {
    await focus.start(mode: FocusMode.timer, minutes: 50);
    final p = focus.guardPayload()!;
    expect(p['domains'], contains('youtube.com'));
    expect(p['allow'], contains('music.youtube.com'));
    expect(p['apps'], contains('discord.exe'));
    expect(p['paths'], contains(r'\steamapps\common\'));
    expect(p['pathExceptions'], contains(r'\steamapps\common\wallpaper_engine\'));
    expect(p['strict'], isFalse);
  });

  test('solo YouTube tiene excepciones: el resto se bloquea también en hosts', () async {
    await focus.start(mode: FocusMode.timer, minutes: 50);
    final p = focus.guardPayload()!;
    final domains = List<String>.from(p['domains'] as List);
    final allow = List<String>.from(p['allow'] as List);
    expect(domains, containsAll(['amazon.com', 'amazon.com.mx', 'mercadolibre.com.co']));
    // El guardián no pone en hosts un dominio con un subdominio permitido.
    final soft = domains.where((d) => allow.any((a) => a.endsWith('.$d'))).toList();
    expect(soft, ['youtube.com']);
  });

  test('sesión estricta: no se puede terminar y la pausa máxima es 30 min', () async {
    await focus.start(mode: FocusMode.timer, minutes: 50, strict: true);
    final endBefore = focus.session!.phases.first.end!;
    expect(await focus.stop(), isFalse);
    expect(focus.active, isTrue);
    await focus.pause(const Duration(hours: 2));
    final s = focus.session!;
    expect(s.pausedUntil!.difference(s.pausedAt!), const Duration(minutes: 30));
    // La pausa se suma al final, y el guardián la recibe.
    expect(s.phases.first.end!.difference(endBefore), const Duration(minutes: 30));
    expect(focus.guardPayload()!['pausedUntil'], isNotNull);
    expect(focus.remaining!.inMinutes, inInclusiveRange(49, 50));
    // Reanudar antes no acorta una sesión estricta.
    await focus.resume();
    expect(focus.session!.phases.first.end!.difference(endBefore), const Duration(minutes: 30));
  });

  test('sesión normal: la pausa conserva el tiempo restante', () async {
    await focus.start(mode: FocusMode.timer, minutes: 50);
    final endBefore = focus.session!.phases.first.end!;
    await focus.pause(null); // hasta que la reanude
    expect(focus.paused, isTrue);
    expect(focus.guardPayload()!['pausedUntil'], isNotNull);
    await focus.resume();
    // Pausa de ~0 s: el fin casi no se mueve.
    expect(focus.session!.phases.first.end!.difference(endBefore).inSeconds.abs(), lessThan(2));
    expect(focus.guardPayload()!.containsKey('pausedUntil'), isFalse);
    expect(await focus.stop(), isTrue);
    expect(focus.active, isFalse);
    expect(focus.lastResult!.completed, isFalse);
  });

  test('sin límite nunca es estricta', () async {
    await focus.start(mode: FocusMode.open, strict: true);
    expect(focus.session!.strict, isFalse);
    expect(focus.remaining, isNull);
    expect(focus.guardPayload()!['end'], isNull);
  });

  test('descanso: el guardián no bloquea y se puede saltar', () async {
    await focus.start(mode: FocusMode.pomodoro, cycles: 2);
    final s = focus.session!;
    // Simula que el primer bloque ya terminó.
    final now = DateTime.now();
    s.phases[0].end = now.subtract(const Duration(seconds: 1));
    s.phases[1].start = s.phases[0].end!;
    expect(focus.onBreak, isTrue);
    expect(focus.guardPayload(), isNull);
    await focus.skipBreak();
    expect(focus.onBreak, isFalse);
    expect(focus.workBlock, 2);
  });

  test('los grupos desactivados no se bloquean', () async {
    await focus.setGroup('video', false);
    await focus.addDomain('ejemplo.com');
    final l = focus.blockList;
    expect(l.domains, isNot(contains('youtube.com')));
    expect(l.domains, contains('ejemplo.com'));
    expect(l.domains, contains('instagram.com'));
  });
}
