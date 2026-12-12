// Not on web: there are no browser notifications

Future<void> requestWebNotificationPermission() async {}

Future<void> showWebNotification({required String title, String? body, required String tag}) async {}
