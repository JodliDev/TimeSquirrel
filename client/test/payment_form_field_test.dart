import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/widgets/payment_form_field.dart';

void main() {
  testWidgets('tapping the disabled field cycles to the next payment type', (tester) async {
    final changes = <String>[];
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: PaymentFormField(
          initialValue: (paymentTypeNone, null),
          onChanged: (type, _) => changes.add(type),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    bool fieldEnabled() => tester.widget<TextField>(find.byType(TextField)).enabled ?? true;
    expect(fieldEnabled(), isFalse);

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    expect(changes, [paymentTypeHourly]);
    expect(fieldEnabled(), isTrue);
    expect(find.byIcon(paymentTypeIcon(paymentTypeHourly)), findsOneWidget);

    // The enabled field is edited, tapping it does not change the payment type
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(changes, [paymentTypeHourly]);
  });
}
