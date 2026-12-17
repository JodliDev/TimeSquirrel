package at.jodlidev.timesquirrel.client.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import at.jodlidev.timesquirrel.client.R
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * The play / stop button with the project, description and payment, like the recording controls of the home screen.
 * Narrow widgets only show the button. Tapping the project opens [ProjectPickerActivity] to choose the project of
 * the widget, tapping the other details opens the app to change them.
 */
class RecordingWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val snapshot = WidgetSnapshot.load(context)
        for (appWidgetId in appWidgetIds) {
            appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, appWidgetManager, appWidgetId, snapshot))
        }
    }

    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        // Before Android 12 the layout is chosen here instead of by the launcher
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, appWidgetManager, appWidgetId, WidgetSnapshot.load(context)))
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        WidgetSettings.remove(context, appWidgetIds)
    }

    private fun buildViews(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, snapshot: WidgetSnapshot?): RemoteViews {
        val chosenProjectId = WidgetSettings.projectId(context, appWidgetId)
        fun build(layout: Int) = buildLayout(context, layout, appWidgetId, snapshot, chosenProjectId)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return RemoteViews(mapOf(
                SizeF(0f, 0f) to build(R.layout.widget_recording_small),
                SizeF(WIDE_MIN_WIDTH_DP, 0f) to build(R.layout.widget_recording_wide),
            ))
        }
        val width = appWidgetManager.getAppWidgetOptions(appWidgetId).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
        return build(if (width >= WIDE_MIN_WIDTH_DP) R.layout.widget_recording_wide else R.layout.widget_recording_small)
    }

    private fun buildLayout(context: Context, layout: Int, appWidgetId: Int, snapshot: WidgetSnapshot?, chosenProjectId: String?): RemoteViews {
        val views = RemoteViews(context.packageName, layout)
        val isWide = layout == R.layout.widget_recording_wide

        if (snapshot == null) {
            // The app did not run yet
            views.setInt(R.id.button_background, "setColorFilter", ContextCompat.getColor(context, R.color.widget_primary))
            views.setTextViewText(R.id.project_name, context.getString(R.string.widget_open_app))
            views.setViewVisibility(R.id.project_name, View.VISIBLE)
            if (isWide) {
                views.setViewVisibility(R.id.project_dot, View.GONE)
                views.setViewVisibility(R.id.description, View.GONE)
                views.setViewVisibility(R.id.payment, View.GONE)
            }
            views.setOnClickPendingIntent(R.id.root, WidgetActions.open(context, null))
            views.setOnClickPendingIntent(R.id.button, WidgetActions.open(context, null))
            return views
        }

        val state = snapshot.state(chosenProjectId)
        val project = state.project
        val color = project?.color ?: ContextCompat.getColor(context, R.color.widget_primary)
        val recording = state.recording

        views.setInt(R.id.button_background, "setColorFilter", color)
        views.setImageViewResource(R.id.button_icon, if (state.isRecording) R.drawable.ic_widget_stop else R.drawable.ic_widget_play)
        views.setContentDescription(
            R.id.button,
            snapshot.string(if (state.isRecording) "stopRecording" else "startRecording"),
        )
        // Without a project, or without the permission of the team, the app explains what is missing
        val canToggle = if (recording != null) recording.canStop else project?.canStart == true
        views.setOnClickPendingIntent(
            R.id.button,
            if (canToggle) WidgetActions.toggleRecording(context, project?.id) else WidgetActions.open(context, project?.id),
        )
        views.setOnClickPendingIntent(R.id.root, WidgetActions.open(context, project?.id))

        // The running time is shown inside the button, or instead of the project in the small layout
        if (!isWide) {
            views.setViewVisibility(R.id.project_name, if (recording != null) View.GONE else View.VISIBLE)
        }
        if (recording != null) {
            val elapsed = System.currentTimeMillis() - recording.start
            views.setChronometer(R.id.duration, SystemClock.elapsedRealtime() - elapsed, null, true)
            views.setViewVisibility(R.id.duration, View.VISIBLE)
        } else {
            views.setChronometer(R.id.duration, SystemClock.elapsedRealtime(), null, false)
            views.setViewVisibility(R.id.duration, View.GONE)
        }

        val projectName = project?.name ?: snapshot.string("nothingActive")
        views.setTextViewText(R.id.project_name, projectName)

        if (isWide) {
            views.setViewVisibility(R.id.project_dot, if (project == null) View.GONE else View.VISIBLE)
            views.setInt(R.id.project_dot, "setColorFilter", color)
            views.setOnClickPendingIntent(R.id.details, WidgetActions.open(context, project?.id))
            views.setOnClickPendingIntent(R.id.project_button, WidgetActions.chooseProject(context, appWidgetId))
            setOptionalText(views, R.id.description, state.description)
            setOptionalText(views, R.id.payment, state.payment)
        }
        return views
    }

    private fun setOptionalText(views: RemoteViews, id: Int, text: String?) {
        views.setTextViewText(id, text ?: "")
        views.setViewVisibility(id, if (text.isNullOrEmpty()) View.GONE else View.VISIBLE)
    }

    companion object {
        /** From this width on (about 3 cells), the details are shown next to the button */
        private const val WIDE_MIN_WIDTH_DP = 180f
    }
}
