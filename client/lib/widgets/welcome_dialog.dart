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
import '../theme.dart';

/// How the welcome dialog was closed
enum WelcomeResult {
  /// The user finished or skipped the introduction
  finished,
  /// The user already uses TimeSquirrel on another device and wants to connect this one
  syncDevice,
  /// The user wants to support TimeSquirrel
  support,
}

/// Introduces new users to TimeSquirrel with swipeable pages and creates their first project.
/// Shown only once on a fresh installation (see [welcomeDialogProvider]).
class WelcomeDialog extends ConsumerStatefulWidget {
  /// Narrower screens show the dialog on the whole screen
  static const fullscreenBreakpoint = 600.0;

  /// Colors that can be chosen for the first project
  static const projectColors = [
    brandOrange,
    Color(0xFFE53935),
    Color(0xFFD81B60),
    Color(0xFF8E24AA),
    Color(0xFF3949AB),
    Color(0xFF1E88E5),
    Color(0xFF00897B),
    Color(0xFF43A047),
    Color(0xFFFDD835),
    Color(0xFF6D4C41),
  ];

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
  static const _pageCount = 5;
  static const _projectPage = 2;
  static const _pageDuration = Duration(milliseconds: 300);

  final _pageController = PageController();
  final _nameController = TextEditingController();
  int _page = 0;
  Color _projectColor = WelcomeDialog.projectColors.first;
  bool _closing = false;

  bool get _isLastPage => _page == _pageCount - 1;

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (page < 0 || page >= _pageCount) return;
    // The keyboard of the project name would otherwise stay open on the next page
    FocusManager.instance.primaryFocus?.unfocus();
    _pageController.animateToPage(page, duration: _pageDuration, curve: Curves.easeInOut);
  }

  void _next() => _goTo(_page + 1);

  void _previous() => _goTo(_page - 1);

  /// Creates the project that was entered (unless the user wants to sync another device, which brings its own
  /// projects) and closes the dialog
  Future<void> _close(WelcomeResult result) async {
    if (_closing) return;
    _closing = true;
    final name = _nameController.text.trim();
    if (result != WelcomeResult.syncDevice && name.isNotEmpty) {
      final db = ref.read(AppDatabase.provider);
      final id = await db.projectDao.addProject(name: name, color: _projectColor);
      final project = await db.projectDao.getProjectById(id);
      // Preselects the project in the recording controls
      if (project != null) {
        await db.settingsDao.saveString(SettingsKey.lastRecordingProject, project.syncIdHash);
      }
    }
    if (mounted) Navigator.of(context).pop(result);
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
                  onPageChanged: (page) {
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() => _page = page);
                  },
                  children: [
                    _buildWelcomePage(l10n),
                    _buildStartPage(l10n),
                    _buildProjectPage(l10n),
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

  Widget _buildProjectPage(AppLocalizations l10n) {
    return _WelcomePage(
      image: _PageIcon(Icons.work_outline, color: _projectColor),
      title: l10n.welcomeProjectTitle,
      text: l10n.welcomeProjectText,
      children: [
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _goTo(_projectPage + 1),
          decoration: InputDecoration(
            labelText: l10n.projectName,
            hintText: l10n.projectNameHint,
            helperText: l10n.welcomeProjectOptional,
            prefixIcon: Icon(Icons.work_outline, color: _projectColor),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final color in WelcomeDialog.projectColors)
              _ColorDot(
                color: color,
                selected: color == _projectColor,
                label: l10n.color,
                onTap: () => setState(() => _projectColor = color),
              ),
          ],
        ),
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
  final Color? color;

  const _PageIcon(this.icon, {this.color});

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
      child: Icon(icon, size: 56, color: color),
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

class _ColorDot extends StatelessWidget {
  final Color color;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  const _ColorDot({required this.color, required this.selected, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: selected ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3) : null,
          ),
          child: selected ? Icon(Icons.check, size: 20, color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black) : null,
        ),
      ),
    );
  }
}
