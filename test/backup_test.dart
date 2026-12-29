import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('la razón antigua pasa a ser la primera de "Mis razones"', () async {
    SharedPreferences.setMockInitialValues({'reason': 'Por mi familia'});
    final state = await AppState.create();
    addTearDown(state.dispose);
    expect(state.reasons, ['Por mi familia']);
    expect(state.reasonOfTheDay, 'Por mi familia');
  });

  test('copia de seguridad: ida y vuelta, sin bajar la protección', () async {
    SharedPreferences.setMockInitialValues({});
    final state = await AppState.create();
    addTearDown(state.dispose);

    await state.setReasons(['Mente clara', 'Respetarme']);
    await state.setLetter('Aguanta, vale la pena.');
    await state.addKeyword('palabraa');
    await state.addCustomDomain('ejemplo-a.com');
    final backup = await state.exportBackup();

    final info = AppState.inspectBackup(backup);
    expect(info, isNotNull);
    expect(info!.hasRutina, isFalse);

    // Después de la copia: cambian las razones y se añade otra palabra.
    await state.setReasons(['Otra cosa']);
    await state.addKeyword('palabrab');

    expect(await state.restoreBackup(backup), isTrue);
    expect(state.reasons, ['Mente clara', 'Respetarme']);
    expect(state.letter, 'Aguanta, vale la pena.');
    // La palabra añadida después de la copia NO se pierde al restaurar.
    expect(state.customKeywords, containsAll(['palabraa', 'palabrab']));
    expect(state.customDomains, contains('ejemplo-a.com'));
  });

  test('copia: el horario de Sueño no se relaja sin la espera', () async {
    SharedPreferences.setMockInitialValues({});
    final state = await AppState.create();
    addTearDown(state.dispose);

    // Copia hecha con Sueño apagado.
    final oldBackup = await state.exportBackup();

    // Después: Sueño activado con alarma a las 6:30 y meta de pasos.
    final on = state.sleep.settings.copyWith(enabled: true, wake: 6 * 60 + 30);
    await state.sleep.update(on);
    await state.steps.setGoal(10000);
    final code = state.sleep.settings.code;

    expect(await state.restoreBackup(oldBackup), isTrue);
    // La copia lo apagaría: queda en espera, el horario actual sigue.
    expect(state.sleep.settings.enabled, isTrue);
    expect(state.sleep.settings.wake, 6 * 60 + 30);
    expect(state.sleep.pending?.enabled, isFalse);
    expect(state.sleep.settings.code, code);
    // La meta de pasos sí vuelve a la de la copia (no es protección).
    expect(state.steps.goal, 8000);
  });

  test('copia: en un teléfono nuevo, Sueño se restaura con el mismo QR', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await AppState.create();
    addTearDown(a.dispose);
    await a.sleep.update(a.sleep.settings.copyWith(enabled: true, bed: 22 * 60));
    final code = a.sleep.settings.code;
    final backup = await a.exportBackup();

    SharedPreferences.setMockInitialValues({});
    final b = await AppState.create();
    addTearDown(b.dispose);
    expect(b.sleep.settings.enabled, isFalse);
    expect(await b.restoreBackup(backup), isTrue);
    expect(b.sleep.settings.enabled, isTrue);
    expect(b.sleep.settings.bed, 22 * 60);
    expect(b.sleep.settings.code, code, reason: 'el QR impreso sigue sirviendo');
    expect(b.sleep.pending, isNull);
  });

  test('rechaza archivos que no son copias de Focus', () async {
    SharedPreferences.setMockInitialValues({});
    final state = await AppState.create();
    addTearDown(state.dispose);
    expect(AppState.inspectBackup('{"app":"mi-rutina"}'), isNull);
    expect(AppState.inspectBackup('no es json'), isNull);
    expect(await state.restoreBackup('{"app":"otra"}'), isFalse);
  });

  test('sincronizar: no viajan los datos del emparejamiento y se conservan los ajustes propios', () async {
    SharedPreferences.setMockInitialValues({});
    final state = await AppState.create();
    addTearDown(state.dispose);

    await state.setReasons(['Del principal']);
    await state.addKeyword('palabraa');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sync_key', 'secreto');
    final backup = await state.exportBackup();
    expect(backup, isNot(contains('sync_key')));
    expect(backup, isNot(contains('secreto')));

    // En el dispositivo que recibe: un ajuste solo suyo y otra palabra
    await prefs.setString('solo_del_pc', 'sí');
    await state.addKeyword('palabrab');
    await state.setReasons(['Local']);

    expect(await state.restoreBackup(backup, keepMissing: true), isTrue);
    expect(state.reasons, ['Del principal']);
    expect(prefs.getString('solo_del_pc'), 'sí');
    expect(prefs.getString('sync_key'), 'secreto');
    expect(state.customKeywords, containsAll(['palabraa', 'palabrab']));
  });
}
