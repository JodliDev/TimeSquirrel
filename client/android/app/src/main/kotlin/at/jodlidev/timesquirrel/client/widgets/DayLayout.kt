package at.jodlidev.timesquirrel.client.widgets

/** A timeblock in the timeline of a day. Timeblocks that overlap (a [Cluster]) are shown side by side in lanes. */
class PlacedTimeblock(val timeblock: WidgetSnapshot.Timeblock, val startMinute: Int, val endMinute: Int, val lane: Int) {
    /** From the start to the end of the part in [hour], as minutes of that hour. Without length if it is not in [hour] */
    fun minutesIn(hour: Int): IntRange =
        (startMinute - hour * 60).coerceIn(0, 60)..(endMinute - hour * 60).coerceIn(0, 60)

    class Cluster(val timeblocks: List<PlacedTimeblock>) {
        val laneCount = timeblocks.maxOf { it.lane } + 1
        val startMinute = timeblocks.minOf { it.startMinute }
        val endMinute = timeblocks.maxOf { it.endMinute }
    }

    companion object {
        /** [timeblocks] of one day, ordered by their start */
        fun clusters(timeblocks: List<WidgetSnapshot.Timeblock>): List<Cluster> {
            val clusters = mutableListOf<MutableList<PlacedTimeblock>>()
            for (block in timeblocks) {
                val start = block.startMinute
                val end = block.endMinute
                var cluster = clusters.lastOrNull()
                if (cluster == null || cluster.all { it.endMinute <= start }) {
                    cluster = mutableListOf<PlacedTimeblock>().also { clusters.add(it) }
                }
                val usedLanes = cluster.filter { it.endMinute > start }.map { it.lane }.toSet()
                cluster.add(PlacedTimeblock(block, start, end, generateSequence(0) { it + 1 }.first { it !in usedLanes }))
            }
            return clusters.map { Cluster(it) }
        }
    }
}
