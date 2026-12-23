package at.jodlidev.timesquirrel.client.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import androidx.core.widget.RemoteViewsCompat
import at.jodlidev.timesquirrel.client.R
import es.antonborri.home_widget.HomeWidgetProvider
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Calendar
import java.util.Date

/**
 * The upcoming timeblocks grouped by day, days without timeblocks are left out. The active timeblock is highlighted.
 * Tapping a timeblock opens the app with its day. The header lets the user only show the timeblocks of one project.
 */
class AgendaWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val snapshot = WidgetSnapshot.load(context)
        for (appWidgetId in appWidgetIds) {
            appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, appWidgetId, snapshot))
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        WidgetSettings.remove(context, appWidgetIds)
    }

    private fun buildViews(context: Context, appWidgetId: Int, snapshot: WidgetSnapshot?): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_agenda)
        // All projects if none was chosen, or if it was deleted
        val project = snapshot?.project(WidgetSettings.projectId(context, appWidgetId))

        views.setTextViewText(
            R.id.project_name,
            project?.name ?: snapshot?.string("agenda") ?: context.getString(R.string.widget_open_app),
        )
        views.setViewVisibility(R.id.project_dot, if (project == null) View.GONE else View.VISIBLE)
        if (project != null) {
            views.setInt(R.id.project_dot, "setColorFilter", project.color)
        }
        // Without data from the app there are no projects to choose from
        if (snapshot != null) {
            views.setOnClickPendingIntent(R.id.project_button, WidgetActions.chooseProject(context, appWidgetId))
        }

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
        return views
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
        item.setTextViewText(R.id.time_width, timeFormat.format(LONGEST_TIME))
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

        /** Has two digits for the hour with 12 and 24 hours */
        private val LONGEST_TIME: Date = Calendar.getInstance().apply { set(2000, 0, 1, 22, 0) }.time
    }
}
