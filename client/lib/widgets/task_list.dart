import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/tasks_provider.dart';
import 'project_autocomplete_form_field.dart';
import 'task_add_button.dart';
import 'task_entry_row.dart';

/// List of the Task entries of [projectId], followed by a button to add a new Task entry.
/// If [visibleOn] is set, only tasks that have begun on that day are shown (see [Task.beginDate]).
/// Otherwise all tasks are shown, and tasks that have not begun yet show their begin date.
/// If [showProjectSelector] is set, a small button next to the add button opens a menu
/// for showing the tasks of a different project. The selection is local to this list
/// and is reset when [projectId] changes.
class TaskList extends ConsumerStatefulWidget {
  final int projectId;
  final double fontSize;
  final DateTime? visibleOn;
  final bool showProjectSelector;

  const TaskList({
    super.key,
    required this.projectId,
    this.fontSize = 10,
    this.visibleOn,
    this.showProjectSelector = false,
  });

  @override
  ConsumerState<TaskList> createState() => _TaskListState();
}

class _TaskListState extends ConsumerState<TaskList> {
  /// Project selected via the dropdown menu, overriding [TaskList.projectId]
  int? _selectedProjectId;

  @override
  void didUpdateWidget(covariant TaskList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId) {
      _selectedProjectId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final projectId = _selectedProjectId ?? widget.projectId;
    final day = widget.visibleOn;
    final provider = day == null
        ? tasksForProjectProvider(projectId)
        : visibleTasksForProjectProvider((projectId: projectId, day: normalizeDate(day)));
    final tasks = ref.watch(provider).asData?.value ?? const <Task>[];
    final project = ref.watch(projectProvider(projectId)).asData?.value;

    Widget taskRow(Widget child) => SizedBox(
      child: Align(alignment: Alignment.center, child: child),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final task in tasks)
          taskRow(TaskEntryRow(
            task: task,
            showBeginDate: day == null,
          )),
        taskRow(Row(
          children: [
            Expanded(
              child: TaskAddButton(
                projectId: projectId,
                color: project?.color,
              ),
            ),
            if (widget.showProjectSelector)
              ProjectAutocompleteFormField(
                tiny: true,
                createTable: tasksTable,
                value: projectId,
                onChanged: (project) => setState(() => _selectedProjectId = project.id),
              ),
          ],
        )),
      ],
    );
  }
}
