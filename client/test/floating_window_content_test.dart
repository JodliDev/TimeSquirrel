import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/floating_notification/desktop/floating_window_content.dart';
import 'package:time_squirrel_client/floating_notification/floating_notification_provider.dart';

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
        child: FloatingWindowApp(window: null),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(300, 50);
    await tester.pumpAndSettle();

    expect(find.text('Development'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
