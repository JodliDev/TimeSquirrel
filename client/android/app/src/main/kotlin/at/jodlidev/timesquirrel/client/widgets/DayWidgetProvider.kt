package at.jodlidev.timesquirrel.client.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.Typeface
import android.os.Bundle
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.format.DateFormat
import android.text.style.StyleSpan
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.widget.RemoteViewsCompat
import at.jodlidev.timesquirrel.client.R
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Date
import kotlin.math.pow

/**
 * A timeline of today (and tomorrow, if the widget is wide enough) that can be scrolled, like the day view of the app.
 * Starts with the first timeblock or before now. Each hour is an item of a list, so a timeblock consists of a segment in
 * each of its hours. Tapping a timeblock or an hour opens the app at that time.
 */
class DayWidgetProvider : CalendarWidgetProvider() {
    override val layout = R.layout.widget_day_timeline

    override fun title(snapshot: WidgetSnapshot): String =
        LocalDate.now().format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(snapshot.locale, "EEEEdMMM"), snapshot.locale))

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        super.onUpdate(context, appWidgetManager, appWidgetIds, widgetData)
        // Does not wake up the device: the line only has to move while somebody can see it
        context.getSystemService(AlarmManager::class.java)
            ?.set(AlarmManager.RTC, System.currentTimeMillis() + UPDATE_INTERVAL_MILLIS, updateIntent(context))
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        context.getSystemService(AlarmManager::class.java)?.cancel(updateIntent(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_MOVE_TIME_LINE) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, javaClass))
            if (ids.isNotEmpty()) onUpdate(context, manager, ids)
        }
    }

    /** The number of days depends on the width, the position the list is scrolled to on the height */
    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId))
    }

    private fun updateIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, javaClass).setAction(ACTION_MOVE_TIME_LINE),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    override fun fill(context: Context, views: RemoteViews, appWidgetId: Int, snapshot: WidgetSnapshot?, project: WidgetSnapshot.Project?) {
        val items = RemoteViewsCompat.RemoteCollectionItems.Builder().setHasStableIds(true).setViewTypeCount(1)
        val now = LocalTime.now()
        val hourBeforeNow = (now.hour - 1).coerceAtLeast(0)
        var firstHour = hourBeforeNow
        val options = AppWidgetManager.getInstance(context).getAppWidgetOptions(appWidgetId)
        // The minimum width and the maximum height are the size in portrait orientation
        val hasTwoDays = snapshot != null && options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) >= TWO_DAYS_MIN_WIDTH_DP
        views.setViewVisibility(R.id.day_names, if (hasTwoDays) View.VISIBLE else View.GONE)
        if (snapshot != null) {
            views.setTextViewText(R.id.today_name, snapshot.string("today"))
            views.setTextViewText(R.id.tomorrow_name, snapshot.string("tomorrow"))
            val today = LocalDate.now()
            val days = (if (hasTwoDays) listOf(today, today.plusDays(1)) else listOf(today)).map { day ->
                val clusters = PlacedTimeblock.clusters(snapshot.timeblocksOn(day, project?.id))
                Day(day, clusters, clusters.flatMap { it.timeblocks }.associateWith { textLines(snapshot, it) })
            }
            // Without the empty hours at the start of the day: launchers do not scroll the list when they show the widget
            // again after they were restarted
            for (day in days) {
                day.clusters.firstOrNull()?.let { firstHour = minOf(firstHour, it.startMinute / 60) }
            }
            for (hour in firstHour..23) {
                items.addItem(hour.toLong(), buildHour(context, snapshot, days, hour, now))
            }
        }
        views.setPendingIntentTemplate(R.id.hours, WidgetActions.openAppTemplate(context))
        RemoteViewsCompat.setRemoteAdapter(context, views, appWidgetId, R.id.hours, items.build())
        if (snapshot != null) {
            // The list only scrolls as far as needed to show an item, so this is the last item that should be visible
            // when the hour before now is the first one
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT) - HEADER_HEIGHT_DP -
                (if (hasTwoDays) DAY_NAMES_HEIGHT_DP else 0)
            val visibleHours = (height / HOUR_HEIGHT_DP).coerceAtLeast(1)
            views.setScrollPosition(R.id.hours, (hourBeforeNow + visibleHours - 1).coerceAtMost(23) - firstHour)
        }
    }

    /** The project and description of [block], in one line if there is no space for two. Written into its segments */
    private fun textLines(snapshot: WidgetSnapshot, block: PlacedTimeblock): MutableList<CharSequence> {
        val name = SpannableStringBuilder(snapshot.project(block.timeblock.projectId)?.name ?: "")
        name.setSpan(StyleSpan(Typeface.BOLD), 0, name.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val description = block.timeblock.description ?: return mutableListOf(name)
        val lineCount = (0..23).sumOf { hour -> lineCount(block.minutesIn(hour)) }
        return if (lineCount < 2) mutableListOf(name.append(" ").append(description)) else mutableListOf(name, description)
    }

    /** The number of lines that fit into a segment */
    private fun lineCount(minutes: IntRange): Int =
        ((minutes.last - minutes.first) * HOUR_HEIGHT_DP / 60 / LINE_HEIGHT_DP).coerceIn(0, 2)

    /** A day of the timeline, with the lines of text that its segments still have to show */
    private class Day(
        val date: LocalDate,
        val clusters: List<PlacedTimeblock.Cluster>,
        val texts: Map<PlacedTimeblock, MutableList<CharSequence>>,
    ) {
        fun timeOf(hour: Int): Long = date.atTime(hour, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
    }

    /** An hour of [days], which start with today */
    private fun buildHour(context: Context, snapshot: WidgetSnapshot, days: List<Day>, hour: Int, now: LocalTime): RemoteViews {
        val item = RemoteViews(context.packageName, R.layout.widget_day_hour)
        val time = days.first().timeOf(hour)
        item.setTextViewText(R.id.hour, DateFormat.getTimeFormat(context).format(Date(time)))
        // Before Android 12, only the whole hour can be tapped
        item.setOnClickFillInIntent(R.id.hour_item, WidgetActions.showTimeFillIn(time))

        // The views are reused for other hours
        item.removeAllViews(R.id.days)
        for ((index, day) in days.withIndex()) {
            if (index > 0) item.addView(R.id.days, RemoteViews(context.packageName, R.layout.widget_day_divider))
            item.addView(R.id.days, buildColumn(context, snapshot, day, hour))
        }

        item.setViewVisibility(R.id.now, if (now.hour == hour) View.VISIBLE else View.GONE)
        item.setViewPadding(R.id.now, 0, pixels(context, now.minute), 0, 0)
        // Takes the space of tomorrow, as the line only belongs to today
        item.setViewVisibility(R.id.now_space, if (days.size > 1) View.INVISIBLE else View.GONE)
        return item
    }

    /** The timeblocks of [day] in [hour] */
    private fun buildColumn(context: Context, snapshot: WidgetSnapshot, day: Day, hour: Int): RemoteViews {
        val column = RemoteViews(context.packageName, R.layout.widget_day_column)
        column.setOnClickFillInIntent(R.id.timeblocks, WidgetActions.showTimeFillIn(day.timeOf(hour)))
        for (cluster in day.clusters.filter { it.startMinute < (hour + 1) * 60 && it.endMinute > hour * 60 }) {
            val clusterViews = RemoteViews(context.packageName, R.layout.widget_day_cluster)
            for (lane in 0 until cluster.laneCount) {
                val laneViews = RemoteViews(context.packageName, R.layout.widget_day_lane)
                for (block in cluster.timeblocks.filter { it.lane == lane }) {
                    if (block.startMinute < (hour + 1) * 60 && block.endMinute > hour * 60) {
                        laneViews.addView(R.id.lane, buildSegment(context, snapshot, block, hour, day.texts.getValue(block)))
                    }
                }
                clusterViews.addView(R.id.cluster, laneViews)
            }
            column.addView(R.id.timeblocks, clusterViews)
        }
        return column
    }

    /** The part of [block] in [hour], with as many of [lines] as fit. They are removed, so the next segment continues */
    private fun buildSegment(
        context: Context,
        snapshot: WidgetSnapshot,
        block: PlacedTimeblock,
        hour: Int,
        lines: MutableList<CharSequence>,
    ): RemoteViews {
        val minutes = block.minutesIn(hour)
        val isFirst = block.startMinute >= hour * 60
        val isLast = block.endMinute <= (hour + 1) * 60
        val color = snapshot.project(block.timeblock.projectId)?.color ?: Color.GRAY

        val segment = RemoteViews(context.packageName, R.layout.widget_day_segment)
        segment.setViewPadding(R.id.segment, 0, pixels(context, minutes.first), 0, pixels(context, 60 - minutes.last))
        segment.setImageViewResource(
            R.id.segment_background,
            when {
                isFirst && isLast -> R.drawable.widget_segment
                isFirst -> R.drawable.widget_segment_first
                isLast -> R.drawable.widget_segment_last
                else -> R.drawable.widget_segment_middle
            },
        )
        segment.setInt(R.id.segment_background, "setColorFilter", color)

        val lineCount = lineCount(minutes)
        for ((index, id) in listOf(R.id.segment_line_1, R.id.segment_line_2).withIndex()) {
            val line = if (index < lineCount) lines.removeFirstOrNull() else null
            segment.setTextViewText(id, line ?: "")
            segment.setTextColor(id, textColor(color))
            segment.setViewVisibility(id, if (line == null) View.GONE else View.VISIBLE)
        }
        segment.setOnClickFillInIntent(R.id.segment_content, WidgetActions.showTimeFillIn(block.timeblock.start))
        return segment
    }

    private fun pixels(context: Context, minutes: Int): Int =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, minutes * HOUR_HEIGHT_DP / 60f, context.resources.displayMetrics).toInt()

    /** Like in the calendar of the app (ThemeData.estimateBrightnessForColor) */
    private fun textColor(background: Int): Int =
        if ((Color.luminance(background) + 0.05).pow(2) > 0.15) 0xDD000000.toInt() else Color.WHITE

    companion object {
        private const val ACTION_MOVE_TIME_LINE = "at.jodlidev.timesquirrel.client.MOVE_TIME_LINE"
        private const val UPDATE_INTERVAL_MILLIS = 10 * 60 * 1000L

        /** Keep in sync with widget_day_hour.xml */
        private const val HOUR_HEIGHT_DP = 48

        /** Of a line in widget_day_segment.xml */
        private const val LINE_HEIGHT_DP = 16

        /** The header and the padding of the widget */
        private const val HEADER_HEIGHT_DP = 66

        /** Keep in sync with widget_day_timeline.xml */
        private const val DAY_NAMES_HEIGHT_DP = 18

        /** Leaves about 110dp for the timeblocks of each day */
        private const val TWO_DAYS_MIN_WIDTH_DP = 300
    }
}
