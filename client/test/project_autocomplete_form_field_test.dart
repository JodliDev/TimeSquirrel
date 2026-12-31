import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/widgets/project_autocomplete_form_field.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Some project', color: Colors.teal);
  });

  Future<void> pumpField(WidgetTester tester, {bool tiny = false}) => pumpScreen(
        tester,
        Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: ProjectAutocompleteFormField(value: projectHashId, tiny: tiny, width: 300),
          ),
        ),
        db: db,
      );

  TextEditingValue value(WidgetTester tester) =>
      tester.widget<EditableText>(find.byType(EditableText)).controller.value;

  void expectAllSelected(WidgetTester tester) {
    expect(value(tester).text, 'Some project');
    expect(value(tester).selection.textInside(value(tester).text), 'Some project');
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS, TargetPlatform.windows]) {
    for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
      testScreen('Clicking into the field selects its text (${platform.name}, ${kind.name})', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await pumpField(tester);
          // The button is released some frames after it was pressed
          final gesture = await tester.startGesture(tester.getCenter(find.byType(EditableText)), kind: kind);
          await tester.pump(const Duration(milliseconds: 80));
          await gesture.up();
          await tester.pumpAndSettle();
          expectAllSelected(tester);

          // While the field has focus, a click only places the cursor
          await tester.pump(const Duration(seconds: 1));
          await tester.tapAt(tester.getCenter(find.byType(EditableText)), kind: kind);
          await tester.pumpAndSettle();
          // (iOS shows the toolbar for the selected text instead when touching it)
          final keepsSelection = platform == TargetPlatform.iOS && kind == PointerDeviceKind.touch;
          expect(value(tester).selection.isCollapsed, !keepsSelection);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  }

  testScreen('Opening the tiny field selects its text', (tester) async {
    await pumpField(tester, tiny: true);
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    expectAllSelected(tester);
  });
}
