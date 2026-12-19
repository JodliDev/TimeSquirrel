import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import 'pro_provider.dart';

/// Whether the welcome dialog should be shown (see WelcomeDialog).
/// True once on a fresh installation. Installations that already have entries never see it.
final welcomeDialogProvider = FutureProvider<bool>((ref) async {
  final db = ref.watch(AppDatabase.provider);
  if (await db.settingsDao.loadBool(SettingsKey.welcomeShown) ?? false) {
    return false;
  }
  // The start of the trial has to be stored before the welcome dialog creates a project.
  // Otherwise the installation would count as one from before the trial (see initialTimestampProvider)
  await ref.read(initialTimestampProvider.future);
  return true;
});
