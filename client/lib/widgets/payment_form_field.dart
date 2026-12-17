import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import 'cycle_icon_button.dart';

/// All payment types in the order they are cycled through
const paymentTypes = [paymentTypeNone, paymentTypeHourly, paymentTypePerTask];

IconData paymentTypeIcon(String paymentType) {
  return switch (paymentType) {
    paymentTypeHourly => Icons.schedule,
    paymentTypePerTask => Icons.task_alt,
    _ => Icons.money_off,
  };
}

String paymentTypeName(AppLocalizations l10n, String paymentType) {
  return switch (paymentType) {
    paymentTypeHourly => l10n.paymentTypeHourly,
    paymentTypePerTask => l10n.paymentTypePerTask,
    _ => l10n.paymentTypeNone,
  };
}

class PaymentFormField extends StatefulWidget {
  final void Function(String, int?) onChanged;
  final (String, int?) initialValue;

  const PaymentFormField({
    super.key,
    required this.initialValue,
    required this.onChanged,
  });

  /// The number in [controller], or null if it is empty.
  static int? valueOf(TextEditingController controller) => int.tryParse(controller.text.trim());

  @override
  PaymentFormFieldState createState() => PaymentFormFieldState();
}
class PaymentFormFieldState extends State<PaymentFormField> {
  final TextEditingController _controller = TextEditingController();
  String _paymentType = paymentTypeNone;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    updateValues();
  }

  @override
  didUpdateWidget(PaymentFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue) {
      updateValues();
    }
  }

  void updateValues() {
    _paymentType = widget.initialValue.$1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _controller.text = widget.initialValue.$2?.toString() ?? '';
      }
    });
  }

  int? getPayment() {
    return _paymentType == paymentTypeNone ? null : PaymentFormField.valueOf(_controller);
  }
  void _setPaymentType(String paymentType) {
    setState(() {
      _paymentType = paymentType;
    });
    widget.onChanged(_paymentType, getPayment());
  }

  void onPaymentChanged(bool focus) {
    if (!focus) {
      widget.onChanged(_paymentType, getPayment());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEnabled = _paymentType != paymentTypeNone;
    return Row(
      children: [
        CycleIconButton<String>(
          values: paymentTypes,
          value: _paymentType,
          icon: paymentTypeIcon,
          tooltip: (type) => l10n.changePaymentType(paymentTypeName(l10n, type)),
          onChanged: _setPaymentType,
        ),
        Expanded(
          // The disabled field does not handle taps, so they cycle the payment type like the button
          child: MouseRegion(
            cursor: isEnabled ? MouseCursor.defer : SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: isEnabled ? null : () => _setPaymentType(CycleIconButton.next(paymentTypes, _paymentType)),
              child: Focus(
                onFocusChange: onPaymentChanged,
                child: TextFormField(
                  controller: _controller,
                  enabled: isEnabled,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: switch(_paymentType) {
                      paymentTypeHourly => l10n.hourlyRate,
                      paymentTypePerTask => l10n.paymentPerTask,
                      _ => l10n.paymentTypeNone,
                    },
                    prefixIconConstraints: const BoxConstraints(minWidth: 30),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
