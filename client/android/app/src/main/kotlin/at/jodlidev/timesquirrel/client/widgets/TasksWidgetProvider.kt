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
 * Shows the project chosen for the widget, also while another project is recorded (then the recording can not be
 * stopped here). Without one, it shows the same project as [RecordingWidgetProvider]. Only open tasks are listed, tapping one marks it as done.
 * They are grouped by tag, tapping the header of a group collapses or expands it (see [TaskListReceiver]).
 * The header lets the user choose the project of the widget, start and stop a recording and add a task to the project.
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
        val state = snapshot?.state(WidgetSettings.projectId(context, appWidgetId), keepsChosenProject = true)
        val project = state?.project

        views.setTextViewText(
            R.id.project_name,
            project?.name ?: snapshot?.string("nothingActive") ?: context.getString(R.string.widget_open_app),
        )
        views.setViewVisibility(R.id.project_dot, if (project == null) View.GONE else View.VISIBLE)
        views.setInt(R.id.project_dot, "setColorFilter", project?.color ?: ContextCompat.getColor(context, R.color.widget_primary))
        // Without data from the app there are no projects to choose from
        if (snapshot != null) {
            views.setOnClickPendingIntent(R.id.project_button, WidgetActions.chooseProject(context, appWidgetId))
        }
        if (project == null || !state.canToggle) {
            views.setViewVisibility(R.id.toggle_recording, View.GONE)
        } else {
            views.setViewVisibility(R.id.toggle_recording, View.VISIBLE)
            views.setImageViewResource(R.id.toggle_recording, if (state.isRecording) R.drawable.ic_widget_stop else R.drawable.ic_widget_play)
            views.setInt(R.id.toggle_recording, "setColorFilter", project.color)
            views.setContentDescription(
                R.id.toggle_recording,
                snapshot.string(if (state.isRecording) "stopRecording" else "startRecording"),
            )
            views.setOnClickPendingIntent(R.id.toggle_recording, WidgetActions.toggleRecording(context, project.id, state.isRecording))
        }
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

        val items = RemoteViewsCompat.RemoteCollectionItems.Builder().setHasStableIds(true).setViewTypeCount(2)
        if (snapshot != null && project != null) {
            // Only open tasks: marking one as done removes it from the list
            val collapsedTags = WidgetSettings.collapsedTags(context, appWidgetId)
            for (group in snapshot.taskGroups(project)) {
                val isCollapsed = group.tag in collapsedTags
                if (group.tag != null) {
                    items.addItem(itemId("tag", group.tag), buildTagHeader(context, group.tag, group.tasks.size, isCollapsed))
                }
                if (isCollapsed) continue
                for (task in group.tasks) {
                    // A task is listed once for each of its tags
                    items.addItem(itemId("task", group.tag, task.id), buildTask(context, project, task))
                }
            }
        }
        RemoteViewsCompat.setRemoteAdapter(context, views, appWidgetId, R.id.task_list, items.build())
        return views
    }

    private fun buildTask(context: Context, project: WidgetSnapshot.Project, task: WidgetSnapshot.Task): RemoteViews {
        val item = RemoteViews(context.packageName, R.layout.widget_task_item)
        item.setTextViewText(R.id.task_title, task.title)
        item.setInt(R.id.task_check, "setColorFilter", project.color)
        item.setContentDescription(R.id.task_item, task.title)
        if (task.canEdit) {
            item.setOnClickFillInIntent(R.id.task_item, WidgetActions.toggleTaskFillIn(task.id))
        }
        return item
    }

    /** Shows the number of open tasks, as done tasks are not listed */
    private fun buildTagHeader(context: Context, tag: String, taskCount: Int, isCollapsed: Boolean): RemoteViews {
        val item = RemoteViews(context.packageName, R.layout.widget_task_tag)
        item.setTextViewText(R.id.tag_name, tag)
        item.setTextViewText(R.id.tag_count, taskCount.toString())
        item.setImageViewResource(R.id.tag_chevron, if (isCollapsed) R.drawable.ic_widget_chevron_right else R.drawable.ic_widget_expand_more)
        item.setOnClickFillInIntent(R.id.tag_header, WidgetActions.toggleTagFillIn(tag))
        return item
    }

    private fun itemId(vararg parts: String?): Long = parts.toList().hashCode().toLong()
}
