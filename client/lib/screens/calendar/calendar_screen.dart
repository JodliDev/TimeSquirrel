import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../database/database.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../providers/timeblocks_provider.dart';
import '../home/drawer.dart';
import 'timeblock_dialog.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  CalendarFormat _calendarFormat = CalendarFormat.week;
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Scroll to current hour (e.g. 8 AM or now)
      final currentHour = DateTime.now().hour;
      final targetHour = currentHour > 2 ? currentHour - 1 : 0;
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(targetHour * 70.0);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onDaySelected(DateTime selectedDay, DateTime focusedDay) {
    if (!isSameDay(_selectedDay, selectedDay)) {
      setState(() {
        _selectedDay = selectedDay;
        _focusedDay = focusedDay;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final timeblocksAsync = ref.watch(allTimeblocksProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.calendar),
        actions: [
          IconButton(
            icon: const Icon(Icons.today),
            tooltip: l10n.jumpToToday,
            onPressed: () {
              setState(() {
                _focusedDay = DateTime.now();
                _selectedDay = DateTime.now();
              });
            },
          ),
        ],
      ),
      drawer: const CategoriesDrawer(),
      body: timeblocksAsync.when(
        data: (allBlocks) {
          final dayBlocks = getTimeblocksForDay(allBlocks, _selectedDay);

          return Column(
            children: [
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TableCalendar<Timeblock>(
                    firstDay: DateTime.utc(2020, 1, 1),
                    lastDay: DateTime.utc(2035, 12, 31),
                    focusedDay: _focusedDay,
                    calendarFormat: _calendarFormat,
                    startingDayOfWeek: StartingDayOfWeek.monday,
                    availableCalendarFormats: {
                      CalendarFormat.week: l10n.week,
                      CalendarFormat.twoWeeks: l10n.twoWeeks,
                      CalendarFormat.month: l10n.month,
                    },
                    selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                    onDaySelected: _onDaySelected,
                    onFormatChanged: (format) {
                      setState(() {
                        _calendarFormat = format;
                      });
                    },
                    onPageChanged: (focusedDay) {
                      setState(() {
                        _focusedDay = focusedDay;
                      });
                    },
                    eventLoader: (day) => getTimeblocksForDay(allBlocks, day),
                    calendarStyle: CalendarStyle(
                      todayDecoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                      selectedDecoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                      markerDecoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.secondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    Text(
                      DateFormat('EEEE, MMMM d, yyyy').format(_selectedDay),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const Spacer(),
                    Text(
                      l10n.timeblocksCount(dayBlocks.length),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.grey[600],
                          ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _buildDayTimeline(dayBlocks),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text(l10n.errorPrefix(err.toString()))),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          TimeblockDialog.show(
            context,
            initialDate: _selectedDay,
            initialStartTime: TimeOfDay.now(),
          );
        },
        icon: const Icon(Icons.add),
        label: Text(l10n.addTimeblock),
      ),
    );
  }

  Widget _buildDayTimeline(List<Timeblock> dayBlocks) {
    return ListView.builder(
      controller: _scrollController,
      itemCount: 24,
      itemBuilder: (context, hour) {
        final hourTime = TimeOfDay(hour: hour, minute: 0);
        final hourBlocks = dayBlocks.where((b) => b.startTime.hour == hour).toList();

        return _HourSlotRow(
          hour: hour,
          hourTime: hourTime,
          date: _selectedDay,
          blocks: hourBlocks,
          onSlotTapped: () {
            TimeblockDialog.show(
              context,
              initialDate: _selectedDay,
              initialStartTime: hourTime,
            );
          },
        );
      },
    );
  }
}

class _HourSlotRow extends ConsumerWidget {
  final int hour;
  final TimeOfDay hourTime;
  final DateTime date;
  final List<Timeblock> blocks;
  final VoidCallback onSlotTapped;

  const _HourSlotRow({
    required this.hour,
    required this.hourTime,
    required this.date,
    required this.blocks,
    required this.onSlotTapped,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timeStr = DateFormat('hh:00 a').format(
      DateTime(2026, 1, 1, hour, 0),
    );

    return DragTarget<Timeblock>(
      onWillAcceptWithDetails: (details) => true,
      onAcceptWithDetails: (details) async {
        final block = details.data;
        await ref.read(timeblocksNotifierProvider).moveTimeblock(
              block: block,
              newDate: date,
              newHour: hour,
              newMinute: block.startTime.minute,
            );

        if (context.mounted) {
          final l10n = AppLocalizations.of(context)!;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                l10n.movedTimeblock(
                  block.title,
                  DateFormat('MMM d').format(date),
                  timeStr,
                ),
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      },
      builder: (context, candidateData, rejectedData) {
        final isHovered = candidateData.isNotEmpty;

        return Container(
          constraints: const BoxConstraints(minHeight: 70),
          decoration: BoxDecoration(
            color: isHovered
                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.12)
                : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: Colors.grey.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Time label column
              SizedBox(
                width: 75,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8, left: 12),
                  child: Text(
                    timeStr,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[700],
                    ),
                  ),
                ),
              ),
              // Content area
              Expanded(
                child: InkWell(
                  onTap: onSlotTapped,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                    child: blocks.isEmpty
                        ? const SizedBox(height: 58)
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: blocks.map((block) {
                              return _DraggableTimeblockCard(
                                block: block,
                                date: date,
                              );
                            }).toList(),
                          ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DraggableTimeblockCard extends ConsumerWidget {
  final Timeblock block;
  final DateTime date;

  const _DraggableTimeblockCard({
    required this.block,
    required this.date,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timeFormat = DateFormat('hh:mm a');
    final blockColor = block.color ?? Theme.of(context).colorScheme.primary;

    final startStr = timeFormat.format(
      DateTime(date.year, date.month, date.day, block.startTime.hour, block.startTime.minute),
    );
    final endStr = timeFormat.format(
      DateTime(date.year, date.month, date.day, block.endTime.hour, block.endTime.minute),
    );

    final cardWidget = Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: blockColor.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            Icons.drag_indicator,
            size: 18,
            color: Colors.white.withValues(alpha: 0.8),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  block.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '$startStr - $endStr',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (block.recurrence != null && block.recurrence!.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.repeat,
                    size: 12,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    block.recurrence!.capitalize(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    return Draggable<Timeblock>(
      data: block,
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 260,
          child: cardWidget,
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.3,
        child: cardWidget,
      ),
      child: InkWell(
        onTap: () {
          TimeblockDialog.show(
            context,
            initialBlock: block,
            initialDate: date,
          );
        },
        child: cardWidget,
      ),
    );
  }
}

extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return '${this[0].toUpperCase()}${substring(1)}';
  }
}
