package at.jodlidev.timesquirrel.client.widgets

import android.content.Context
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import at.jodlidev.timesquirrel.client.R
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/**
 * The weeks of the current month. Each day has a bar in the color of the project for each of its first timeblocks, the
 * bars of timeblocks that are over are faded. Tapping a day opens the app with that day.
 */
class MonthWidgetProvider : CalendarWidgetProvider() {
    override val layout = R.layout.widget_month

    override fun title(snapshot: WidgetSnapshot): String = LocalDate.now().format(formatter(snapshot, "yMMMM"))

    override fun fill(context: Context, views: RemoteViews, appWidgetId: Int, snapshot: WidgetSnapshot?, project: WidgetSnapshot.Project?) {
        // The launcher reuses the views of the last update
        views.removeAllViews(R.id.weekdays)
        views.removeAllViews(R.id.weeks)
        if (snapshot == null) return

        val month = YearMonth.now()
        val firstDay = snapshot.firstDayOfWeek(month.atDay(1))
        val weekdayFormatter = DateTimeFormatter.ofPattern("ccccc", snapshot.locale)
        for (offset in 0L..6L) {
            val weekday = RemoteViews(context.packageName, R.layout.widget_month_weekday)
            weekday.setTextViewText(R.id.weekday, firstDay.plusDays(offset).format(weekdayFormatter))
            views.addView(R.id.weekdays, weekday)
        }

        val now = System.currentTimeMillis()
        var weekStart = firstDay
        while (weekStart <= month.atEndOfMonth()) {
            val week = RemoteViews(context.packageName, R.layout.widget_month_week)
            for (offset in 0L..6L) {
                week.addView(R.id.week, buildDay(context, snapshot, weekStart.plusDays(offset), month, project, now))
            }
            views.addView(R.id.weeks, week)
            weekStart = weekStart.plusWeeks(1)
        }
    }

    private fun buildDay(
        context: Context,
        snapshot: WidgetSnapshot,
        day: LocalDate,
        month: YearMonth,
        project: WidgetSnapshot.Project?,
        now: Long,
    ): RemoteViews {
        val isInMonth = YearMonth.from(day) == month
        val views = RemoteViews(context.packageName, if (isInMonth) R.layout.widget_month_day else R.layout.widget_month_day_other)
        val isToday = day == LocalDate.now()
        // Two views, as a color set here would not follow a change to the dark theme
        for ((id, isVisible) in listOf(R.id.today_name to isToday, R.id.day_name to !isToday)) {
            views.setTextViewText(id, day.dayOfMonth.toString())
            views.setViewVisibility(id, if (isVisible) View.VISIBLE else View.GONE)
        }
        if (isToday) {
            views.setInt(R.id.day, "setBackgroundResource", R.drawable.widget_today)
        }

        val timeblocks = snapshot.timeblocksOn(day, project?.id)
        for ((index, id) in BARS.withIndex()) {
            val block = timeblocks.getOrNull(index)
            views.setViewVisibility(id, if (block == null) View.GONE else View.VISIBLE)
            if (block == null) continue
            snapshot.project(block.projectId)?.let { views.setInt(id, "setColorFilter", it.color) }
            views.setInt(id, "setImageAlpha", if (block.end <= now) 128 else 255)
        }
        views.setContentDescription(R.id.day, day.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(snapshot.locale)))
        views.setOnClickPendingIntent(R.id.day, WidgetActions.showTime(context, openTime(day, timeblocks)))
        return views
    }

    private fun formatter(snapshot: WidgetSnapshot, skeleton: String): DateTimeFormatter =
        DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(snapshot.locale, skeleton), snapshot.locale)

    companion object {
        /** More do not fit */
        private val BARS = listOf(R.id.bar_1, R.id.bar_2, R.id.bar_3, R.id.bar_4)
    }
}
