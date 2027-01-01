import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/floating_notification/desktop/floating_window_content.dart';
import 'package:time_squirrel_client/floating_notification/floating_notification_provider.dart';

import 'package:time_squirrel_client/providers/main_window_in_tray_provider.dart';

import 'helpers/test_database.dart';

void main() {
  testWidgets('floating notification handles its initial 1x1 view size',
      (tester) async {
    final database = createTestDatabase();
    final now = DateTime(2026, 8, 20, 10, 30);
    final projectHashId = await addTestProject(database);
    final project =
        (await database.projectDao.getProjectBySyncIdHash(projectHashId))!;
    final state = FloatingNotificationState(day: now, project: project);

    tester.view.physicalSize = const Size(1, 1);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          floatingNotificationStateProvider.overrideWith((ref) => state),
        ],
        child: FloatingWindowApp(window: null, onOpenMainWindow: () {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(300, 50);
    await tester.pumpAndSettle();

    expect(find.text('Development'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offers to open the main window if nothing is active while it is in the tray', (tester) async {
    tester.view.physicalSize = const Size(300, 50);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var opened = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [floatingNotificationStateProvider.overrideWith((ref) => null)],
        child: FloatingWindowApp(window: null, onOpenMainWindow: () => opened++),
      ),
    );
    await tester.pumpAndSettle();
    // The window is about to be closed
    expect(find.text('No active timeblock'), findsNothing);

    ProviderScope.containerOf(tester.element(find.byType(FloatingWindowContent))).read(mainWindowInTrayProvider.notifier).set(true);
    await tester.pumpAndSettle();
    expect(find.text('No active timeblock'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.open_in_full));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });
}
