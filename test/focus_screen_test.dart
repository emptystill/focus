import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/screens/focus_screen.dart';
import 'package:focus_app/state/app_state.dart';
import 'package:focus_app/state/focus_controller.dart';
import 'package:focus_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('la pantalla de Enfoque cabe en la ventana de Windows', (tester) async {
    tester.view.physicalSize = const Size(420, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    late AppState state;
    await tester.runAsync(() async => state = await AppState.create());

    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: FocusScreen(state: state))));
    await tester.pump();
    expect(find.text('Concentración'), findsOneWidget);
    await tester.tap(find.text('Pomodoro'));
    await tester.pump();
    expect(find.text('4 bloques'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Alarma al terminar'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Alarma al terminar'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Empezar'), 300, scrollable: find.byType(Scrollable).first);
    await tester.pump();
    expect(find.text('Empezar'), findsOneWidget);

    await tester.runAsync(() => state.focus.start(mode: FocusMode.timer, minutes: 50, strict: true));
    await tester.pump();
    expect(find.text('Estricta'), findsOneWidget);
    expect(find.textContaining('Pausar'), findsOneWidget);
    expect(find.textContaining('no se puede terminar'), findsOneWidget);
    await tester.runAsync(() => state.focus.pause(const Duration(minutes: 10)));
    await tester.pump();
    expect(find.text('En pausa'), findsOneWidget);
    expect(find.text('Reanudar'), findsOneWidget);
    state.focus.dispose();
  });
}
