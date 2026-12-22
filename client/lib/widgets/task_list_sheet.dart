import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';

import 'task_list.dart';

/// Bottom sheet showing the [TaskList] of [projectHashId] below [title], with the tasks that have begun on [day].
class TaskListSheet {
  static Future<void> show(BuildContext context, {required Project project, required DateTime day}) {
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
              Text(project.name, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              TaskList(projectHashId: project.syncIdHash, fontSize: 14, visibleOn: day),
            ],
          ),
        ),
      ),
    );
  }
}
