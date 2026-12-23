import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_app/screens/mini_focus_view.dart';
import 'package:focus_app/services/blocker_service.dart';
import 'package:focus_app/services/desktop_shell.dart';
import 'package:focus_app/state/focus_controller.dart';
import 'package:focus_app/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<FocusController> make(WidgetTester tester) async {
    tester.view.physicalSize = DesktopShell.miniSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    late FocusController focus;
    await tester.runAsync(() async => focus = FocusController(await SharedPreferences.getInstance(), BlockerService()));
    return focus;
  }

  Future<void> show(WidgetTester tester, FocusController focus) async {
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: MiniFocusView(focus: focus)));
    await tester.pump();
  }

  testWidgets('Pomodoro estricto, y en pausa', (tester) async {
    final focus = await make(tester);
    await tester.runAsync(() => focus.start(mode: FocusMode.pomodoro, cycles: 4, strict: true));
    await show(tester, focus);
    expect(find.textContaining('Concentración · 1/4'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^2[45]:')), findsOneWidget);
    await tester.runAsync(() => focus.pause(const Duration(minutes: 10)));
    await tester.pump();
    expect(find.textContaining('vuelve en'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    focus.dispose();
  });

  testWidgets('sin límite con horas', (tester) async {
    final focus = await make(tester);
    await tester.runAsync(() => focus.start(mode: FocusMode.open));
    focus.session!.focusedSeconds = 3 * 3600 + 25 * 60 + 7;
    await show(tester, focus);
    expect(find.text('3:25:07'), findsOneWidget);
    focus.dispose();
  });

  testWidgets('sesión de 2 h', (tester) async {
    final focus = await make(tester);
    await tester.runAsync(() => focus.start(mode: FocusMode.timer, minutes: 120, strict: true));
    await show(tester, focus);
    expect(find.textContaining(RegExp(r'^(2:00:00|1:59:)')), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(find.byType(Tooltip), findsNothing); // no cabe en la ventanita
    focus.dispose();
  });
}
