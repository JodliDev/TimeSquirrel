import 'package:material_ui/material_ui.dart';

/// Icon button that shows the icon of [value] and switches to the next of [values] when pressed,
/// wrapping around after the last one. Compact alternative to a dropdown for a few options.
class CycleIconButton<T> extends StatelessWidget {
  final List<T> values;
  final T value;
  final IconData Function(T value) icon;
  final String Function(T value) tooltip;

  /// Called with the next value. Null disables the button.
  final ValueChanged<T>? onChanged;

  const CycleIconButton({
    super.key,
    required this.values,
    required this.value,
    required this.icon,
    required this.tooltip,
    required this.onChanged,
  });

  /// The value following [value] in [values].
  static T next<T>(List<T> values, T value) => values[(values.indexOf(value) + 1) % values.length];

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon(value)),
      tooltip: tooltip(value),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      onPressed: onChanged == null ? null : () => onChanged!(next(values, value)),
    );
  }
}
