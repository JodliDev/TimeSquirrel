import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride, TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/floating_notification/desktop/desktop_windows.dart';

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('desktop windows are enabled on Linux, macOS and Windows', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(usesDesktopWindows, isTrue);

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(usesDesktopWindows, isTrue);

    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(usesDesktopWindows, isTrue);
  });
}
