package at.jodlidev.timesquirrel.client.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import at.jodlidev.timesquirrel.client.MainActivity
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetBackgroundReceiver
import es.antonborri.home_widget.HomeWidgetLaunchIntent

/**
 * Taps on the widgets. Background actions run handleHomeWidgetAction in lib/home_widgets/home_widget_data.dart
 * (keep the uris in sync), the others open the app.
 */
object WidgetActions {
    private const val SCHEME = "timesquirrel"
    private const val BACKGROUND_ACTION = "es.antonborri.home_widget.action.BACKGROUND"

    /** Starts a recording for [projectId] (the active timeblock if null), or stops the running recording */
    fun toggleRecording(context: Context, projectId: String?): PendingIntent =
        HomeWidgetBackgroundIntent.getBroadcast(context, uri("toggle-recording", "project" to projectId))

    /** Opens the home screen with [projectId] selected in the recording controls */
    fun open(context: Context, projectId: String?): PendingIntent =
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, uri("open", "project" to projectId))

    /** Opens only the dialog to add a task to [projectId] ([AddTaskActivity]) */
    fun addTask(context: Context, appWidgetId: Int, projectId: String): PendingIntent {
        val intent = Intent(context, AddTaskActivity::class.java).putExtra(AddTaskActivity.EXTRA_PROJECT, projectId)
        // One per widget (the request code), as the extras do not count to tell PendingIntents apart
        return PendingIntent.getActivity(context, appWidgetId, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** Opens [WidgetConfigureActivity] to choose the project of the widget [appWidgetId] */
    fun chooseProject(context: Context, appWidgetId: Int): PendingIntent {
        val intent = Intent(context, WidgetConfigureActivity::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
        // One per widget (the request code), as the extras do not count to tell PendingIntents apart
        return PendingIntent.getActivity(context, appWidgetId, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** Template for the items of a list, which add their uri with [toggleTaskFillIn] */
    fun listItemTemplate(context: Context, appWidgetId: Int): PendingIntent {
        val intent = Intent(context, HomeWidgetBackgroundReceiver::class.java).setAction(BACKGROUND_ACTION)
        // Mutable, so the items can fill in their uri
        return PendingIntent.getBroadcast(context, appWidgetId, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE)
    }

    /** Marks the task [taskId] as done or not done (an item of a list with [listItemTemplate]) */
    fun toggleTaskFillIn(taskId: String): Intent = Intent().setData(uri("toggle-task", "task" to taskId))

    private fun uri(host: String, vararg parameters: Pair<String, String?>): Uri {
        // The path makes Flutter route deep links to the home screen
        val builder = Uri.Builder().scheme(SCHEME).authority(host).path("/")
        for ((key, value) in parameters) {
            if (value != null) builder.appendQueryParameter(key, value)
        }
        return builder.build()
    }
}

/** The project chosen for each widget in [WidgetConfigureActivity] (none: the current project) */
object WidgetSettings {
    private const val PREFERENCES = "TimeSquirrelWidgets"

    private fun key(appWidgetId: Int) = "project_$appWidgetId"

    fun projectId(context: Context, appWidgetId: Int): String? =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getString(key(appWidgetId), null)

    fun setProjectId(context: Context, appWidgetId: Int, projectId: String?) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().apply {
            if (projectId == null) remove(key(appWidgetId)) else putString(key(appWidgetId), projectId)
        }.apply()
    }

    fun remove(context: Context, appWidgetIds: IntArray) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().apply {
            appWidgetIds.forEach { remove(key(it)) }
        }.apply()
    }
}
