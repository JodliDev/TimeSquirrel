import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Text field for the optional description of a timeblock or recording.
class DescriptionFormField extends StatelessWidget {
  final TextEditingController controller;
  final String? hintText;
  final ValueChanged<String>? onChanged;

  const DescriptionFormField({
    super.key,
    required this.controller,
    this.hintText,
    this.onChanged,
  });

  /// The trimmed text of [controller], or null if it is empty.
  static String? valueOf(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: AppLocalizations.of(context)!.timeblockDescription,
        hintText: hintText,
        prefixIcon: const Icon(Icons.title),
        prefixIconConstraints: BoxConstraints(minWidth: 30)
      ),
    );
  }
}
