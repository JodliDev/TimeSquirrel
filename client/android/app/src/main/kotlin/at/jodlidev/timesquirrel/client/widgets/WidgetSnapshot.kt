package at.jodlidev.timesquirrel.client.widgets

import android.content.Context
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONObject
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters
import java.time.temporal.WeekFields
import java.util.Locale

/**
 * The data the app writes for the home screen widgets (see lib/home_widgets/home_widget_data.dart, keep the keys in
 * sync) and what a widget shows at a given time.
 */
class WidgetSnapshot(json: JSONObject) {
    class Recording(val projectId: String, val description: String?, val payment: String?, val start: Long, val canStop: Boolean)
    class Timeblock(val projectId: String, val description: String?, val start: Long, val end: Long) {
        /** Timeblocks do not span over midnight */
        val day: LocalDate = Instant.ofEpochMilli(start).atZone(ZoneId.systemDefault()).toLocalDate()

        /** Minutes since midnight */
        val startMinute: Int get() = minuteOf(start)
        val endMinute: Int get() = minuteOf(end)

        private fun minuteOf(time: Long) =
            Instant.ofEpochMilli(time).atZone(ZoneId.systemDefault()).toLocalTime().let { it.hour * 60 + it.minute }

        fun isActive(now: Long) = start <= now && now < end
    }
    class Task(
        val id: String,
        val title: String,
        val isDone: Boolean,
        val tags: List<String>,
        val begin: String?,
        val canEdit: Boolean,
    )
    /** The tasks with [tag], or the ones without tags if it is null */
    class TaskGroup(val tag: String?, val tasks: List<Task>)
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
        /** A recording of a project that the widget does not show is running */
        val isOtherRecording: Boolean = false,
    ) {
        val isRecording get() = recording != null
        /** False without a project, without the permission of the team, or while another project is recorded */
        val canToggle get() = !isOtherRecording && (recording?.canStop ?: (project?.canStart == true))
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
                Task(
                    id = it.getString("id"),
                    title = it.getString("title"),
                    isDone = it.getBoolean("done"),
                    // Missing in snapshots of older versions of the app
                    tags = it.optJSONArray("tags")?.strings() ?: emptyList(),
                    begin = it.optStringOrNull("begin"),
                    canEdit = it.getBoolean("canEdit"),
                )
            },
        )
    }
    /** The project that was selected last in the recording controls of the app */
    val lastSelectedProjectId: String? = json.optStringOrNull("lastSelectedProject")
    /** The language of the texts. Missing in snapshots of older versions of the app */
    val locale: Locale = json.optStringOrNull("locale")?.let { Locale.forLanguageTag(it.replace('_', '-')) } ?: Locale.getDefault()
    /** The first day of the week chosen in the app, otherwise the one of the device */
    private val firstDayOfWeek: DayOfWeek = json.optInt("firstDayOfWeek").takeIf { it in 1..7 }?.let { DayOfWeek.of(it) }
        ?: WeekFields.of(Locale.getDefault()).firstDayOfWeek
    private val strings: JSONObject = json.getJSONObject("strings")

    fun string(key: String): String = strings.optString(key, "")

    fun project(id: String?): Project? = id?.let { projects.firstOrNull { project -> project.id == it } }

    /** The first timeblock whose time range contains [now] (like findActiveTimeblock in the app) */
    fun activeTimeblock(now: Long): Timeblock? = timeblocks.firstOrNull { it.isActive(now) }

    /** The timeblocks of the project [projectId] (null for all projects) that did not end yet, ordered by their start */
    fun upcomingTimeblocks(projectId: String?, now: Long): List<Timeblock> =
        timeblocks.filter { it.end > now && (projectId == null || it.projectId == projectId) }

    /** The timeblocks of the project [projectId] (null for all projects) on [day], ordered by their start */
    fun timeblocksOn(day: LocalDate, projectId: String?): List<Timeblock> =
        timeblocks.filter { it.day == day && (projectId == null || it.projectId == projectId) }

    /** The first day of the week of [day] */
    fun firstDayOfWeek(day: LocalDate): LocalDate = day.with(TemporalAdjusters.previousOrSame(firstDayOfWeek))

    /**
     * The running recording, otherwise the project chosen for the widget ([chosenProjectId], null for the current project),
     * otherwise the project of the active timeblock, otherwise the project that was selected last in the app.
     * With [keepsChosenProject], the project chosen for the widget comes before the running recording.
     */
    fun state(chosenProjectId: String?, keepsChosenProject: Boolean = false, now: Long = System.currentTimeMillis()): State {
        val recording = recording
        val chosenProject = project(chosenProjectId)
        val isOtherRecording = recording != null && keepsChosenProject && chosenProject != null && chosenProject.id != recording.projectId
        if (recording != null && !isOtherRecording) {
            val project = project(recording.projectId)
            return State(project, recording, recording.description, recording.payment)
        }
        val timeblock = activeTimeblock(now)
        val project = chosenProject ?: project(timeblock?.projectId) ?: project(lastSelectedProjectId)
        // The description of the timeblock only fits if the widget shows its project
        val description = if (project != null && timeblock?.projectId == project.id) timeblock.description else null
        return State(project, null, description, project?.payment, isOtherRecording)
    }

    /** Open tasks of [project] that have begun today (done tasks are left out, unlike the task list of the home screen) */
    fun visibleTasks(project: Project): List<Task> {
        val today = LocalDate.now().toString()
        return project.tasks.filter { !it.isDone && (it.begin == null || it.begin <= today) }
    }

    /**
     * [visibleTasks] grouped like the task list of the app: first the tasks without tags, then a group for every tag
     * (sorted alphabetically). A task with several tags is in each of their groups.
     */
    fun taskGroups(project: Project): List<TaskGroup> {
        val tasks = visibleTasks(project)
        val tags = tasks.flatMap { it.tags }.distinct().sortedBy { it.lowercase() }
        return listOf(TaskGroup(null, tasks.filter { it.tags.isEmpty() })) +
            tags.map { tag -> TaskGroup(tag, tasks.filter { tag in it.tags }) }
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

private fun JSONArray.strings(): List<String> = (0 until length()).map { getString(it) }

private fun JSONObject.optStringOrNull(key: String): String? = if (isNull(key)) null else optString(key, null)
