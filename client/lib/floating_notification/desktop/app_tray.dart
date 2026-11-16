import 'package:flutter/foundation.dart';
import 'package:tray_manager/tray_manager.dart';

import '../../l10n/platform_localizations.dart';

const _appTitle = 'TimeSquirrel';
const _iconAsset = 'assets/tray_icon.png';

/// The tray icon of the app on desktop platforms.
/// Clicking it calls [onOpen], its context menu (right click) has the items "Open" and "Close".
///
/// On Linux, the tray icon needs a panel that hosts StatusNotifierItems
/// (GNOME only shows it with the AppIndicator extension, which Ubuntu enables by default).
class AppTray {
  final TrayIcon? _trayIcon;
  // Kept, so the native objects are not released while the tray icon exists
  final Menu? _menu;
  final List<MenuItem> _menuItems;

  AppTray._(this._trayIcon, this._menu, this._menuItems);

  /// Shows the tray icon, or does nothing if the platform has no tray.
  factory AppTray.show({required VoidCallback onOpen, required VoidCallback onClose}) {
    final trayIcon = TrayManager.instance.isSupported() ? TrayIcon.create() : null;
    if (trayIcon == null) {
      return AppTray._(null, null, const []);
    }
    final l10n = lookupPlatformLocalizations();
    trayIcon.icon = ImageAsset.fromAsset(_iconAsset);
    trayIcon.setTooltip(_appTitle);
    trayIcon.addListener((event) {
      if (event is TrayIconClickedEvent) {
        onOpen();
      }
    });

    final menu = Menu.create();
    final items = <MenuItem>[];
    if (menu != null) {
      MenuItem? addItem(String label, VoidCallback onClicked) {
        final item = MenuItem.createWithLabelAndType(label, MenuItemType.normal);
        if (item != null) {
          item.addListener((event) {
            if (event is MenuItemClickedEvent) {
              onClicked();
            }
          });
          menu.addItem(item);
          items.add(item);
        }
        return item;
      }

      addItem(l10n.trayOpen, onOpen);
      menu.addSeparator();
      addItem(l10n.trayClose, onClose);
      trayIcon.setContextMenu(menu);
      trayIcon.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
    }
    trayIcon.setVisible(true);
    return AppTray._(trayIcon, menu, items);
  }

  void dispose() {
    _trayIcon?.setVisible(false);
    _trayIcon?.dispose();
    for (final item in _menuItems) {
      item.dispose();
    }
    _menu?.dispose();
  }
}
