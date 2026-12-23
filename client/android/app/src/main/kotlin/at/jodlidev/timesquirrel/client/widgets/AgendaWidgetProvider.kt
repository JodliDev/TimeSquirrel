package at.jodlidev.timesquirrel.client.widgets

import android.content.Context
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import androidx.core.widget.RemoteViewsCompat
import at.jodlidev.timesquirrel.client.R
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Calendar
import java.util.Date

/**
 * The upcoming timeblocks grouped by day, days without timeblocks are left out. The active timeblock is highlighted.
 * Tapping a timeblock opens the app with its day.
 */
class AgendaWidgetProvider : CalendarWidgetProvider() {
    override val layout = R.layout.widget_agenda

    override fun title(snapshot: WidgetSnapshot) = snapshot.string("agenda")

    override fun fill(context: Context, views: RemoteViews, appWidgetId: Int, snapshot: WidgetSnapshot?, project: WidgetSnapshot.Project?) {
        views.setTextViewText(R.id.empty, snapshot?.string("noTimeblocks") ?: "")
        views.setEmptyView(R.id.agenda_list, R.id.empty)
        views.setPendingIntentTemplate(R.id.agenda_list, WidgetActions.openAppTemplate(context))

        val items = RemoteViewsCompat.RemoteCollectionItems.Builder().setHasStableIds(true).setViewTypeCount(2)
        if (snapshot != null) {
            val now = System.currentTimeMillis()
            val timeblocks = snapshot.upcomingTimeblocks(project?.id, now).take(MAX_TIMEBLOCKS)
            for ((day, blocks) in timeblocks.groupBy { it.day }) {
                items.addItem(day.toEpochDay(), buildDay(context, snapshot, day))
                for (block in blocks) {
                    items.addItem(itemId(block), buildTimeblock(context, snapshot, block, now))
                }
            }
        }
        RemoteViewsCompat.setRemoteAdapter(context, views, appWidgetId, R.id.agenda_list, items.build())
    }

    private fun buildDay(context: Context, snapshot: WidgetSnapshot, day: LocalDate): RemoteViews {
        val item = RemoteViews(context.packageName, R.layout.widget_agenda_day)
        val pattern = DateFormat.getBestDateTimePattern(snapshot.locale, "EEEEdMMM")
        val date = day.format(DateTimeFormatter.ofPattern(pattern, snapshot.locale))
        val today = LocalDate.now()
        val name = when (day) {
            today -> snapshot.string("today")
            today.plusDays(1) -> snapshot.string("tomorrow")
            else -> null
        }
        item.setTextViewText(R.id.day_name, name ?: date)
        return item
    }

    private fun buildTimeblock(context: Context, snapshot: WidgetSnapshot, block: WidgetSnapshot.Timeblock, now: Long): RemoteViews {
        val item = RemoteViews(context.packageName, R.layout.widget_agenda_item)
        val project = snapshot.project(block.projectId)
        // Follows the 12 or 24 hour setting of the device
        val timeFormat = DateFormat.getTimeFormat(context)
        item.setTextViewText(R.id.time_width, LONGEST_TIMES.joinToString("\n") { timeFormat.format(it) })
        item.setTextViewText(R.id.start_time, timeFormat.format(Date(block.start)))
        item.setTextViewText(R.id.end_time, timeFormat.format(Date(block.end)))
        item.setTextViewText(R.id.project_name, project?.name ?: "")
        item.setTextViewText(R.id.description, block.description ?: "")
        item.setViewVisibility(R.id.description, if (block.description == null) View.GONE else View.VISIBLE)
        if (project != null) {
            item.setInt(R.id.color_bar, "setColorFilter", project.color)
            item.setInt(R.id.highlight, "setColorFilter", project.color)
        }
        item.setViewVisibility(R.id.highlight, if (block.isActive(now)) View.VISIBLE else View.INVISIBLE)
        item.setOnClickFillInIntent(R.id.agenda_item, WidgetActions.showTimeFillIn(block.start))
        return item
    }

    private fun itemId(block: WidgetSnapshot.Timeblock): Long =
        listOf(block.projectId, block.start, block.end, block.description).hashCode().toLong()

    companion object {
        /** All items are sent to the launcher at once, which limits their size */
        private const val MAX_TIMEBLOCKS = 100

        /** Two digits for the hour with 12 and 24 hours, in the morning and in the evening (AM and PM differ in width) */
        private val LONGEST_TIMES = listOf(10, 22).map { hour -> Calendar.getInstance().apply { set(2000, 0, 1, hour, 0) }.time }
    }
}
