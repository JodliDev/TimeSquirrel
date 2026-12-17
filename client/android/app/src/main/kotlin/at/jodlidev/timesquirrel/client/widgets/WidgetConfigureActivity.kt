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
 * or a fixed one. The settings of the recording widget (shown when it is added before Android 12 and when it is
 * reconfigured), and opened by the header of the tasks widget.
 */
class WidgetConfigureActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    private class Option(val projectId: String?, val name: String, val color: Int?)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        appWidgetId = intent?.extras?.getInt(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        // Closing this screen without a choice removes a widget that is being added
        setResult(RESULT_CANCELED, resultIntent())
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        val snapshot = WidgetSnapshot.load(this)
        val automatic = snapshot?.string("automatic")?.ifEmpty { null } ?: getString(R.string.widget_automatic_project)
        val options = listOf(Option(null, automatic, null)) +
            (snapshot?.projects ?: emptyList()).map { Option(it.id, it.name, it.color) }
        val chosen = WidgetSettings.projectId(this, appWidgetId)

        val isDark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        val theme = if (isDark) android.R.style.Theme_DeviceDefault_Dialog_Alert else android.R.style.Theme_DeviceDefault_Light_Dialog_Alert
        val dialogContext = ContextThemeWrapper(this, theme)
        AlertDialog.Builder(dialogContext)
            .setTitle(R.string.widget_configure_title)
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
        setResult(RESULT_OK, resultIntent())
    }

    private fun updateWidget() {
        val manager = AppWidgetManager.getInstance(this)
        val provider = manager.getAppWidgetInfo(appWidgetId)?.provider ?: return
        val intent = Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
            .setComponent(ComponentName(this, provider.className))
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, intArrayOf(appWidgetId))
        sendBroadcast(intent)
    }

    private fun resultIntent() = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)

    /** Rows with the color of the project in front of its name */
    private inner class OptionAdapter(private val context: Context, private val options: List<Option>) : BaseAdapter() {
        override fun getCount() = options.size
        override fun getItem(position: Int) = options[position]
        override fun getItemId(position: Int) = position.toLong()

        override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
            val view = (convertView ?: LayoutInflater.from(context).inflate(android.R.layout.simple_list_item_single_choice, parent, false)) as TextView
            val option = options[position]
            view.text = option.name
            // The current project gets an invisible dot, so all names start at the same position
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
