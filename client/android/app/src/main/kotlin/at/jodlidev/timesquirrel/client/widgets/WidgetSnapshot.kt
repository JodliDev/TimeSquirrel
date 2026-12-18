package at.jodlidev.timesquirrel.client.widgets

import android.content.Context
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/**
 * The data the app writes for the home screen widgets (see lib/home_widgets/home_widget_data.dart, keep the keys in
 * sync) and what a widget shows at a given time.
 */
class WidgetSnapshot(json: JSONObject) {
    class Recording(val projectId: String, val description: String?, val payment: String?, val start: Long, val canStop: Boolean)
    class Timeblock(val projectId: String, val description: String?, val start: Long, val end: Long)
    class Task(val id: String, val title: String, val isDone: Boolean, val begin: String?, val canEdit: Boolean)
    class Project(
        val id: String,
        val name: String,
        val color: Int,
        val payment: String?,
        val canStart: Boolean,
        val tasks: List<Task>,
    )

    /** What a widget shows: the same as the recording controls of the home screen */
    class State(
        val project: Project?,
        val recording: Recording?,
        val description: String?,
        val payment: String?,
    ) {
        val isRecording get() = recording != null
    }

    val recording: Recording? = json.optJSONObject("recording")?.let {
        Recording(it.getString("project"), it.optStringOrNull("description"), it.optStringOrNull("payment"), it.getLong("start"), it.getBoolean("canStop"))
    }
    val timeblocks: List<Timeblock> = json.getJSONArray("timeblocks").objects().map {
        Timeblock(it.getString("project"), it.optStringOrNull("description"), it.getLong("start"), it.getLong("end"))
    }
    val projects: List<Project> = json.getJSONArray("projects").objects().map { project ->
        Project(
            id = project.getString("id"),
            name = project.getString("name"),
            // An ARGB value, which is larger than a signed 32 bit number
            color = project.getLong("color").toInt(),
            payment = project.optStringOrNull("payment"),
            canStart = project.getBoolean("canStart"),
            tasks = project.getJSONArray("tasks").objects().map {
                Task(it.getString("id"), it.getString("title"), it.getBoolean("done"), it.optStringOrNull("begin"), it.getBoolean("canEdit"))
            },
        )
    }
    /** The project that was selected last in the recording controls of the app */
    val lastSelectedProjectId: String? = json.optStringOrNull("lastSelectedProject")
    private val strings: JSONObject = json.getJSONObject("strings")

    fun string(key: String): String = strings.optString(key, "")

    fun project(id: String?): Project? = id?.let { projects.firstOrNull { project -> project.id == it } }

    /** The first timeblock whose time range contains [now] (like findActiveTimeblock in the app) */
    fun activeTimeblock(now: Long): Timeblock? = timeblocks.firstOrNull { it.start <= now && now < it.end }

    /**
     * The running recording, otherwise the project chosen for the widget ([chosenProjectId], null for the current project),
     * otherwise the project of the active timeblock, otherwise the project that was selected last in the app.
     */
    fun state(chosenProjectId: String?, now: Long = System.currentTimeMillis()): State {
        val recording = recording
        if (recording != null) {
            val project = project(recording.projectId)
            return State(project, recording, recording.description, recording.payment)
        }
        val timeblock = activeTimeblock(now)
        val project = project(chosenProjectId) ?: project(timeblock?.projectId) ?: project(lastSelectedProjectId)
        // The description of the timeblock only fits if the widget shows its project
        val description = if (project != null && timeblock?.projectId == project.id) timeblock.description else null
        return State(project, null, description, project?.payment)
    }

    /** Open tasks of [project] that have begun today (done tasks are left out, unlike the task list of the home screen) */
    fun visibleTasks(project: Project): List<Task> {
        val today = LocalDate.now().toString()
        return project.tasks.filter { !it.isDone && (it.begin == null || it.begin <= today) }
    }

    companion object {
        private const val SNAPSHOT_KEY = "snapshot"
        private const val SUPPORTED_VERSION = 1

        /** The snapshot written by the app, null if the app did not write one yet */
        fun load(context: Context): WidgetSnapshot? {
            val raw = HomeWidgetPlugin.getData(context).getString(SNAPSHOT_KEY, null) ?: return null
            return try {
                val json = JSONObject(raw)
                if (json.optInt("version") != SUPPORTED_VERSION) null else WidgetSnapshot(json)
            } catch (error: Exception) {
                android.util.Log.w("TimeSquirrelWidgets", "Could not read the widget data", error)
                null
            }
        }
    }
}

private fun JSONArray.objects(): List<JSONObject> = (0 until length()).map { getJSONObject(it) }

private fun JSONObject.optStringOrNull(key: String): String? = if (isNull(key)) null else optString(key, null)
