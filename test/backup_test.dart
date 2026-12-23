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

  test('rechaza archivos que no son copias de Focus', () async {
    SharedPreferences.setMockInitialValues({});
    final state = await AppState.create();
    addTearDown(state.dispose);
    expect(AppState.inspectBackup('{"app":"mi-rutina"}'), isNull);
    expect(AppState.inspectBackup('no es json'), isNull);
    expect(await state.restoreBackup('{"app":"otra"}'), isFalse);
  });
}
