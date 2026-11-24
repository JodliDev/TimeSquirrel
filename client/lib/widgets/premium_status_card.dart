import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/premium_provider.dart';

/// Overview of the current [PremiumState]. In demo state, the remaining time of the demo period is shown.
class PremiumStatusCard extends ConsumerWidget {
  const PremiumStatusCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final state = ref.watch(premiumProvider).value ?? PremiumState.free;

    final (label, description, icon, accent) = switch (state) {
      PremiumState.premium => (l10n.premiumStatePremium, l10n.premiumPremiumDescription, Icons.workspace_premium, colorScheme.primary),
      PremiumState.demo => (l10n.premiumStateDemo, l10n.premiumDemoDescription, Icons.hourglass_top, colorScheme.tertiary),
      PremiumState.free => (l10n.premiumStateFree, l10n.premiumFreeDescription, Icons.lock_outline, colorScheme.outline),
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [accent.withValues(alpha: 0.18), accent.withValues(alpha: 0.02)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colorScheme.primary.withValues(alpha: 0.15),
                      border: Border.all(color: colorScheme.primary.withValues(alpha: 0.4)),
                    ),
                    child: Icon(Icons.workspace_premium, color: colorScheme.primary, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(l10n.premiumStatus, style: theme.textTheme.titleLarge),
                  ),
                  Chip(
                    avatar: Icon(icon, size: 18, color: accent),
                    label: Text(label),
                    labelStyle: theme.textTheme.labelLarge?.copyWith(color: accent, fontWeight: FontWeight.bold),
                    backgroundColor: accent.withValues(alpha: 0.12),
                    side: BorderSide(color: accent.withValues(alpha: 0.5)),
                    shape: const StadiumBorder(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(description, style: theme.textTheme.bodyMedium),
              if (state == PremiumState.demo) ...[
                const SizedBox(height: 16),
                _DemoRemaining(accent: accent),
              ],
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  icon: const Icon(Icons.workspace_premium),
                  label: Text(state == PremiumState.premium ? l10n.managePro : l10n.buyPro),
                  onPressed: () => context.push('/buyPro'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Remaining time of the demo period as text and progress bar
class _DemoRemaining extends ConsumerWidget {
  final Color accent;

  const _DemoRemaining({required this.accent});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final endDate = ref.watch(demoEndDateProvider);
    final remaining = endDate.difference(DateTime.now());
    final total = const Duration(milliseconds: demoPeriod);
    final fraction = (remaining.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);

    final remainingText = remaining.inDays >= 1
        ? l10n.premiumDemoDaysLeft(remaining.inDays)
        : l10n.premiumDemoHoursLeft(remaining.inHours.clamp(0, 23));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                remainingText,
                style: theme.textTheme.titleMedium?.copyWith(color: accent, fontWeight: FontWeight.bold),
              ),
            ),
            Text(
              l10n.premiumDemoEndsOn(formatDate(endDate)),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: fraction,
          minHeight: 8,
          color: accent,
          backgroundColor: accent.withValues(alpha: 0.15),
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        ),
      ],
    );
  }
}
