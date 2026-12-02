import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Completes once the first frame was rendered.
/// Startup work that is not needed for the first screen waits for it, so it does not delay what the user sees first.
final firstFrameRenderedProvider = FutureProvider<void>((ref) => WidgetsBinding.instance.endOfFrame);
