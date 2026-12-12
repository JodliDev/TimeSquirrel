import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/pro_provider.dart';
import '../providers/sync_service_provider.dart';
import '../purchases/purchase_values.dart';
import '../widgets/shop_widget.dart';
import '../widgets/transfer_domain_dialog.dart';
import 'team_screen.dart';

/// Shop for all plans ([PurchaseOption]s). The plans are listed from the smallest to the largest one, each including
/// the ones before it. The packages of the selected plan are shown below the list.
class ShopScreen extends ConsumerStatefulWidget {
  static const path = '/shop';

  /// The plan that is selected initially. If null, the most relevant plan is selected (see [_ShopScreenState._defaultPlan]).
  final PurchaseOption? initialPlan;

  const ShopScreen({super.key, this.initialPlan});

  /// Route location that selects [plan]. The name of [plan] is used in the `plan` query parameter.
  static String location([PurchaseOption? plan]) =>
      Uri(path: path, queryParameters: plan == null ? null : {'plan': plan.name}).toString();

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

/// Everything that decides the state of the plans
class _ShopContext {
  final SyncState? syncState;
  final AccountAppUserIds appUserIds;
  final List<Entitlement> entitlements;

  const _ShopContext(this.syncState, this.appUserIds, this.entitlements);

  bool get hasSync => appUserIds.sync != null;
  bool get hasTeam => appUserIds.team != null;
  bool get usesCloud => hasSync && (syncState?.cloudSync ?? false);

  bool isActive(PurchaseOption plan) => entitlements.any((entitlement) => entitlement.identifier == plan.entitlement);

  bool isIncluded(PurchaseOption plan) => plan.includedIn().any(isActive);

  /// What has to be set up before [plan] can be purchased
  ShopRequirement? requirement(AppLocalizations l10n, PurchaseOption plan) {
    ShopRequirement needsSync(String text) =>
        ShopRequirement(text: text, actionLabel: l10n.setUpSync, location: '/serverSync');
    return switch (plan) {
      PurchaseOption.device => null,
      PurchaseOption.sync => hasSync ? null : needsSync(l10n.proSyncNotSetUp),
      PurchaseOption.cloud => usesCloud ? null : needsSync(l10n.cloudNotUsed),
      PurchaseOption.team => !hasSync
          ? needsSync(l10n.teamNeedsSync)
          : hasTeam
              ? null
              : ShopRequirement(text: l10n.proTeamNotMember, actionLabel: l10n.shopOpenTeam, location: TeamScreen.path),
    };
  }

  /// Teams of self hosted servers do not get the cloud sync
  bool get isSelfHosted => hasSync && !usesCloud;

  /// Whether [selected] unlocks everything of [plan]
  bool includes(PurchaseOption selected, PurchaseOption plan) =>
      plan.index <= selected.index && !(isSelfHosted && selected == PurchaseOption.team && plan == PurchaseOption.cloud);

  /// Short label of [requirement] for the list of plans
  String? requirementLabel(AppLocalizations l10n, PurchaseOption plan) => switch (plan) {
        PurchaseOption.device => null,
        PurchaseOption.sync => hasSync ? null : l10n.shopPlanNeedsSync,
        PurchaseOption.cloud => usesCloud ? null : l10n.shopPlanNeedsCloud,
        PurchaseOption.team => !hasSync ? l10n.shopPlanNeedsSync : (hasTeam ? null : l10n.shopPlanNeedsTeam),
      };
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  /// Chosen once everything is loaded, so that the selection does not change after a purchase
  PurchaseOption? _selected;

  /// The largest active plan, or the plan that fits the setup of the user best
  PurchaseOption _defaultPlan(_ShopContext shop) {
    final active = PurchaseOption.values.reversed.where(shop.isActive).firstOrNull;
    if (active != null) return active;
    if (shop.hasTeam) return PurchaseOption.team;
    if (shop.usesCloud) return PurchaseOption.cloud;
    if (shop.hasSync) return PurchaseOption.sync;
    return PurchaseOption.device;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final syncState = ref.watch(syncStateProvider);
    final teamState = ref.watch(teamStateProvider);
    final entitlements = ref.watch(cachedEntitlementsProvider);
    final appUserIds = ref.watch(accountAppUserIdsProvider);

    final isLoaded = syncState.hasValue && teamState.hasValue && (entitlements.hasValue || entitlements.hasError);
    final shop = _ShopContext(syncState.value, appUserIds, entitlements.value ?? []);
    final selected = isLoaded ? (_selected ??= widget.initialPlan ?? _defaultPlan(shop)) : null;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.shop)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: selected == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 600),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const _ShopHeader(),
                              const SizedBox(height: 16),
                              for (final plan in PurchaseOption.values)
                                _PlanTile(
                                  plan: plan,
                                  shop: shop,
                                  selectedPlan: selected,
                                  onTap: () => setState(() => _selected = plan),
                                ),
                              const SizedBox(height: 8),
                              const Divider(),
                              const SizedBox(height: 16),
                              _PlanDetails(plan: selected, shop: shop),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

String _planTitle(AppLocalizations l10n, PurchaseOption plan) => switch (plan) {
      PurchaseOption.device => l10n.shopPlanDevice,
      PurchaseOption.sync => l10n.shopPlanSync,
      PurchaseOption.cloud => l10n.shopPlanCloud,
      PurchaseOption.team => l10n.shopPlanTeam,
    };

/// Explains that purchases support the development of the open source project
class _ShopHeader extends StatefulWidget {
  const _ShopHeader();

  @override
  State<_ShopHeader> createState() => _ShopHeaderState();
}

class _ShopHeaderState extends State<_ShopHeader> {
  late final _linkRecognizer = TapGestureRecognizer()
    ..onTap = () => launchUrl(Uri.parse(sourceCodeUrl), mode: LaunchMode.externalApplication);

  @override
  void dispose() {
    _linkRecognizer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // The link is placed where the translation puts it
    const linkMarker = '\u0000';
    final parts = l10n.shopHeaderText(linkMarker).split(linkMarker);

    return Card(
      elevation: 0,
      color: colorScheme.secondaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.volunteer_activism, color: colorScheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    l10n.shopHeaderTitle,
                    style: theme.textTheme.titleMedium?.copyWith(color: colorScheme.onSecondaryContainer),
                  ),
                  Text.rich(
                    TextSpan(
                      style: theme.textTheme.bodyMedium?.copyWith(color: colorScheme.onSecondaryContainer),
                      children: [
                        for (var i = 0; i < parts.length; i++) ...[
                          if (i > 0)
                            TextSpan(
                              text: l10n.shopHeaderOpenSource,
                              recognizer: _linkRecognizer,
                              style: const TextStyle(decoration: TextDecoration.underline, fontWeight: FontWeight.bold),
                            ),
                          TextSpan(text: parts[i]),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A selectable plan in the list of plans, with its status. The plans are connected by a rail on the left that
/// is highlighted up to the selected plan, to show that each plan includes the plans before it.
class _PlanTile extends StatelessWidget {
  final PurchaseOption plan;
  final _ShopContext shop;
  final PurchaseOption selectedPlan;
  final VoidCallback onTap;

  const _PlanTile({required this.plan, required this.shop, required this.selectedPlan, required this.onTap});

  bool get selected => plan == selectedPlan;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Each summary only names what the plan adds to the plans before it
    final (icon, summary) = switch (plan) {
      PurchaseOption.device => (Icons.smartphone, l10n.shopPlanDeviceSummary(platformName)),
      PurchaseOption.sync => (Icons.devices, l10n.shopPlanSyncSummary),
      PurchaseOption.cloud => (Icons.cloud_outlined, l10n.shopPlanCloudSummary),
      PurchaseOption.team => (Icons.groups_outlined, l10n.shopPlanTeamSummary),
    };

    final requirementLabel = shop.requirementLabel(l10n, plan);
    final status = shop.isActive(plan)
        ? _StatusLabel(text: l10n.shopPlanActive, icon: Icons.check_circle, color: colorScheme.primary)
        : shop.isIncluded(plan)
            ? _StatusLabel(text: l10n.shopPlanIncluded, icon: Icons.check, color: theme.hintColor)
            : requirementLabel != null
                ? _StatusLabel(text: requirementLabel, icon: Icons.lock_outline, color: theme.hintColor)
                : null;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RailStep(
            icon: icon,
            isFirst: plan.index == 0,
            isLast: plan.index == PurchaseOption.values.length - 1,
            // The rail leads up to the selected plan
            topHighlighted: plan.index <= selectedPlan.index,
            bottomHighlighted: plan.index < selectedPlan.index,
            included: shop.includes(selectedPlan, plan),
            selected: selected,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: selected
                    ? BorderSide(color: colorScheme.primary, width: 2)
                    : BorderSide(color: colorScheme.outlineVariant),
              ),
              elevation: 0,
              color: selected ? colorScheme.primaryContainer.withValues(alpha: 0.35) : null,
              clipBehavior: Clip.antiAlias,
              margin: const EdgeInsets.symmetric(vertical: 4),
              child: ListTile(
                selected: selected,
                visualDensity: VisualDensity.compact,
                title: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [Text(_planTitle(l10n, plan)), if (status != null) status],
                ),
                subtitle: Text(summary),
                onTap: onTap,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The part of the rail next to a plan: the node of the plan and the lines to the plans before and after it
class _RailStep extends StatelessWidget {
  final IconData icon;
  final bool isFirst;
  final bool isLast;
  final bool topHighlighted;
  final bool bottomHighlighted;

  /// Whether the selected plan includes this plan. Shown with a check, except for the selected plan itself.
  final bool included;
  final bool selected;

  const _RailStep({
    required this.icon,
    required this.isFirst,
    required this.isLast,
    required this.topHighlighted,
    required this.bottomHighlighted,
    required this.included,
    required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    Widget line(bool visible, bool highlighted) => Expanded(
          child: Center(
            child: Container(
              width: highlighted ? 3 : 2,
              color: !visible ? null : (highlighted ? colorScheme.primary : colorScheme.outlineVariant),
            ),
          ),
        );

    return SizedBox(
      width: 36,
      child: Column(
        children: [
          line(!isFirst, topHighlighted),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: included ? colorScheme.primary : colorScheme.surface,
              border: Border.all(color: included ? colorScheme.primary : colorScheme.outlineVariant, width: 2),
            ),
            child: Icon(
              included && !selected ? Icons.done : icon,
              size: 18,
              color: included ? colorScheme.onPrimary : colorScheme.outline,
            ),
          ),
          line(!isLast, bottomHighlighted),
        ],
      ),
    );
  }
}

/// Small label with the status of a plan
class _StatusLabel extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;

  const _StatusLabel({required this.text, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(icon, size: 14, color: color),
          Flexible(
            child: Text(
              text,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// The packages of [plan] (see [ShopWidget])
class _PlanDetails extends ConsumerWidget {
  final PurchaseOption plan;
  final _ShopContext shop;

  const _PlanDetails({required this.plan, required this.shop});

  /// Shows [text] in a dialog with a close button. Takes the [navigator] instead of a context, since it is called after
  /// requests during which this widget might have been rebuilt.
  void _showMessage(NavigatorState navigator, String text) {
    showDialog<void>(
      context: navigator.context,
      builder: (context) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(AppLocalizations.of(context)!.close)),
        ],
      ),
    );
  }

  /// Lets the server check the cloud subscription unless it already knows that the cloud sync is unlocked
  /// (see `SyncService.confirmCloudPayment`)
  Future<void> _confirmCloud(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    try {
      final syncService = ref.read(syncServiceProvider);
      final state = await syncService.getSyncState();
      if (state == null || !state.hasCredentials || (state.payment?.isUnlocked() ?? false)) return;
      final payment = await syncService.confirmCloudPayment(state, ref.read(purchaseServiceProvider).shop);
      if (!payment.isUnlocked()) _showMessage(navigator, l10n.cloudPaymentNotConfirmed);
    } catch (e) {
      _showMessage(navigator, errorMessage(e));
    }
  }

  /// Lets the cloud server check the team subscription. The client does not know whether the server knows about it
  /// already, so it is checked whenever it is found to be active (see `SyncService.confirmTeamPayment`).
  Future<void> _confirmTeam(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    try {
      final syncService = ref.read(syncServiceProvider);
      final state = await syncService.getSyncState();
      if (state == null || !state.hasCredentials) return;
      if (!await syncService.confirmTeamPayment(state, ref.read(purchaseServiceProvider).shop)) {
        _showMessage(navigator, l10n.cloudPaymentNotConfirmed);
      }
    } catch (e) {
      _showMessage(navigator, errorMessage(e));
    }
  }

  /// Moves the purchases of the self hosted server to another domain (see `SyncService.transferDomain`).
  /// Returns whether they were moved.
  Future<bool> _transferDomain(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    final currentDomain = shop.syncState?.generateSyncDomainString();
    if (currentDomain == null) return false;
    final domains = await showDialog<TransferDomains>(
      context: context,
      builder: (_) => TransferDomainDialog(currentDomain: currentDomain),
    );
    if (domains == null) return false;
    try {
      final syncService = ref.read(syncServiceProvider);
      final state = await syncService.getSyncState();
      if (state == null || !state.hasCredentials) return false;
      await syncService.transferDomain(state, domains.oldDomain, domains.newDomain);
      _showMessage(navigator, l10n.shopTransferDomainDone(domains.newDomain));
      return true;
    } catch (e) {
      _showMessage(navigator, errorMessage(e));
      return false;
    }
  }

  /// Purchases of self hosted servers are bound to their domain (see SyncState.generateSyncAppUserId)
  Widget? _domainNotice(BuildContext context, String Function(String domain) text) {
    final syncState = shop.syncState;
    if (syncState == null || !shop.hasSync || syncState.cloudSync) return null;
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(Icons.dns_outlined, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(text(syncState.generateSyncDomainString()), style: theme.textTheme.bodyMedium)),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final requirement = shop.requirement(l10n, plan);
    // Reloads when the app user id changes (e.g. when sync is set up or the team changes)
    final key = ValueKey((plan, shop.appUserIds.of(plan.appUserIdType)));
    final onTransferDomain = shop.isSelfHosted && requirement == null ? () => _transferDomain(context, ref) : null;

    return switch (plan) {
      PurchaseOption.device => ShopWidget(
          key: key,
          purchaseOption: plan,
          restoreViaDialog: true,
          description: l10n.proDeviceDescription(platformName),
          activeText: l10n.proActiveDevice,
        ),
      PurchaseOption.sync => ShopWidget(
          key: key,
          purchaseOption: plan,
          requirement: requirement,
          description: l10n.proSyncDescription,
          notice: _domainNotice(context, l10n.proSyncDomain),
          activeText: l10n.proActiveSync,
          onTransferDomain: onTransferDomain,
        ),
      PurchaseOption.cloud => ShopWidget(
          key: key,
          purchaseOption: plan,
          requirement: requirement,
          description: l10n.cloudDescription,
          activeText: l10n.cloudActive,
          onActive: () => _confirmCloud(context, ref),
        ),
      PurchaseOption.team => ShopWidget(
          key: key,
          purchaseOption: plan,
          requirement: requirement,
          description: shop.usesCloud || !shop.hasSync ? l10n.proTeamCloudDescription : l10n.proTeamDescription,
          notice: requirement == null ? _domainNotice(context, l10n.proTeamDomain) : null,
          activeText: shop.usesCloud ? l10n.proActiveTeamCloud : l10n.proActiveTeam,
          onActive: shop.usesCloud ? () => _confirmTeam(context, ref) : null,
          onTransferDomain: onTransferDomain,
        ),
    };
  }
}
