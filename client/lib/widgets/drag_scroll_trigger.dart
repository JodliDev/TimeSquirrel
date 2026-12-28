import 'dart:async';

import 'package:flutter/widgets.dart';

/// An area that repeatedly calls [onTrigger] while something is dragged over it, e.g. to scroll at the edge of a view.
/// It never accepts what is dragged, so the drag targets below it still receive it.
class DragScrollTrigger extends StatefulWidget {
  final double height;
  final Duration delay;
  final VoidCallback onTrigger;

  const DragScrollTrigger({super.key, required this.height, required this.delay, required this.onTrigger});

  @override
  State<DragScrollTrigger> createState() => _DragScrollTriggerState();
}

class _DragScrollTriggerState extends State<DragScrollTrigger> {
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DragTarget<Object>(
      onWillAcceptWithDetails: (_) {
        _timer?.cancel();
        _timer = Timer.periodic(widget.delay, (_) => widget.onTrigger());
        return false;
      },
      onLeave: (_) => _timer?.cancel(),
      builder: (context, candidates, rejected) => SizedBox(height: widget.height, width: double.infinity),
    );
  }
}
