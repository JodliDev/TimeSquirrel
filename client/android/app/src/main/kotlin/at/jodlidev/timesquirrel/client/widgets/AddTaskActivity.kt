package at.jodlidev.timesquirrel.client.widgets

import android.content.Context
import android.os.Bundle
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Only the dialog to add a task, above the home screen (the plus button of the tasks widget). Shows the Dart app of
 * addTaskMain in lib/main.dart (see lib/home_widgets/add_task_app.dart), which asks to close this activity when the
 * dialog is closed.
 */
class AddTaskActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine = AddTaskEngine.get(context)

    override fun shouldDestroyEngineWithHost() = false

    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AddTaskEngine.attach(this, intent.getStringExtra(EXTRA_PROJECT))
    }

    override fun onDestroy() {
        AddTaskEngine.detach(this)
        super.onDestroy()
    }

    companion object {
        const val EXTRA_PROJECT = "project"
    }
}

/**
 * The engine of [AddTaskActivity], kept for the lifetime of the process. Destroying it would also end the database
 * isolate that is shared with the app if this engine started it, without unregistering it, so the next connection to
 * the database (also of the app) would wait forever.
 */
private object AddTaskEngine {
    /** Keep in sync with lib/home_widgets/add_task_app.dart */
    private const val CHANNEL = "at.jodlidev.timesquirrel/add_task"
    private const val ENTRYPOINT = "addTaskMain"

    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    /** Whether the Dart app listens to the channel */
    private var isReady = false
    private var activity: AddTaskActivity? = null
    /** The project to show the dialog for, as soon as the Dart app is ready */
    private var pendingProject: String? = null

    fun get(context: Context): FlutterEngine = engine ?: create(context.applicationContext)

    private fun create(context: Context): FlutterEngine {
        val engine = FlutterEngine(context)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "ready" -> {
                        isReady = true
                        showPending()
                    }
                    "close" -> activity?.finish()
                }
                result.success(null)
            }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(FlutterInjector.instance().flutterLoader().findAppBundlePath(), ENTRYPOINT),
        )
        this.engine = engine
        return engine
    }

    fun attach(activity: AddTaskActivity, projectId: String?) {
        this.activity = activity
        if (projectId == null) {
            activity.finish()
            return
        }
        pendingProject = projectId
        showPending()
    }

    fun detach(activity: AddTaskActivity) {
        if (this.activity == activity) this.activity = null
    }

    private fun showPending() {
        val projectId = pendingProject ?: return
        if (!isReady) return
        pendingProject = null
        channel?.invokeMethod("show", projectId)
    }
}
