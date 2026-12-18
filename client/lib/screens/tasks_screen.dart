import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../database/task/task_filter.dart';
import '../drawer.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import '../providers/sync_service_provider.dart';
import '../providers/tasks_provider.dart';
import '../providers/team_info_provider.dart';
import '../widgets/task_list.dart';

/// All tasks, grouped by project (sorted by name). Each group is a [TaskList] and can be collapsed.
/// The tasks can be filtered by text, done state and (in a team) by the member they are assigned to (see [TaskFilter]).
/// Only the projects with (matching) tasks are shown.
class TasksScreen extends ConsumerStatefulWidget {
  static const path = '/tasks';

  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  final _searchController = TextEditingController();
  var _filter = const TaskFilter();

  /// syncIdHashes of the collapsed projects
  final _collapsedProjects = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _setFilter(TaskFilter filter) => setState(() => _filter = filter);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isMember = ref.watch(teamStateProvider).value?.isMember ?? false;
    // The assignment filter is only offered in a team
    final filter = isMember ? _filter : _filter.copyWith(assignedTo: () => null);

    final projects = [...ref.watch(allProjectsProvider).value ?? const <Project>[]]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final matchingTasks = <String, List<Task>>{};
    for (final task in ref.watch(allTasksProvider).value ?? const <Task>[]) {
      if (filter.matches(task)) (matchingTasks[task.projectHashId] ??= []).add(task);
    }
    final shownProjects = projects.where((p) => matchingTasks.containsKey(p.syncIdHash)).toList();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.tasks)),
      drawer: const CategoriesDrawer(),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: _FilterBar(
              searchController: _searchController,
              filter: _filter,
              showAssignee: isMember,
              onChanged: _setFilter,
            ),
          ),
          Expanded(
            child: shownProjects.isEmpty
                ? Center(child: Text(filter.isEmpty ? l10n.noTasks : l10n.noMatchingTasks))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 80),
                    children: [
                      for (final project in shownProjects) ...[
                        _ProjectHeader(
                          project: project,
                          tasks: matchingTasks[project.syncIdHash] ?? const [],
                          collapsed: _collapsedProjects.contains(project.syncIdHash),
                          onTap: () => setState(() {
                            if (!_collapsedProjects.remove(project.syncIdHash)) _collapsedProjects.add(project.syncIdHash);
                          }),
                        ),
                        if (!_collapsedProjects.contains(project.syncIdHash))
                          Padding(
                            padding: const EdgeInsets.only(left: 16),
                            child: TaskList(projectHashId: project.syncIdHash, fontSize: 14, filter: filter, showAddButton: false),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Search field and the menus for the done state and the assigned member.
/// On wide screens they are in one row, otherwise the menus are below the search field.
class _FilterBar extends ConsumerWidget {
  final TextEditingController searchController;
  final TaskFilter filter;

  /// Whether the assignment filter is offered (only in a team)
  final bool showAssignee;
  final ValueChanged<TaskFilter> onChanged;

  const _FilterBar({required this.searchController, required this.filter, required this.showAssignee, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    final search = SearchBar(
      controller: searchController,
      hintText: l10n.taskFilterSearch,
      elevation: const WidgetStatePropertyAll(0),
      constraints: const BoxConstraints(minHeight: 40, maxHeight: 40),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
      leading: const Icon(Icons.search, size: 20),
      trailing: [
        if (filter.search.isNotEmpty)
          IconButton(
            icon: const Icon(Icons.clear, size: 20),
            tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
            onPressed: () {
              searchController.clear();
              onChanged(filter.copyWith(search: ''));
            },
          ),
      ],
      onChanged: (search) => onChanged(filter.copyWith(search: search)),
    );

    final statusLabels = {
      TaskStatusFilter.all: l10n.taskFilterAll,
      TaskStatusFilter.open: l10n.taskFilterOpen,
      TaskStatusFilter.completed: l10n.taskFilterCompleted,
    };
    final menus = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: [
        _FilterMenuChip<TaskStatusFilter>(
          icon: Icons.check_circle_outline,
          label: statusLabels[filter.status]!,
          isActive: filter.status != TaskStatusFilter.all,
          value: filter.status,
          options: statusLabels,
          onSelected: (status) => onChanged(filter.copyWith(status: status)),
        ),
        if (showAssignee) _buildAssigneeMenu(l10n, ref),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= 500
          ? Row(children: [Expanded(child: search), const SizedBox(width: 12), menus])
          : Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [search, const SizedBox(height: 8), menus],
            ),
    );
  }

  /// Menu of the team members, the user first
  Widget _buildAssigneeMenu(AppLocalizations l10n, WidgetRef ref) {
    final ownUserId = ref.watch(syncStateProvider).value?.userId;
    final members = ref.watch(teamInfoProvider).value?.members ?? const <TeamMember>[];
    final self = members.where((member) => member.userId == ownUserId);
    final others = members.where((member) => member.userId != ownUserId).toList()
      ..sort((a, b) => a.userLabel.toLowerCase().compareTo(b.userLabel.toLowerCase()));
    final labels = <int?, String>{
      null: l10n.taskFilterAnyone,
      for (final member in self) member.userId: l10n.teamMemberSelf(member.userLabel),
      for (final member in others) member.userId: member.userLabel,
    };
    final assignedTo = filter.assignedTo;

    return _FilterMenuChip<int?>(
      icon: Icons.person_outline,
      // E.g. a member that left the team
      label: assignedTo == null ? l10n.taskFilterAssignedTo : labels[assignedTo] ?? l10n.formerTeamMember,
      isActive: assignedTo != null,
      value: assignedTo,
      options: labels,
      onSelected: (userId) => onChanged(filter.copyWith(assignedTo: () => userId)),
    );
  }
}

/// Chip that shows the selected option of a filter and opens a menu with all [options] (values and their labels).
/// Highlighted while [isActive], i.e. while the filter hides tasks.
class _FilterMenuChip<T> extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onSelected;

  const _FilterMenuChip({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.value,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        for (final MapEntry(key: option, value: optionLabel) in options.entries)
          MenuItemButton(
            leadingIcon: option == value ? const Icon(Icons.check, size: 18) : const SizedBox(width: 18),
            onPressed: () => onSelected(option),
            child: Text(optionLabel),
          ),
      ],
      builder: (context, controller, _) => FilterChip(
        avatar: Icon(icon, size: 18),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(label, overflow: TextOverflow.ellipsis),
            ),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
        selected: isActive,
        showCheckmark: false,
        onSelected: (_) => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

/// Header of the group of [project] that collapses or expands the group when tapped.
/// Shows how many of the shown [tasks] are done.
class _ProjectHeader extends StatelessWidget {
  final Project project;
  final List<Task> tasks;
  final bool collapsed;
  final VoidCallback onTap;

  const _ProjectHeader({required this.project, required this.tasks, required this.collapsed, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;

    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 10, 4),
        child: Row(
          children: [
            Icon(collapsed ? Icons.chevron_right : Icons.expand_more, color: color),
            const SizedBox(width: 6),
            CircleAvatar(backgroundColor: project.color, radius: 7),
            const SizedBox(width: 8),
            Expanded(
              child: Text(project.name, style: theme.textTheme.titleMedium, overflow: TextOverflow.ellipsis, maxLines: 1),
            ),
            Text(
              '${tasks.where((task) => task.isDone).length} / ${tasks.length}',
              style: theme.textTheme.labelMedium?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
