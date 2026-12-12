import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Option of the autocomplete of [TaskTagsField].
/// Not comparable, so that the same tag can be selected again after it was removed
/// ([RawAutocomplete] ignores selecting the option that is already selected).
class _TagOption {
  final String tag;

  _TagOption(this.tag);
}

/// Edits the [tags] of a Task entry: the tags are shown as removable chips above a text field.
/// Typing filters [suggestions] (tags that are already used elsewhere). Pressing Enter or selecting
/// a suggestion adds the tag. A typed tag that matches a suggestion apart from its case uses the
/// spelling of the suggestion, so tasks end up in the same group of the task list.
///
/// Text that was typed but not added yet stays in [controller], see [addTag] for adding it when saving.
class TaskTagsField extends StatelessWidget {
  final List<String> tags;
  final Iterable<String> suggestions;
  final ValueChanged<List<String>> onChanged;
  final TextEditingController controller;
  final FocusNode focusNode;

  const TaskTagsField({
    super.key,
    required this.tags,
    required this.suggestions,
    required this.onChanged,
    required this.controller,
    required this.focusNode,
  });

  /// Returns [tags] with the trimmed [tag] added, or [tags] itself if [tag] is empty or already included (ignoring case).
  /// If [tag] matches one of [suggestions] apart from its case, the suggestion is added instead.
  static List<String> addTag(List<String> tags, String tag, Iterable<String> suggestions) {
    final trimmed = tag.trim();
    if (trimmed.isEmpty) return tags;
    final lower = trimmed.toLowerCase();
    if (tags.any((t) => t.toLowerCase() == lower)) return tags;
    final known = suggestions.where((t) => t.toLowerCase() == lower).firstOrNull;
    return [...tags, known ?? trimmed];
  }

  void _add(String tag) {
    final newTags = addTag(tags, tag, suggestions);
    if (!identical(newTags, tags)) onChanged(newTags);
    controller.clear();
  }

  Iterable<_TagOption> _options(TextEditingValue value) {
    final query = value.text.trim().toLowerCase();
    final used = tags.map((t) => t.toLowerCase()).toSet();
    final matches = (suggestions.where((t) => !used.contains(t.toLowerCase()) && t.toLowerCase().contains(query)).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));
    final isNew = query.isNotEmpty && !used.contains(query) && !suggestions.any((t) => t.toLowerCase() == query);
    return [
      // The typed text comes first, so Enter adds it as typed
      if (isNew) value.text.trim(),
      ...matches,
    ].map(_TagOption.new);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RawAutocomplete<_TagOption>(
          textEditingController: controller,
          focusNode: focusNode,
          optionsBuilder: _options,
          displayStringForOption: (option) => option.tag,
          onSelected: (option) => _add(option.tag),
          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) => TextField(
            controller: controller,
            focusNode: focusNode,
            decoration: InputDecoration(
              labelText: l10n.taskTags,
              hintText: l10n.addTaskTagHint,
              prefixIcon: const Icon(Icons.sell_outlined),
            ),
            // Selects the highlighted option, or adds the typed text if no options are shown
            onSubmitted: (_) {
              onFieldSubmitted();
              if (controller.text.isNotEmpty) _add(controller.text);
              focusNode.requestFocus();
            },
          ),
          optionsViewBuilder: (context, onSelected, options) => Align(
            alignment: AlignmentDirectional.topStart,
            child: Material(
              elevation: 4,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200, maxWidth: 280),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: [
                    for (final (index, option) in options.indexed)
                      Builder(builder: (context) {
                        final highlighted = AutocompleteHighlightedOption.of(context) == index;
                        return ListTile(
                          dense: true,
                          selected: highlighted,
                          leading: const Icon(Icons.sell_outlined, size: 18),
                          title: Text(option.tag),
                          onTap: () => onSelected(option),
                        );
                      }),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tag in tags)
                InputChip(
                  label: Text(tag),
                  deleteButtonTooltipMessage: l10n.removeTaskTag,
                  onDeleted: () => onChanged(tags.where((t) => t != tag).toList()),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
