import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Runs before the tests of every file in this directory (see the documentation of flutter_test)
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // testWidgets() waits 10 minutes before a test that does not finish fails, so a stuck test looks like it hangs.
  // No test needs more than a few seconds
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  if (binding is AutomatedTestWidgetsFlutterBinding) {
    binding.defaultTestTimeout = const Timeout(Duration(seconds: 30));
  }

  // WebService sends the version of the app with every request. The platform channel of package_info_plus is never
  // answered in tests, so every request would wait forever
  PackageInfo.setMockInitialValues(
    appName: 'TimeSquirrel',
    packageName: 'time_squirrel_client',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  await testMain();
}
