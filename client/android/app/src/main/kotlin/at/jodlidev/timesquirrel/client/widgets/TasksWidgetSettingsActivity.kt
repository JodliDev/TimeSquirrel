package at.jodlidev.timesquirrel.client.widgets

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import android.widget.FrameLayout
import at.jodlidev.timesquirrel.client.R

/**
 * The settings of the tasks widget, shown when it is added (before Android 12) and when it is reconfigured.
 * Empty for now: the project is chosen in the header of the widget (see [WidgetConfigureActivity]).
 */
class TasksWidgetSettingsActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        val isDark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        setTheme(if (isDark) android.R.style.Theme_DeviceDefault else android.R.style.Theme_DeviceDefault_Light)
        super.onCreate(savedInstanceState)

        val appWidgetId = intent?.extras?.getInt(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        // There is nothing to choose, so a widget that is being added is kept however this screen is closed
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId))
        setTitle(R.string.widget_settings_title)
        setContentView(FrameLayout(this))
    }
}
