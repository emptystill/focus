import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/services/blocker_service.dart';
import 'package:focus_app/state/focus_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Registra los avisos en vez de mostrarlos.
class _RecordingBlocker extends BlockerService {
  final completed = <bool>[];
  List<FocusNotice> notices = [];

  @override
  Future<void> focusCompleted({required bool alarm}) async => completed.add(alarm);

  @override
  Future<void> setFocusNotices(List<FocusNotice> list) async => notices = list;
}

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

  test('Android: la sesión entera con sus ventanas, apps y juegos', () async {
    await focus.start(mode: FocusMode.pomodoro, cycles: 4);
    final p = focus.nativePayload()!;
    final windows = (p['windows'] as List).cast<Map<String, dynamic>>();
    expect(windows, hasLength(4), reason: 'los descansos no bloquean');
    expect(windows.first['e'] - windows.first['s'], const Duration(minutes: 25).inMilliseconds);
    expect(p['packages'], containsAll(['com.instagram.android', 'com.google.android.youtube', 'com.discord']));
    expect(p['packages'], isNot(contains('com.google.android.apps.youtube.music')));
    expect(p['games'], isTrue);
    expect(p['allow'], contains('music.youtube.com'));
    expect(p.containsKey('pausedUntil'), isFalse);

    await focus.pause(const Duration(minutes: 10));
    final paused = focus.nativePayload()!;
    final until = DateTime.fromMillisecondsSinceEpoch(paused['pausedUntil'] as int);
    expect(until.difference(DateTime.now()).inMinutes, inInclusiveRange(9, 10));
  });

  test('alarma al terminar: activada por defecto y se puede apagar', () async {
    expect(focus.alarmOnEnd, isTrue);
    await focus.start(mode: FocusMode.timer, minutes: 25);
    expect(focus.nativePayload()!['alarm'], isTrue);
    await focus.setAlarmOnEnd(false);
    expect(focus.nativePayload()!['alarm'], isFalse);
  });

  test('al acabarse el tiempo la alarma sale al momento (no depende del aviso programado)', () async {
    final blocker = _RecordingBlocker();
    final f = FocusController(await SharedPreferences.getInstance(), blocker);
    addTearDown(f.dispose);
    await f.start(mode: FocusMode.timer, minutes: 10);
    final done = blocker.notices.singleWhere((n) => n.alarm);
    expect(done.at.isAfter(f.session!.phases.single.end!), isTrue, reason: 'respaldo unos segundos después');

    f.session!.phases.single.end = DateTime.now().subtract(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    expect(f.active, isFalse);
    expect(blocker.completed, [true]);
    expect(f.lastResult?.completed, isTrue);
  });

  test('terminar a mano no hace sonar la alarma', () async {
    final blocker = _RecordingBlocker();
    final f = FocusController(await SharedPreferences.getInstance(), blocker);
    addTearDown(f.dispose);
    await f.start(mode: FocusMode.timer, minutes: 10);
    expect(await f.stop(), isTrue);
    expect(blocker.completed, isEmpty);
  });

  test('Windows: alarma elegida entre las 10 del sistema', () async {
    expect(focus.windowsAlarmSound, 1);
    await focus.setWindowsAlarmSound(7);
    expect(focus.windowsAlarmSound, 7);
    await focus.setWindowsAlarmSound(42);
    expect(focus.windowsAlarmSound, 10);
  });

  test('Android: sin límite y sin el grupo de juegos', () async {
    await focus.setGroup('games', false);
    await focus.start(mode: FocusMode.open);
    final p = focus.nativePayload()!;
    expect((p['windows'] as List).single['e'], -1);
    expect(p['games'], isFalse);
    expect(p['packages'], isNot(contains('com.discord')));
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
