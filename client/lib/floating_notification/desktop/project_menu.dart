import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nativeapi/nativeapi.dart';

import '../../database/database.dart' show Project;
import 'floating_window_content.dart' show floatingWindowSize;

typedef ShowProjectMenu = void Function({
  required Window? window,
  required List<Project> projects,
  required String? selectedHashId,
  required void Function(Project) onSelected,
});

/// Shows a menu with the projects below the floating window (replaced in tests, where there are no native menus)
final showProjectMenuProvider = Provider<ShowProjectMenu>((ref) => _showProjectMenu);

/// The last menu with its items. Kept, so the native objects are not released while it is open
(Menu, List<MenuItem>)? _lastMenu;

/// A native menu, since a menu drawn by Flutter would not fit into the small window
void _showProjectMenu({
  required Window? window,
  required List<Project> projects,
  required String? selectedHashId,
  required void Function(Project) onSelected,
}) {
  final strategy = window == null
      ? PositioningStrategy.cursorPosition()
      : PositioningStrategy.relativeWithWindowAndOffset(window, Point(x: 0, y: floatingWindowSize.height));
  final menu = Menu.create();
  if (strategy == null || menu == null) return;

  final items = <MenuItem>[];
  for (final project in projects) {
    final item = MenuItem.createWithLabelAndType(project.name, MenuItemType.checkbox);
    if (item == null) continue;
    item.state = project.syncIdHash == selectedHashId ? MenuItemState.checked : MenuItemState.unchecked;
    item.addListener((event) {
      if (event is MenuItemClickedEvent) onSelected(project);
    });
    menu.addItem(item);
    items.add(item);
  }

  if (_lastMenu case (final lastMenu, final lastItems)?) {
    for (final item in lastItems) {
      item.dispose();
    }
    lastMenu.dispose();
  }
  _lastMenu = (menu, items);
  menu.open(strategy, Placement.bottomStart);
}
