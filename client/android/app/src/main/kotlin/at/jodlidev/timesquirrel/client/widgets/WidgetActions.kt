package at.jodlidev.timesquirrel.client.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import at.jodlidev.timesquirrel.client.MainActivity
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent

/**
 * Taps on the widgets. Background actions run handleHomeWidgetAction in lib/home_widgets/home_widget_data.dart
 * (keep the uris in sync), the others open an activity of the widgets. Only the timeblocks of
 * [CalendarWidgetProvider] open the app.
 */
object WidgetActions {
    private const val SCHEME = "timesquirrel"
    private const val TOGGLE_TAG_HOST = "toggle-tag"

    /** Stops the running recording if the button shows one ([isRecording]), or starts one for [projectId] (the active timeblock if null) */
    fun toggleRecording(context: Context, projectId: String?, isRecording: Boolean): PendingIntent = HomeWidgetBackgroundIntent.getBroadcast(
        context,
        uri("toggle-recording", "action" to if (isRecording) "stop" else "start", "project" to projectId),
    )

    /** Opens only the dialog to add a task to [projectId] ([AddTaskActivity]) */
    fun addTask(context: Context, appWidgetId: Int, projectId: String): PendingIntent {
        val intent = Intent(context, AddTaskActivity::class.java).putExtra(AddTaskActivity.EXTRA_PROJECT, projectId)
        // One per widget (the request code), as the extras do not count to tell PendingIntents apart
        return PendingIntent.getActivity(context, appWidgetId, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** Opens [ProjectPickerActivity] to choose the project of the widget [appWidgetId] */
    fun chooseProject(context: Context, appWidgetId: Int): PendingIntent {
        val intent = Intent(context, ProjectPickerActivity::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
        // One per widget (the request code), as the extras do not count to tell PendingIntents apart
        return PendingIntent.getActivity(context, appWidgetId, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** Template for the items of the task list, which add their uri with [toggleTaskFillIn] or [toggleTagFillIn] */
    fun listItemTemplate(context: Context, appWidgetId: Int): PendingIntent {
        val intent = Intent(context, TaskListReceiver::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
        // Mutable, so the items can fill in their uri
        return PendingIntent.getBroadcast(context, appWidgetId, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE)
    }

    /** Shows the day view of the calendar at [time], like [showTimeFillIn] */
    fun showTime(context: Context, time: Long): PendingIntent =
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, uri("show-time", "time" to time.toString()))

    /** Template for the items of a list that open the app, which add their uri with [showTimeFillIn] */
    fun openAppTemplate(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
        // Mutable, so the items can fill in their uri
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE)
    }

    /**
     * Shows the day view of the calendar at [time] (an item of a list with [openAppTemplate], handled by
     * homeWidgetRequestProvider in lib/home_widgets/home_widget_service.dart)
     */
    fun showTimeFillIn(time: Long): Intent = Intent().setData(uri("show-time", "time" to time.toString()))

    /** Marks the task [taskId] as done or not done (an item of a list with [listItemTemplate]) */
    fun toggleTaskFillIn(taskId: String): Intent = Intent().setData(uri("toggle-task", "task" to taskId))

    /** Collapses or expands the group of tasks with [tag] (an item of a list with [listItemTemplate]) */
    fun toggleTagFillIn(tag: String): Intent = Intent().setData(uri(TOGGLE_TAG_HOST, "tag" to tag))

    /** The tag of a [toggleTagFillIn] uri, null for other uris */
    fun toggledTag(uri: Uri): String? = if (uri.host == TOGGLE_TAG_HOST) uri.getQueryParameter("tag") else null

    private fun uri(host: String, vararg parameters: Pair<String, String?>): Uri {
        val builder = Uri.Builder().scheme(SCHEME).authority(host)
        for ((key, value) in parameters) {
            if (value != null) builder.appendQueryParameter(key, value)
        }
        return builder.build()
    }
}

/**
 * The settings of each widget: the project chosen in [ProjectPickerActivity] (none: the current project, or all projects
 * in [CalendarWidgetProvider]) and the tags
 * whose groups are collapsed in the tasks widget
 */
object WidgetSettings {
    private const val PREFERENCES = "TimeSquirrelWidgets"

    private fun key(appWidgetId: Int) = "project_$appWidgetId"
    private fun collapsedTagsKey(appWidgetId: Int) = "collapsed_tags_$appWidgetId"

    fun projectId(context: Context, appWidgetId: Int): String? =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getString(key(appWidgetId), null)

    fun setProjectId(context: Context, appWidgetId: Int, projectId: String?) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().apply {
            if (projectId == null) remove(key(appWidgetId)) else putString(key(appWidgetId), projectId)
        }.apply()
    }

    fun collapsedTags(context: Context, appWidgetId: Int): Set<String> =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .getStringSet(collapsedTagsKey(appWidgetId), null) ?: emptySet()

    fun toggleCollapsedTag(context: Context, appWidgetId: Int, tag: String) {
        val tags = collapsedTags(context, appWidgetId)
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit()
            .putStringSet(collapsedTagsKey(appWidgetId), if (tag in tags) tags - tag else tags + tag)
            .apply()
    }

    fun remove(context: Context, appWidgetIds: IntArray) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().apply {
            appWidgetIds.forEach {
                remove(key(it))
                remove(collapsedTagsKey(it))
            }
        }.apply()
    }
}
