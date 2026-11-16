import 'package:material_ui/material_ui.dart';

import 'task_list.dart';

/// Bottom sheet showing the [TaskList] of [projectId] below [description].
class TaskListSheet {
  static Future<void> show(BuildContext context, {required int projectId, required String title}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              TaskList(projectId: projectId, fontSize: 14),
            ],
          ),
        ),
      ),
    );
  }
}
