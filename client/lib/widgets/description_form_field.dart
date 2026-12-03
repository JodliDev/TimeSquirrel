import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Text field for the optional description of a timeblock or recording.
class DescriptionFormField extends StatefulWidget {
  final String? hintText;
  final ValueChanged<String?>? onChanged;
  final String? initialValue;

  const DescriptionFormField({
    super.key,
    this.hintText,
    this.onChanged,
    this.initialValue
  });

  @override
  DescriptionFormFieldState createState() => DescriptionFormFieldState();
}

class DescriptionFormFieldState extends State<DescriptionFormField> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  didUpdateWidget(DescriptionFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue) {
      if (widget.initialValue == null) {
        _controller.clear();
      }
      else {
        _controller.text = widget.initialValue.toString();
      }
    }
  }

  void _onFocus(bool focus) {
    if (!focus) {
      final value = _controller.text;
      widget.onChanged?.call(value.isEmpty ? null : value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: _onFocus,
      child: TextFormField(
        controller: _controller,
        decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.timeblockDescription,
            hintText: widget.hintText,
            prefixIcon: const Icon(Icons.title),
            prefixIconConstraints: BoxConstraints(minWidth: 30)
        ),
      )
    );
  }
}
