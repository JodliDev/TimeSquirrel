package at.jodlidev.timesquirrel.client.widgets

import android.app.Activity
import android.app.AlertDialog
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.TypedValue
import android.view.ContextThemeWrapper
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.TextView
import at.jodlidev.timesquirrel.client.R

/**
 * Lets the user choose the project of a widget: the current project (of the running recording or the active timeblock)
 * or a fixed one. The widgets with timeblocks ([CalendarWidgetProvider]) show all projects or a fixed one.
 * Opened by tapping the project of the recording widget or the header of the other widgets.
 */
class ProjectPickerActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    private class Option(val projectId: String?, val name: String, val color: Int?)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        appWidgetId = intent?.extras?.getInt(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        val snapshot = WidgetSnapshot.load(this)
        val provider = AppWidgetManager.getInstance(this).getAppWidgetInfo(appWidgetId)?.provider
        val showsAllProjects = provider != null && CalendarWidgetProvider::class.java.isAssignableFrom(Class.forName(provider.className))
        val withoutProject = if (showsAllProjects) {
            snapshot?.string("allProjects")?.ifEmpty { null } ?: getString(R.string.widget_all_projects)
        } else {
            snapshot?.string("automatic")?.ifEmpty { null } ?: getString(R.string.widget_automatic_project)
        }
        val options = listOf(Option(null, withoutProject, null)) +
            (snapshot?.projects ?: emptyList()).map { Option(it.id, it.name, it.color) }
        val chosen = WidgetSettings.projectId(this, appWidgetId)

        val isDark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        val theme = if (isDark) android.R.style.Theme_DeviceDefault_Dialog_Alert else android.R.style.Theme_DeviceDefault_Light_Dialog_Alert
        val dialogContext = ContextThemeWrapper(this, theme)
        AlertDialog.Builder(dialogContext)
            .setTitle(R.string.widget_project_picker_title)
            .setSingleChoiceItems(OptionAdapter(dialogContext, options), options.indexOfFirst { it.projectId == chosen }.coerceAtLeast(0)) { dialog, index ->
                choose(options[index].projectId)
                dialog.dismiss()
            }
            .setOnDismissListener { finish() }
            .show()
    }

    private fun choose(projectId: String?) {
        WidgetSettings.setProjectId(this, appWidgetId, projectId)
        updateWidget()
    }

    private fun updateWidget() {
        val manager = AppWidgetManager.getInstance(this)
        val provider = manager.getAppWidgetInfo(appWidgetId)?.provider ?: return
        val intent = Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
            .setComponent(ComponentName(this, provider.className))
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, intArrayOf(appWidgetId))
        sendBroadcast(intent)
    }

    /** Rows with the color of the project in front of its name */
    private inner class OptionAdapter(private val context: Context, private val options: List<Option>) : BaseAdapter() {
        override fun getCount() = options.size
        override fun getItem(position: Int) = options[position]
        override fun getItemId(position: Int) = position.toLong()

        override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
            val view = (convertView ?: LayoutInflater.from(context).inflate(android.R.layout.simple_list_item_single_choice, parent, false)) as TextView
            val option = options[position]
            view.text = option.name
            // The option without a project gets an invisible dot, so all names start at the same position
            val size = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 12f, resources.displayMetrics).toInt()
            val dot = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(option.color ?: Color.TRANSPARENT)
                setSize(size, size)
            }
            view.setCompoundDrawablesRelativeWithIntrinsicBounds(dot, null, view.compoundDrawablesRelative[2], null)
            view.compoundDrawablePadding = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 12f, resources.displayMetrics).toInt()
            return view
        }
    }
}
