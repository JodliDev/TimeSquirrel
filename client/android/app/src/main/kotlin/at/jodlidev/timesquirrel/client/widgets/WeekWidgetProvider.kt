package at.jodlidev.timesquirrel.client.widgets

import android.content.Context
import android.graphics.Typeface
import android.icu.text.DateIntervalFormat
import android.icu.util.DateInterval
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.format.DateFormat
import android.text.style.StyleSpan
import android.view.View
import android.widget.RemoteViews
import androidx.core.widget.RemoteViewsCompat
import at.jodlidev.timesquirrel.client.R
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Date

/**
 * The current calendar week in two columns, with a list of the timeblocks for each day. Today and the active timeblock
 * are highlighted, timeblocks that are over are faded. Tapping a timeblock or a day opens the app with that day.
 */
class WeekWidgetProvider : CalendarWidgetProvider() {
    override val layout = R.layout.widget_week

    override fun title(snapshot: WidgetSnapshot): String {
        val firstDay = snapshot.firstDayOfWeek(LocalDate.now())
        // Noon, so the days are the same in the time zone of the formatter
        fun millis(day: LocalDate) = day.atTime(LocalTime.NOON).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        return DateIntervalFormat.getInstance("dMMM", snapshot.locale)
            .format(DateInterval(millis(firstDay), millis(firstDay.plusDays(6))))
    }

    override fun fill(context: Context, views: RemoteViews, appWidgetId: Int, snapshot: WidgetSnapshot?, project: WidgetSnapshot.Project?) {
        val firstDay = snapshot?.firstDayOfWeek(LocalDate.now())
        // The weekend usually has less timeblocks, so the second column has one day more
        for ((listId, days) in listOf(R.id.first_days to 0L..2L, R.id.last_days to 3L..6L)) {
            val items = RemoteViewsCompat.RemoteCollectionItems.Builder().setHasStableIds(true).setViewTypeCount(1)
            if (snapshot != null && firstDay != null) {
                for (offset in days) {
                    items.addItem(offset, buildDay(context, snapshot, firstDay.plusDays(offset), project))
                }
            }
            views.setPendingIntentTemplate(listId, WidgetActions.openAppTemplate(context))
            RemoteViewsCompat.setRemoteAdapter(context, views, appWidgetId, listId, items.build())
        }
    }

    private fun buildDay(context: Context, snapshot: WidgetSnapshot, day: LocalDate, project: WidgetSnapshot.Project?): RemoteViews {
        val item = RemoteViews(context.packageName, R.layout.widget_week_day)
        val isToday = day == LocalDate.now()
        val now = System.currentTimeMillis()
        val pattern = DateFormat.getBestDateTimePattern(snapshot.locale, "EEEd")
        val name = day.format(DateTimeFormatter.ofPattern(pattern, snapshot.locale))
        // Two views, as a color set here would not follow a change to the dark theme
        for ((id, isVisible) in listOf(R.id.today_name to isToday, R.id.day_name to !isToday)) {
            item.setTextViewText(id, name)
            item.setViewVisibility(id, if (isVisible) View.VISIBLE else View.GONE)
        }
        item.setInt(R.id.day, "setBackgroundResource", if (isToday) R.drawable.widget_today else R.drawable.widget_day)

        val timeblocks = snapshot.timeblocksOn(day, project?.id)
        // The views are reused for other days
        item.removeAllViews(R.id.timeblocks)
        for (block in timeblocks.take(MAX_TIMEBLOCKS_PER_DAY)) {
            item.addView(R.id.timeblocks, buildTimeblock(context, snapshot, block, now))
        }

        // Before Android 12, only the whole day can be tapped
        val start = timeblocks.firstOrNull()?.start
            ?: day.atTime(EMPTY_DAY_TIME).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        item.setOnClickFillInIntent(R.id.day_item, WidgetActions.showTimeFillIn(start))
        return item
    }

    private fun buildTimeblock(context: Context, snapshot: WidgetSnapshot, block: WidgetSnapshot.Timeblock, now: Long): RemoteViews {
        val isOver = block.end <= now
        val item = RemoteViews(context.packageName, if (isOver) R.layout.widget_week_item_over else R.layout.widget_week_item)
        val project = snapshot.project(block.projectId)
        val text = SpannableStringBuilder(project?.name ?: "")
        text.setSpan(StyleSpan(Typeface.BOLD), 0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if (block.description != null) {
            text.append(" ").append(block.description)
        }
        item.setTextViewText(R.id.start_time, DateFormat.getTimeFormat(context).format(Date(block.start)))
        item.setTextViewText(R.id.title, text)
        if (project != null) {
            item.setInt(R.id.color_bar, "setColorFilter", project.color)
            item.setInt(R.id.highlight, "setColorFilter", project.color)
        }
        item.setViewVisibility(R.id.highlight, if (block.isActive(now)) View.VISIBLE else View.INVISIBLE)
        item.setOnClickFillInIntent(R.id.content, WidgetActions.showTimeFillIn(block.start))
        return item
    }

    companion object {
        /** All items are sent to the launcher at once, which limits their size */
        private const val MAX_TIMEBLOCKS_PER_DAY = 15

        /** The time at which days without timeblocks are opened */
        private val EMPTY_DAY_TIME = LocalTime.of(9, 0)
    }
}
