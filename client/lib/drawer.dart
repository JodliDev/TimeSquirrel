import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'l10n/gen_l10n/app_localizations.dart';
import 'providers/pro_provider.dart';
import 'screens/tasks_screen.dart';
import 'screens/team_screen.dart';

class CategoriesDrawer extends ConsumerWidget {
  const CategoriesDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    return Drawer(
      // Scrollable, so all entries can be reached on short screens
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Image.asset('assets/app_icon.png', width: 72, height: 72),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        l10n.appTitle,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: Theme.of(context).colorScheme.onPrimary),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const _ProStateBadge(),
                  ],
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.home_outlined),
            title: Text(l10n.home),
            onTap: () {
              Navigator.pop(context);
              context.go('/');
            },
          ),
          ListTile(
            leading: const Icon(Icons.calendar_month_outlined),
            title: Text(l10n.calendar),
            onTap: () {
              Navigator.pop(context);
              context.go('/calendar');
            },
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(l10n.projects),
            onTap: () {
              Navigator.pop(context);
              context.go('/projects');
            },
          ),
          ListTile(
            leading: const Icon(Icons.checklist),
            title: Text(l10n.tasks),
            onTap: () {
              Navigator.pop(context);
              context.go(TasksScreen.path);
            },
          ),
          ListTile(
            leading: const Icon(Icons.bar_chart_outlined),
            title: Text(l10n.statistics),
            onTap: () {
              Navigator.pop(context);
              context.go('/statistics');
            },
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: Text(l10n.timesheets),
            onTap: () {
              Navigator.pop(context);
              context.go('/timesheets');
            },
          ),
          ListTile(
            leading: const Icon(Icons.groups_outlined),
            title: Text(l10n.team),
            onTap: () {
              Navigator.pop(context);
              context.go(TeamScreen.path);
            },
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: Text(l10n.settings),
            onTap: () {
              Navigator.pop(context);
              context.go('/settings');
            },
          ),
        ],
      ),
    );
  }
}

/// Small badge next to the app title that shows the current [ProState]. Opens the settings, where the
/// [ProStatusCard] shows the details.
class _ProStateBadge extends ConsumerWidget {
  const _ProStateBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final onPrimary = theme.colorScheme.onPrimary;
    final state = ref.watch(proProvider).value;
    if (state == null) {
      return const SizedBox.shrink();
    }

    final (label, icon) = switch (state) {
      ProState.pro => (l10n.premiumStatePremium, Icons.workspace_premium),
      ProState.demo => (l10n.premiumStateDemo, Icons.hourglass_top),
      ProState.free => (l10n.premiumStateFree, Icons.lock_outline),
    };
    // Pro is filled, trial is translucent and free is dark, so it stands out against the orange header
    final (background, foreground, border) = switch (state) {
      ProState.pro => (onPrimary.withValues(alpha: 0.15), onPrimary, onPrimary.withValues(alpha: 0.6)),
      ProState.demo => (onPrimary.withValues(alpha: 0.15), onPrimary, onPrimary.withValues(alpha: 0.6)),
      ProState.free => (onPrimary, theme.colorScheme.primary, onPrimary.withValues(alpha: 0.6)),
    };

    return Material(
      color: background,
      shape: StadiumBorder(side: BorderSide(color: border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          Navigator.pop(context);
          context.go('/settings');
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: foreground),
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(color: foreground, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef AppDrawer = CategoriesDrawer;
