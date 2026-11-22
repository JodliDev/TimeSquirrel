import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

/// Human readable name of this device (e.g. "Pixel 8" or the computer name), used to identify sessions.
/// Falls back to the platform name if the device information is not available.
Future<String> getDeviceName() async {
  final fallback = kIsWeb ? 'web' : defaultTargetPlatform.name;
  try {
    final info = DeviceInfoPlugin();
    final name = kIsWeb
        ? (await info.webBrowserInfo).browserName.name
        : switch (defaultTargetPlatform) {
            TargetPlatform.android => await info.androidInfo.then((a) => a.name.isNotEmpty ? a.name : '${a.manufacturer} ${a.model}'),
            TargetPlatform.iOS => (await info.iosInfo).name,
            TargetPlatform.macOS => (await info.macOsInfo).computerName,
            TargetPlatform.windows => (await info.windowsInfo).computerName,
            TargetPlatform.linux => (await info.linuxInfo).prettyName,
            TargetPlatform.fuchsia => fallback,
          };
    return name.trim().isNotEmpty ? name.trim() : fallback;
  } catch (_) {
    return fallback;
  }
}
