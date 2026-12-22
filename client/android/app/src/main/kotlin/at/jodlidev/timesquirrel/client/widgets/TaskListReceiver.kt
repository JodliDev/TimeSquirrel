package at.jodlidev.timesquirrel.client.widgets

import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import es.antonborri.home_widget.HomeWidgetBackgroundReceiver

/**
 * Taps on the items of the task list ([WidgetActions.listItemTemplate]). All items of a list share one receiver.
 * Collapsing a group only concerns the widget, so it is done here. Everything else is handled by the app in the
 * background (handleHomeWidgetAction in lib/home_widgets/home_widget_data.dart).
 */
class TaskListReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val uri = intent.data ?: return
        val tag = WidgetActions.toggledTag(uri)
        if (tag == null) {
            context.sendBroadcast(
                Intent(context, HomeWidgetBackgroundReceiver::class.java).setAction(BACKGROUND_ACTION).setData(uri),
            )
            return
        }

        val appWidgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return
        WidgetSettings.toggleCollapsedTag(context, appWidgetId, tag)
        context.sendBroadcast(
            Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                .setComponent(ComponentName(context, TasksWidgetProvider::class.java))
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, intArrayOf(appWidgetId)),
        )
    }

    companion object {
        private const val BACKGROUND_ACTION = "es.antonborri.home_widget.action.BACKGROUND"
    }
}
