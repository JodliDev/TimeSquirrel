import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared_project/project_share.dart';

/// Permissions of the share link that is opened (see shared_project_app.dart). Null in the normal app.
/// Checked by ensureCanEdit and ensureCanCreate, and by [TaskDialog] to hide what the link does not allow.
final sharePermissionsProvider = NotifierProvider<SharePermissionsNotifier, SharePermissions?>(SharePermissionsNotifier.new);

class SharePermissionsNotifier extends Notifier<SharePermissions?> {
  @override
  SharePermissions? build() => null;

  void set(SharePermissions? permissions) => state = permissions;
}
