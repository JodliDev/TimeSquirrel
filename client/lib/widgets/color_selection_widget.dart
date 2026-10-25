import 'package:flutter/material.dart';

import '../theme.dart';

class ColorSelectionWidget extends StatelessWidget {
  final Color? selectedColor;
  final ValueChanged<Color> onColorChanged;
  final List<Color> availableColors;

  static const List<Color> defaultColors = [
    brandOrange,
    Colors.blue,
    Colors.green,
    Colors.purple,
    Colors.red,
    Colors.teal,
    Colors.amber,
    Colors.indigo,
    Colors.pink,
    Colors.deepOrange,
  ];

  const ColorSelectionWidget({
    super.key,
    required this.selectedColor,
    required this.onColorChanged,
    this.availableColors = defaultColors,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: availableColors.map((color) {
        final isSelected = selectedColor?.toARGB32() == color.toARGB32();
        return GestureDetector(
          onTap: () => onColorChanged(color),
          child: CircleAvatar(
            backgroundColor: color,
            radius: 14,
            child: isSelected
                ? const Icon(
                    Icons.check,
                    color: Colors.white,
                    size: 16,
                  )
                : null,
          ),
        );
      }).toList(),
    );
  }
}
