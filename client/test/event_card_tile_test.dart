import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/widgets/event_card_tile.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  /// Shows a tile of one hour with the size [size]
  Future<void> pumpTile(WidgetTester tester, {required Size size, bool recurring = false, bool interactive = true, String? description, DateTime? startTime}) async {
    final start = startTime ?? DateTime(2026, 10, 24, 10);
    await pumpScreen(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox.fromSize(
            size: size,
            child: EventCardTile(
              startTime: start,
              endTime: start.add(const Duration(hours: 1)),
              title: 'Work',
              color: Colors.teal,
              projectHashId: projectHashId,
              recurring: recurring,
              interactive: interactive,
              description: description,
            ),
          ),
        ),
      ),
      db: db,
    );
  }

  testScreen('Shows less content the smaller the card is', (tester) async {
    double titleFontSize() => tester.widget<Text>(find.text('Work')).style!.fontSize!;

    // Big: everything with a larger font
    await pumpTile(tester, size: const Size(300, 100), recurring: true);
    expect(find.text('01:00 h'), findsOneWidget);
    expect(find.byIcon(Icons.repeat), findsOneWidget);
    final bigFontSize = titleFontSize();

    // Regular: the same with a smaller font
    await pumpTile(tester, size: const Size(200, 75), recurring: true);
    expect(find.text('01:00 h'), findsOneWidget);
    expect(find.byIcon(Icons.repeat), findsOneWidget);
    expect(titleFontSize(), lessThan(bigFontSize));

    // Compact: only title and indicators
    await pumpTile(tester, size: const Size(80, 100), recurring: true);
    expect(find.text('Work'), findsOneWidget);
    expect(find.text('01:00 h'), findsNothing);
    expect(find.byIcon(Icons.repeat), findsOneWidget);

    // Tiny: only indicators
    await pumpTile(tester, size: const Size(30, 100), recurring: true);
    expect(find.text('Work'), findsNothing);
    expect(find.byIcon(Icons.repeat), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testScreen('The title row is not cut off by the description', (tester) async {
    // Height of a 1:30 h tile in the day view
    await pumpTile(tester, size: const Size(300, 90), description: 'Description');
    final title = tester.widget<Text>(find.text('Work'));
    final titleLineHeight = title.style!.fontSize! * title.style!.height!;
    expect(tester.getSize(find.text('Work')).height, greaterThanOrEqualTo(titleLineHeight - 0.5));
    expect(tester.getSize(find.text('01:00 h')).height, greaterThanOrEqualTo(titleLineHeight - 0.5));
    expect(find.text('Description'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testScreen('Tooltip is only available if interactive', (tester) async {
    await pumpTile(tester, size: const Size(300, 100));
    expect(find.byType(Tooltip), findsOneWidget);

    await pumpTile(tester, size: const Size(300, 100), interactive: false);
    expect(find.byType(Tooltip), findsNothing);
    expect(find.text('01:00 h'), findsOneWidget);
  });

  testScreen('Tooltip shows the local time of UTC times', (tester) async {
    // Has no effect if the tests run in UTC
    await pumpTile(tester, size: const Size(300, 100), startTime: DateTime(2026, 10, 24, 10).toUtc());
    expect(find.byTooltip('10:00 - 11:00'), findsOneWidget);
  });

  testScreen('Title is rotated if the card is narrow and high', (tester) async {
    int quarterTurns() => tester
        .widget<RotatedBox>(find.ancestor(of: find.text('Work'), matching: find.byType(RotatedBox)))
        .quarterTurns;

    await pumpTile(tester, size: const Size(60, 24));
    expect(quarterTurns(), 0);

    await pumpTile(tester, size: const Size(60, 100));
    expect(quarterTurns(), 1);

    await pumpTile(tester, size: const Size(100, 200));
    expect(quarterTurns(), 0);
  });
}
