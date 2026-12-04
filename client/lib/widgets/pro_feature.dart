import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';

/// Please consider that I am a sole developer who put a lot of heart into this app.
/// So, if can afford it, please consider supporting this app :)
class ProFeature extends ConsumerWidget {
  final Widget child;
  final AlignmentGeometry alignment;

  const ProFeature({
    super.key,
    required this.child,
    this.alignment = AlignmentGeometry.center,
  });

  static const _greyscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0,      0,      0,      1, 0,
  ]);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pro = ref.watch(proProvider);
    return switch (pro.value ?? ProState.free) {
      ProState.pro => child,
      ProState.demo => _buildDemo(context),
      ProState.free => _buildFree(context),
    };
  }

  Widget _buildDemo(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Stack(
      alignment: AlignmentGeometry.center,
      clipBehavior: Clip.none,
      children: [
        Material(
          elevation: 1,
          color: colorScheme.surfaceContainer,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          child: child,
        ),
        Positioned(
          top: 0,
          left: 0,
          child: Icon(Icons.workspace_premium,
            size: 16,
            color: colorScheme.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildFree(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: ExcludeFocus(
        child: AbsorbPointer(
          child: Stack(
            alignment: AlignmentGeometry.center,
            clipBehavior: Clip.none,
            children: [
              ColorFiltered(
                colorFilter: _greyscale,
                child: Opacity(opacity: 0.5, child: child),
              ),
              Positioned(
                top: 0,
                left: 0,
                child: Icon(Icons.workspace_premium,
                  size: 16,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
