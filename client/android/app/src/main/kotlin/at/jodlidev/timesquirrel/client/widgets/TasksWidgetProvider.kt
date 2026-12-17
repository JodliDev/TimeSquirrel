package at.jodlidev.timesquirrel.client.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import androidx.core.widget.RemoteViewsCompat
import at.jodlidev.timesquirrel.client.R
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * The tasks of the project, like the task list below the recording controls of the home screen.
 * Shows the same project as [RecordingWidgetProvider]. Tapping a task marks it as done or not done.
 * The header lets the user choose the project of the widget and add a task to it.
 */
class TasksWidgetProvider : HomeWidgetProvider() {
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
        val views = RemoteViews(context.packageName, R.layout.widget_tasks)
        val state = snapshot?.state(WidgetSettings.projectId(context, appWidgetId))
        val project = state?.project

        views.setTextViewText(
            R.id.project_name,
            project?.name ?: snapshot?.string("selectProject") ?: context.getString(R.string.widget_open_app),
        )
        views.setViewVisibility(R.id.project_dot, if (project == null) View.GONE else View.VISIBLE)
        views.setInt(R.id.project_dot, "setColorFilter", project?.color ?: ContextCompat.getColor(context, R.color.widget_primary))
        views.setOnClickPendingIntent(R.id.root, WidgetActions.open(context, project?.id))
        // Without data from the app there are no projects to choose from
        views.setOnClickPendingIntent(
            R.id.project_button,
            if (snapshot == null) WidgetActions.open(context, null) else WidgetActions.chooseProject(context, appWidgetId),
        )
        if (project == null) {
            views.setViewVisibility(R.id.add_task, View.GONE)
        } else {
            views.setViewVisibility(R.id.add_task, View.VISIBLE)
            views.setInt(R.id.add_task, "setColorFilter", project.color)
            views.setContentDescription(R.id.add_task, snapshot?.string("addTask"))
            views.setOnClickPendingIntent(R.id.add_task, WidgetActions.addTask(context, appWidgetId, project.id))
        }

        views.setTextViewText(R.id.empty, if (project == null) "" else snapshot?.string("noTasks") ?: "")
        views.setEmptyView(R.id.task_list, R.id.empty)
        views.setPendingIntentTemplate(R.id.task_list, WidgetActions.listItemTemplate(context, appWidgetId))

        val items = RemoteViewsCompat.RemoteCollectionItems.Builder().setHasStableIds(true).setViewTypeCount(1)
        if (snapshot != null && project != null) {
            val textColor = ContextCompat.getColor(context, R.color.widget_text)
            val doneTextColor = ContextCompat.getColor(context, R.color.widget_text_secondary)
            for (task in snapshot.visibleTasks(project)) {
                val item = RemoteViews(context.packageName, R.layout.widget_task_item)
                item.setTextViewText(R.id.task_title, task.title)
                item.setTextColor(R.id.task_title, if (task.isDone) doneTextColor else textColor)
                item.setImageViewResource(
                    R.id.task_check,
                    if (task.isDone) R.drawable.ic_widget_check_box else R.drawable.ic_widget_check_box_outline,
                )
                item.setInt(R.id.task_check, "setColorFilter", project.color)
                item.setContentDescription(R.id.task_item, task.title)
                if (task.canEdit) {
                    item.setOnClickFillInIntent(R.id.task_item, WidgetActions.toggleTaskFillIn(task.id))
                }
                items.addItem(task.id.hashCode().toLong(), item)
            }
        }
        RemoteViewsCompat.setRemoteAdapter(context, views, appWidgetId, R.id.task_list, items.build())
        return views
    }
}
