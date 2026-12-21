import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/pro_provider.dart';
import '../providers/sync_service_provider.dart';
import '../purchases/purchase_values.dart';
import '../widgets/shop_widget.dart';

/// Shop for all plans ([PurchaseOption]s). The plans are listed from the smallest to the largest one, each including
/// the ones before it. The packages of the selected plan are shown below the list. Every plan can be bought, even
/// without sync or a team, since all purchases are made with the own app user id (see [PurchaseSource.own]).
/// Everything is loaded from RevenueCat once (see [ShopData]), selecting another plan loads nothing.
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
  final TeamState? teamState;
  final List<Entitlement> entitlements;

  /// Number of members of the team, null if unknown or not in a team
  final int? teamMemberCount;

  const _ShopContext(this.syncState, this.teamState, this.entitlements, this.teamMemberCount);

  bool get hasSync => syncState?.hasCredentials ?? false;
  bool get hasTeam => hasSync && (teamState?.isMember ?? false);
  bool get usesCloud => hasSync && (syncState?.cloudSync ?? false);

  bool isActive(PurchaseOption plan) => entitlements.any((entitlement) => entitlement.identifier == plan.entitlement);

  bool isIncluded(PurchaseOption plan) => plan.includedIn().any(isActive);

  /// Teams of self hosted servers do not get the cloud sync
  bool get isSelfHosted => hasSync && !usesCloud;

  /// Whether the team has more members than [PurchaseOption.team5] allows
  bool get exceedsTeam5 => teamMemberCount != null && teamMemberCount! > team5MemberLimit;

  /// Whether [selected] unlocks everything of [plan]
  bool includes(PurchaseOption selected, PurchaseOption plan) =>
      plan.index <= selected.index && !(isSelfHosted && selected.isTeam && plan == PurchaseOption.cloud);
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  /// Chosen once everything is loaded, so that the selection does not change after a purchase
  PurchaseOption? _selected;

  /// Null while loading
  ShopData? _data;
  bool _loadingFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the entitlements, and the packages if they were not loaded yet
  Future<void> _load() async {
    final service = ref.read(purchaseServiceProvider);
    if (!service.purchasesSupported) {
      setState(() => _data = const ShopData());
      return;
    }
    setState(() => _loadingFailed = false);
    try {
      final appUserId = await service.getOwnAppUserId();
      final (entitlements, packages) = await (
        service.loadActiveEntitlements(teamMemberCount: ref.read(teamMemberCountProvider)),
        _data != null ? Future.value(_data!.packages) : service.loadAllPackages(appUserId),
      ).wait;
      if (!mounted) return;
      setState(() => _data = ShopData(
            appUserId: appUserId,
            entitlements: [for (final list in entitlements.values) ...list],
            ownIsActive: entitlements[PurchaseSource.own]!.isNotEmpty,
            packages: packages,
          ));
    } catch (_) {
      if (mounted) {
        setState(() {
          _data = null;
          _loadingFailed = true;
        });
      }
    }
  }

  /// The largest active plan, or the plan that fits the setup of the user best
  PurchaseOption _defaultPlan(_ShopContext shop) {
    final active = PurchaseOption.values.reversed.where(shop.isActive).firstOrNull;
    if (active != null) return active;
    if (shop.hasTeam) return shop.exceedsTeam5 ? PurchaseOption.teamUnlimited : PurchaseOption.team5;
    if (shop.usesCloud) return PurchaseOption.cloud;
    if (shop.hasSync) return PurchaseOption.sync;
    return PurchaseOption.device;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final syncState = ref.watch(syncStateProvider);
    final teamState = ref.watch(teamStateProvider);
    final teamMemberCount = ref.watch(teamMemberCountProvider);
    // Team subscriptions only count for teams that are small enough (see memberLimitOf)
    ref.listen(teamMemberCountProvider, (_, __) => _load());
    final data = _data;

    // Sync and team state are only read for the default plan and the descriptions, the shop does not wait for them
    final shop = _ShopContext(syncState.value, teamState.value, data?.entitlements ?? [], teamMemberCount);
    final selected = data == null ? null : (_selected ??= widget.initialPlan ?? _defaultPlan(shop));

    return Scaffold(
      appBar: AppBar(title: Text(l10n.shop)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: data == null || selected == null
                ? Center(
                    child: _loadingFailed
                        ? ShopMessage(
                            icon: Icons.cloud_off_outlined,
                            text: l10n.shopLoadingFailed,
                            action: ElevatedButton.icon(
                              onPressed: _load,
                              icon: const Icon(Icons.refresh),
                              label: Text(l10n.retry),
                            ),
                          )
                        : const CircularProgressIndicator(),
                  )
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
                              _PlanDetails(plan: selected, shop: shop, data: data, onReload: _load),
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
      PurchaseOption.team5 => l10n.shopPlanTeam5(team5MemberLimit),
      PurchaseOption.teamUnlimited => l10n.shopPlanTeam,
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
      PurchaseOption.team5 => (Icons.group_outlined, l10n.shopPlanTeam5Summary(team5MemberLimit)),
      PurchaseOption.teamUnlimited => (Icons.groups_outlined, l10n.shopPlanTeamSummary),
    };

    final status = shop.isActive(plan)
        ? _StatusLabel(text: l10n.shopPlanActive, icon: Icons.check_circle, color: colorScheme.primary)
        : shop.isIncluded(plan)
            ? _StatusLabel(text: l10n.shopPlanIncluded, icon: Icons.check, color: theme.hintColor)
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
class _PlanDetails extends StatelessWidget {
  final PurchaseOption plan;
  final _ShopContext shop;
  final ShopData data;
  final Future<void> Function() onReload;

  const _PlanDetails({required this.plan, required this.shop, required this.data, required this.onReload});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // The same ShopWidget is kept for all plans, so that a pending purchase is only checked once
    ShopWidget shopWidget({required String description, required String activeText}) => ShopWidget(
          purchaseOption: plan,
          data: data,
          onReload: onReload,
          description: description,
          activeText: activeText,
        );

    return switch (plan) {
      PurchaseOption.device => shopWidget(
          description: l10n.proDeviceDescription(platformName),
          activeText: l10n.proActiveDevice,
        ),
      PurchaseOption.sync => shopWidget(
          description: l10n.proSyncDescription,
          activeText: l10n.proActiveSync,
        ),
      PurchaseOption.cloud => shopWidget(
          description: l10n.cloudDescription,
          activeText: l10n.cloudActive,
        ),
      PurchaseOption.team5 => shopWidget(
          description: [
            shop.usesCloud || !shop.hasSync
                ? l10n.proTeam5CloudDescription(team5MemberLimit)
                : l10n.proTeam5Description(team5MemberLimit),
            if (shop.exceedsTeam5) l10n.proTeam5TooManyMembers(shop.teamMemberCount!),
          ].join('\n\n'),
          activeText: shop.usesCloud ? l10n.proActiveTeamCloud : l10n.proActiveTeam,
        ),
      PurchaseOption.teamUnlimited => shopWidget(
          description: shop.usesCloud || !shop.hasSync ? l10n.proTeamCloudDescription : l10n.proTeamDescription,
          activeText: shop.usesCloud ? l10n.proActiveTeamCloud : l10n.proActiveTeam,
        ),
    };
  }
}
