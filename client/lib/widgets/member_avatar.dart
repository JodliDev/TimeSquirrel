import 'package:material_ui/material_ui.dart';

/// Colors of team members, used for their avatars and in the team statistics charts.
const List<Color> _memberPalette = [
  Color(0xFF4E79A7),
  Color(0xFFF28E2B),
  Color(0xFF59A14F),
  Color(0xFFB07AA1),
  Color(0xFFE15759),
  Color(0xFF76B7B2),
  Color(0xFFEDC948),
  Color(0xFF9C755F),
  Color(0xFFFF9DA7),
  Color(0xFFBAB0AC),
];

/// Assigns a color to each member, so that a member has the same color everywhere (team list and statistics).
/// Colors are assigned in the order of the user ids of the current [memberIds], so they do not change when a member
/// is renamed. [otherIds] (e.g. former members) get the colors after the current members.
Map<int, Color> memberColors(Iterable<int> memberIds, [Iterable<int> otherIds = const []]) {
  final current = memberIds.toSet().toList()..sort();
  final others = otherIds.where((id) => !current.contains(id)).toSet().toList()..sort();
  return {
    for (final (index, userId) in [...current, ...others].indexed) userId: _memberPalette[index % _memberPalette.length],
  };
}

/// Up to two initials of [label]: the first letters of the first and last word, or the first letter of a single word.
String memberInitials(String label) {
  final words = label.trim().split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  String first(String word) => String.fromCharCodes(word.runes.take(1)).toUpperCase();
  return words.length == 1 ? first(words.first) : first(words.first) + first(words.last);
}

/// A circle with the initials of a team member in the member's color, optionally with a badge for admins.
class MemberAvatar extends StatelessWidget {
  final String label;
  final Color color;
  final bool isAdmin;
  final double radius;

  const MemberAvatar({super.key, required this.label, required this.color, this.isAdmin = false, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black87;
    final textStyle = theme.textTheme.titleSmall;
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: color,
      child: Text(
        memberInitials(label),
        style: textStyle?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
          // Scaled with the avatar (the style fits the default radius)
          fontSize: textStyle.fontSize == null ? null : textStyle.fontSize! * radius / 20,
        ),
      ),
    );
    if (!isAdmin) return avatar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -4,
          bottom: -4,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(color: theme.colorScheme.surface, shape: BoxShape.circle),
            child: Icon(Icons.admin_panel_settings, size: 14, color: theme.colorScheme.primary),
          ),
        ),
      ],
    );
  }
}
