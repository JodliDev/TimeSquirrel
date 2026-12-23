package at.jodlidev.timesquirrel.client.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import at.jodlidev.timesquirrel.client.R
import es.antonborri.home_widget.HomeWidgetProvider
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/**
 * A widget that shows timeblocks of all projects, or only the ones of the project chosen by tapping its header
 * (widget_calendar_header.xml).
 */
abstract class CalendarWidgetProvider : HomeWidgetProvider() {
    protected abstract val layout: Int

    /** Shown in the header if the widget shows all projects */
    protected abstract fun title(snapshot: WidgetSnapshot): String

    /** Shows the timeblocks of [project] (null for all projects), or nothing if the app did not write a [snapshot] yet */
    protected abstract fun fill(context: Context, views: RemoteViews, appWidgetId: Int, snapshot: WidgetSnapshot?, project: WidgetSnapshot.Project?)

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
        val views = RemoteViews(context.packageName, layout)
        // All projects if none was chosen, or if it was deleted
        val project = snapshot?.project(WidgetSettings.projectId(context, appWidgetId))

        views.setTextViewText(
            R.id.project_name,
            project?.name ?: snapshot?.let { title(it) } ?: context.getString(R.string.widget_open_app),
        )
        views.setViewVisibility(R.id.project_dot, if (project == null) View.GONE else View.VISIBLE)
        if (project != null) {
            views.setInt(R.id.project_dot, "setColorFilter", project.color)
        }
        // Without data from the app there are no projects to choose from
        if (snapshot != null) {
            views.setOnClickPendingIntent(R.id.project_button, WidgetActions.chooseProject(context, appWidgetId))
        }
        fill(context, views, appWidgetId, snapshot, project)
        return views
    }

    /** The time at which the app is opened for [day]: the start of the first of its [timeblocks] */
    protected fun openTime(day: LocalDate, timeblocks: List<WidgetSnapshot.Timeblock>): Long =
        timeblocks.firstOrNull()?.start ?: day.atTime(EMPTY_DAY_TIME).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

    companion object {
        /** The time at which days without timeblocks are opened */
        private val EMPTY_DAY_TIME = LocalTime.of(9, 0)
    }
}
