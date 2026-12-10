import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/widgets/team_permissions_dialog.dart';

void main() {
  /// Opens the dialog for [permissions] and returns a function that waits for its result
  Future<Future<TeamPermissionsDialogResult?>> openDialog(WidgetTester tester, TeamPermissions permissions, {bool canRemove = true}) async {
    late Future<TeamPermissionsDialogResult?> result;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => result = TeamPermissionsDialog.show(context, userLabel: 'Bob', permissions: permissions, canRemove: canRemove),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  /// The checkbox in the row of [rowLabel] and the column [column] (0: read, 1: change others', 2: add)
  Finder cell(String rowLabel, int column) {
    final row = find.ancestor(of: find.text(rowLabel), matching: find.byType(Table));
    final rowIndex = ['Tasks', 'Timeblocks', 'Projects', 'Recordings'].indexOf(rowLabel);
    return find.descendant(of: row, matching: find.byType(Checkbox)).at(rowIndex * 3 + column);
  }

  Checkbox checkbox(WidgetTester tester, String rowLabel, int column) => tester.widget<Checkbox>(cell(rowLabel, column));

  testWidgets('shows the permissions in a table and saves the changes', (tester) async {
    final result = await openDialog(tester, const TeamPermissions(readTasks: true, createTasks: true));
    expect(find.text('Permissions of Bob'), findsOneWidget);
    expect(checkbox(tester, 'Tasks', 0).value, true);
    expect(checkbox(tester, 'Tasks', 1).value, false);
    // Projects are always visible and recordings of others can only be changed by admins
    expect(checkbox(tester, 'Projects', 0).onChanged, isNull);
    expect(checkbox(tester, 'Projects', 0).value, true);
    expect(checkbox(tester, 'Recordings', 1).onChanged, isNull);

    // Changing others' timeblocks implies seeing them
    await tester.tap(cell('Timeblocks', 1));
    await tester.pump();
    expect(checkbox(tester, 'Timeblocks', 0).value, true);
    expect(checkbox(tester, 'Timeblocks', 0).onChanged, isNull);
    // Recordings can be added without seeing the ones of others
    await tester.tap(cell('Recordings', 2));
    await tester.pump();
    expect(checkbox(tester, 'Recordings', 0).value, false);
    expect(checkbox(tester, 'Recordings', 0).onChanged, isNotNull);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await result)!.permissions, const TeamPermissions(
      readTasks: true,
      createTasks: true,
      readTimeblocks: true,
      writeTimeblocks: true,
      createRecordings: true,
    ));
  });

  testWidgets('admins have all permissions', (tester) async {
    final result = await openDialog(tester, const TeamPermissions());
    await tester.tap(find.byType(Switch));
    await tester.pump();
    for (final row in ['Tasks', 'Timeblocks', 'Projects']) {
      for (var column = 0; column < 3; column++) {
        expect(checkbox(tester, row, column).value, true);
        expect(checkbox(tester, row, column).onChanged, isNull);
      }
    }
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await result)!.permissions!.isAdmin, true);
  });

  testWidgets('removes the member', (tester) async {
    final result = await openDialog(tester, const TeamPermissions());
    await tester.tap(find.text('Remove from team'));
    await tester.pumpAndSettle();
    expect((await result)!.remove, true);
  });

  testWidgets('the user can not remove themselves', (tester) async {
    await openDialog(tester, const TeamPermissions(), canRemove: false);
    expect(find.text('Remove from team'), findsNothing);
  });

  test('summarizes the permissions', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(teamPermissionsSummary(l10n, const TeamPermissions(isAdmin: true)), 'Admin');
    expect(teamPermissionsSummary(l10n, const TeamPermissions()), '');
    expect(
      teamPermissionsSummary(l10n, const TeamPermissions(readTasks: true, writeTasks: true, createTasks: true, readTimeblocks: true)),
      "Tasks: See others', Change others', Add new · Timeblocks: See others'",
    );
  });
}
