import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/pro_provider.dart';
import '../screens/server_sync_screen.dart';
import '../screens/shop_screen.dart';

/// How the welcome dialog was closed
enum WelcomeResult {
  /// The user finished or skipped the introduction
  finished,
  /// The user already uses TimeSquirrel on another device and wants to connect this one
  syncDevice,
  /// The user wants to support TimeSquirrel
  support,
}

/// Introduces new users to TimeSquirrel with swipeable pages.
/// Shown only once on a fresh installation (see [welcomeDialogProvider]).
class WelcomeDialog extends ConsumerStatefulWidget {
  /// Narrower screens show the dialog on the whole screen
  static const fullscreenBreakpoint = 600.0;

  const WelcomeDialog({super.key});

  /// Shows the dialog and remembers that it was shown, so that it is not shown again even if the app is closed
  /// before the dialog. [context] needs a [GoRouter] to open the sync settings or the shop.
  static Future<void> show(BuildContext context, WidgetRef ref) async {
    await ref.read(AppDatabase.provider).settingsDao.saveBool(SettingsKey.welcomeShown, true);
    if (!context.mounted) return;
    final result = await showDialog<WelcomeResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const WelcomeDialog(),
    );
    if (!context.mounted) return;
    switch (result) {
      case WelcomeResult.syncDevice:
        context.push(ServerSyncScreen.path);
      case WelcomeResult.support:
        context.push(ShopScreen.path);
      case WelcomeResult.finished || null:
        break;
    }
  }

  @override
  ConsumerState<WelcomeDialog> createState() => _WelcomeDialogState();
}

class _WelcomeDialogState extends ConsumerState<WelcomeDialog> {
  static const _pageCount = 6;
  static const _pageDuration = Duration(milliseconds: 300);

  final _pageController = PageController();
  int _page = 0;
  bool _closing = false;

  bool get _isLastPage => _page == _pageCount - 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (page < 0 || page >= _pageCount) return;
    _pageController.animateToPage(page, duration: _pageDuration, curve: Curves.easeInOut);
  }

  void _next() => _goTo(_page + 1);

  void _previous() => _goTo(_page - 1);

  void _close(WelcomeResult result) {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fullscreen = MediaQuery.sizeOf(context).width < WelcomeDialog.fullscreenBreakpoint;

    final content = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): _next,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): _previous,
      },
      child: Focus(
        autofocus: true,
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Visibility.maintain(
                  visible: !_isLastPage,
                  child: TextButton(
                    onPressed: () => _close(WelcomeResult.finished),
                    child: Text(l10n.welcomeSkip),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ScrollConfiguration(
                // Swiping with the mouse, which Flutter does not do by default
                behavior: ScrollConfiguration.of(context).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (page) => setState(() => _page = page),
                  children: [
                    _buildWelcomePage(l10n),
                    _buildStartPage(l10n),
                    _buildFirstStepsPage(l10n),
                    _buildGoodToKnowPage(l10n),
                    _buildFreePage(l10n),
                    _buildSupportPage(l10n),
                  ],
                ),
              ),
            ),
            _buildNavigation(l10n),
          ],
        ),
      ),
    );

    if (fullscreen) {
      return Dialog.fullscreen(child: SafeArea(child: content));
    }
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(width: 480, height: 620, child: content),
    );
  }

  Widget _buildNavigation(AppLocalizations l10n) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Visibility.maintain(
                visible: _page > 0,
                child: TextButton(onPressed: _previous, child: Text(l10n.welcomeBack)),
              ),
            ),
          ),
          for (var i = 0; i < _pageCount; i++)
            AnimatedContainer(
              duration: _pageDuration,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == _page ? 20 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == _page ? colorScheme.primary : colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _isLastPage
                  ? FilledButton(onPressed: () => _close(WelcomeResult.finished), child: Text(l10n.welcomeGetStarted))
                  : FilledButton(onPressed: _next, child: Text(l10n.welcomeNext)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomePage(AppLocalizations l10n) {
    return _WelcomePage(
      image: Image.asset('assets/app_icon.png', width: 112, height: 112),
      title: l10n.welcomeTitle,
      text: l10n.welcomeText,
    );
  }

  Widget _buildStartPage(AppLocalizations l10n) {
    return _WelcomePage(
      image: const _PageIcon(Icons.waving_hand_outlined),
      title: l10n.welcomeStartTitle,
      children: [
        _ChoiceCard(
          icon: Icons.rocket_launch_outlined,
          title: l10n.welcomeStartNew,
          subtitle: l10n.welcomeStartNewDescription,
          onTap: _next,
        ),
        const SizedBox(height: 8),
        _ChoiceCard(
          icon: Icons.devices_outlined,
          title: l10n.welcomeStartExisting,
          subtitle: l10n.welcomeStartExistingDescription,
          onTap: () => _close(WelcomeResult.syncDevice),
        ),
      ],
    );
  }

  Widget _buildFirstStepsPage(AppLocalizations l10n) {
    return _WelcomePage(
      image: const _PageIcon(Icons.flag_outlined),
      title: l10n.welcomeFirstStepsTitle,
      children: [
        _InfoSection(icon: Icons.edit_calendar_outlined, title: l10n.welcomePlanningTitle, text: l10n.welcomePlanningText),
        const SizedBox(height: 20),
        _InfoSection(icon: Icons.play_circle_outline, title: l10n.welcomeRecordingTitle, text: l10n.welcomeRecordingText),
      ],
    );
  }

  Widget _buildGoodToKnowPage(AppLocalizations l10n) {
    return _WelcomePage(
      image: const _PageIcon(Icons.lightbulb_outline),
      title: l10n.welcomeTipsTitle,
      children: [
        _InfoSection(icon: Icons.coffee_outlined, title: l10n.welcomeBreaksTitle, text: l10n.welcomeBreaksText),
        const SizedBox(height: 20),
        _InfoSection(icon: Icons.event_repeat_outlined, title: l10n.welcomeRecurringTitle, text: l10n.welcomeRecurringText),
      ],
    );
  }

  Widget _buildFreePage(AppLocalizations l10n) {
    return _WelcomePage(
      image: const _PageIcon(Icons.celebration_outlined),
      title: l10n.welcomeFreeTitle,
      text: l10n.welcomeFreeText(Duration(milliseconds: demoPeriod).inDays),
    );
  }

  Widget _buildSupportPage(AppLocalizations l10n) {
    return _WelcomePage(
      image: const _PageIcon(Icons.favorite_outline),
      title: l10n.welcomeSupportTitle,
      text: l10n.welcomeSupportText,
      children: [
        FilledButton.tonalIcon(
          onPressed: () => _close(WelcomeResult.support),
          icon: const Icon(Icons.favorite),
          label: Text(l10n.welcomeSupportButton),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => launchUrl(Uri.parse(sourceCodeUrl), mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.code),
          label: Text(l10n.welcomeSourceCode),
        ),
      ],
    );
  }
}

/// One page of the welcome dialog: [image], [title] and [text], followed by [children]
class _WelcomePage extends StatelessWidget {
  final Widget image;
  final String title;
  final String? text;
  final List<Widget> children;

  const _WelcomePage({required this.image, required this.title, this.text, this.children = const []});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: image),
              const SizedBox(height: 24),
              Text(title, style: textTheme.headlineSmall, textAlign: TextAlign.center),
              if (text != null) ...[
                const SizedBox(height: 12),
                Text(text!, style: textTheme.bodyLarge, textAlign: TextAlign.center),
              ],
              if (children.isNotEmpty) const SizedBox(height: 24),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// Large [icon] in a tinted circle
class _PageIcon extends StatelessWidget {
  final IconData icon;

  const _PageIcon(this.icon);

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
      child: Icon(icon, size: 56, color: color),
    );
  }
}

/// A short explanation with a heading, used to list several topics on one page
class _InfoSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _InfoSection({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: theme.colorScheme.primary),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(text, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ChoiceCard({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
