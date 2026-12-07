import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../methods.dart';
import 'stat_container.dart';

/// A node in one column of a [SankeyChart].
typedef SankeyNode = ({Object id, String label, Color color});

/// A flow of [value] from the node [from] in the left column to the node [to] in the right column.
typedef SankeyLink = ({Object from, Object to, Duration value});

const double _nodeWidth = 12;
const double _nodeGap = 10;
const double _labelGap = 6;
const double _maxLabelWidth = 150;
const double _rowHeight = 30;
const double _minHeight = 220;

/// Two-column Sankey diagram showing how durations flow from the [left] to the [right] nodes.
/// The height of a node is the sum of its links. Nodes without links are hidden.
class SankeyChart extends StatefulWidget {
  final List<SankeyNode> left;
  final List<SankeyNode> right;
  final List<SankeyLink> links;
  final String? leftTitle;
  final String? rightTitle;

  const SankeyChart({
    super.key,
    required this.left,
    required this.right,
    required this.links,
    this.leftTitle,
    this.rightTitle,
  });

  @override
  State<SankeyChart> createState() => _SankeyChartState();
}

class _SankeyChartState extends State<SankeyChart> {
  _SankeyLayout? _layout;

  /// The hovered or tapped node or link and the position of the pointer.
  _SankeyHit? _hit;
  Offset _pointer = Offset.zero;

  @override
  void didUpdateWidget(SankeyChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The hit refers to nodes of the old layout
    _layout = null;
    _hit = null;
  }

  void _updateHit(Offset position) {
    final hit = _layout?.hitTest(position);
    setState(() {
      _hit = hit;
      _pointer = position;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final links = widget.links.where((link) => link.value > Duration.zero).toList();
    final left = widget.left.where((node) => links.any((link) => link.from == node.id)).toList();
    final right = widget.right.where((node) => links.any((link) => link.to == node.id)).toList();
    if (links.isEmpty) return const NoStatData(height: _minHeight);

    final height = max(_minHeight, max(left.length, right.length) * _rowHeight);
    final titleStyle = theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.leftTitle != null || widget.rightTitle != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text(widget.leftTitle ?? '', style: titleStyle), Text(widget.rightTitle ?? '', style: titleStyle)],
            ),
          ),
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, height);
              if (_layout?.size != size) {
                _layout = _SankeyLayout(left, right, links, size);
                _hit = null;
              }
              final layout = _layout!;
              return MouseRegion(
                onHover: (event) => _updateHit(event.localPosition),
                onExit: (_) => setState(() => _hit = null),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) => _updateHit(details.localPosition),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _SankeyPainter(
                            layout: layout,
                            hit: _hit,
                            labelStyle: theme.textTheme.bodySmall!,
                            valueStyle: theme.textTheme.labelSmall!.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ),
                      if (_hit != null) _buildTooltip(theme, _hit!, constraints.maxWidth, height),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTooltip(ThemeData theme, _SankeyHit hit, double width, double height) {
    final text = switch (hit) {
      _LinkHit(:final link) => '${link.from.node.label} → ${link.to.node.label}\n${formatDuration(link.value)}',
      _NodeHit(:final node) => '${node.node.label}\n${formatDuration(node.value)}',
    };
    final onLeft = _pointer.dx > width / 2;
    final above = _pointer.dy > height / 2;
    return Positioned(
      left: onLeft ? null : _pointer.dx + 12,
      right: onLeft ? width - _pointer.dx + 12 : null,
      top: above ? null : _pointer.dy + 12,
      bottom: above ? height - _pointer.dy + 12 : null,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(color: theme.colorScheme.inverseSurface, borderRadius: BorderRadius.circular(4)),
          child: Text(text, style: TextStyle(color: theme.colorScheme.onInverseSurface, fontSize: 12)),
        ),
      ),
    );
  }
}

class _NodeLayout {
  final SankeyNode node;
  final bool isLeft;
  Duration value = Duration.zero;
  late Rect rect;

  _NodeLayout(this.node, this.isLeft);
}

class _LinkLayout {
  final _NodeLayout from;
  final _NodeLayout to;
  final Duration value;
  late Path path;

  _LinkLayout(this.from, this.to, this.value);
}

sealed class _SankeyHit {}

class _NodeHit extends _SankeyHit {
  final _NodeLayout node;

  _NodeHit(this.node);

  @override
  bool operator ==(Object other) => other is _NodeHit && other.node == node;

  @override
  int get hashCode => node.hashCode;
}

class _LinkHit extends _SankeyHit {
  final _LinkLayout link;

  _LinkHit(this.link);

  @override
  bool operator ==(Object other) => other is _LinkHit && other.link == link;

  @override
  int get hashCode => link.hashCode;
}

/// Positions of all nodes and links of a [SankeyChart] of [size].
class _SankeyLayout {
  final Size size;
  final double labelWidth;
  final List<_NodeLayout> left;
  final List<_NodeLayout> right;
  final List<_LinkLayout> links = [];

  _SankeyLayout(List<SankeyNode> leftNodes, List<SankeyNode> rightNodes, List<SankeyLink> sankeyLinks, this.size)
    : labelWidth = min(_maxLabelWidth, size.width * 0.25),
      left = [for (final node in leftNodes) _NodeLayout(node, true)],
      right = [for (final node in rightNodes) _NodeLayout(node, false)] {
    final leftById = {for (final node in left) node.node.id: node};
    final rightById = {for (final node in right) node.node.id: node};
    for (final link in sankeyLinks) {
      final from = leftById[link.from];
      final to = rightById[link.to];
      if (from == null || to == null) continue;
      links.add(_LinkLayout(from, to, link.value));
      from.value += link.value;
      to.value += link.value;
    }

    final total = left.fold(Duration.zero, (sum, node) => sum + node.value).inMicroseconds;
    final gaps = (max(left.length, right.length) - 1) * _nodeGap;
    final scale = max(0.0, size.height - gaps) / max(1, total);
    _placeColumn(left, labelWidth, scale);
    _placeColumn(right, size.width - labelWidth - _nodeWidth, scale);

    // Stack the links of each node in the order of the nodes on the other side, which minimizes crossings
    final sourceOffsets = {for (final node in left) node: node.rect.top};
    final targetOffsets = {for (final node in right) node: node.rect.top};
    final byTarget = [...links]..sort((a, b) => right.indexOf(a.to).compareTo(right.indexOf(b.to)));
    final bySource = [...links]..sort((a, b) => left.indexOf(a.from).compareTo(left.indexOf(b.from)));
    final sourceTops = <_LinkLayout, double>{};
    final targetTops = <_LinkLayout, double>{};
    for (final link in byTarget) {
      sourceTops[link] = sourceOffsets[link.from]!;
      sourceOffsets[link.from] = sourceOffsets[link.from]! + link.value.inMicroseconds * scale;
    }
    for (final link in bySource) {
      targetTops[link] = targetOffsets[link.to]!;
      targetOffsets[link.to] = targetOffsets[link.to]! + link.value.inMicroseconds * scale;
    }

    final x0 = labelWidth + _nodeWidth;
    final x1 = size.width - labelWidth - _nodeWidth;
    final xMid = (x0 + x1) / 2;
    for (final link in links) {
      final thickness = link.value.inMicroseconds * scale;
      final y0 = sourceTops[link]!;
      final y1 = targetTops[link]!;
      link.path = Path()
        ..moveTo(x0, y0)
        ..cubicTo(xMid, y0, xMid, y1, x1, y1)
        ..lineTo(x1, y1 + thickness)
        ..cubicTo(xMid, y1 + thickness, xMid, y0 + thickness, x0, y0 + thickness)
        ..close();
    }
  }

  void _placeColumn(List<_NodeLayout> nodes, double x, double scale) {
    final used = nodes.fold(0.0, (sum, node) => sum + node.value.inMicroseconds * scale) + (nodes.length - 1) * _nodeGap;
    var y = max(0.0, (size.height - used) / 2);
    for (final node in nodes) {
      final height = node.value.inMicroseconds * scale;
      node.rect = Rect.fromLTWH(x, y, _nodeWidth, height);
      y += height + _nodeGap;
    }
  }

  _SankeyHit? hitTest(Offset position) {
    for (final node in [...left, ...right]) {
      // Thin nodes are hard to hit, so their hit area is enlarged
      if (node.rect.inflate(max(0, (8 - node.rect.height) / 2) + 2).contains(position)) return _NodeHit(node);
    }
    for (final link in links.reversed) {
      if (link.path.contains(position)) return _LinkHit(link);
    }
    return null;
  }
}

class _SankeyPainter extends CustomPainter {
  final _SankeyLayout layout;
  final _SankeyHit? hit;
  final TextStyle labelStyle;
  final TextStyle valueStyle;

  _SankeyPainter({required this.layout, required this.hit, required this.labelStyle, required this.valueStyle});

  bool _isHighlighted(_LinkLayout link) => switch (hit) {
    null => false,
    _LinkHit(link: final hovered) => hovered == link,
    _NodeHit(:final node) => link.from == node || link.to == node,
  };

  @override
  void paint(Canvas canvas, Size size) {
    for (final link in layout.links) {
      final alpha = hit == null ? 0.4 : (_isHighlighted(link) ? 0.7 : 0.12);
      final bounds = link.path.getBounds();
      final paint = Paint()
        ..shader = LinearGradient(
          colors: [link.from.node.color.withValues(alpha: alpha), link.to.node.color.withValues(alpha: alpha)],
        ).createShader(bounds);
      canvas.drawPath(link.path, paint);
    }

    for (final node in [...layout.left, ...layout.right]) {
      final rect = node.rect.height < 1 ? Rect.fromLTWH(node.rect.left, node.rect.top, _nodeWidth, 1) : node.rect;
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(2)), Paint()..color = node.node.color);
      _paintLabel(canvas, node);
    }
  }

  /// Paints the label and value next to [node] if they fit into its space.
  void _paintLabel(Canvas canvas, _NodeLayout node) {
    final maxWidth = layout.labelWidth - _labelGap;
    if (maxWidth <= 0) return;
    final align = node.isLeft ? TextAlign.right : TextAlign.left;
    TextPainter build(String text, TextStyle style) => TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);

    final label = build(node.node.label, labelStyle);
    final value = build(formatDuration(node.value), valueStyle);
    final space = node.rect.height + _nodeGap;
    final lines = [
      if (space >= label.height) label,
      if (space >= label.height + value.height) value,
    ];
    if (lines.isEmpty) return;

    final textHeight = lines.fold(0.0, (sum, line) => sum + line.height);
    var y = node.rect.center.dy - textHeight / 2;
    for (final line in lines) {
      final x = node.isLeft ? node.rect.left - _labelGap - line.width : node.rect.right + _labelGap;
      line.paint(canvas, Offset(x, y));
      y += line.height;
    }
  }

  @override
  bool shouldRepaint(_SankeyPainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.hit != hit ||
      oldDelegate.labelStyle != labelStyle ||
      oldDelegate.valueStyle != valueStyle;
}
