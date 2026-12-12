import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the app reads the current time with clock.now(), so tests can set it', () {
    // DateTime.now() always returns the real time, also in tests (see `at` of testScreen())
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          for (final (index, line) in file.readAsLinesSync().indexed)
            if (line.contains('DateTime.now()')) '${file.path}:${index + 1}',
    ];
    expect(offenders, isEmpty, reason: 'Use clock.now() from package:clock instead of DateTime.now()');
  });
}
