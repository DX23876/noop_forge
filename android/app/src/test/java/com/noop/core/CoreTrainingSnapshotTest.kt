package com.noop.core

import org.junit.Assert.assertEquals
import org.junit.Test

/** What the Training page reads from the core. */
class CoreTrainingSnapshotTest {
    /** The page showed no resting routine although the core sent them: the reader parsed them and passed them on to no one. */
    @Test
    fun `the routines of a resting plan reach the page with their plan's name`() {
        val snapshot = CoreTraining.parseSnapshot(
            """{"exercises":[],"plan":{"routines":[{"id":"A","title":"Push","exercises":[]}]},
                "routineWeekdays":{"B":[1,4]},
                "resting":[{"routine":{"id":"B","title":"Legs","exercises":[{"exerciseId":"squat"}]},"planTitle":"Winter"}]}""")!!
        assertEquals(listOf("Push"), snapshot.routines.map { it.title })
        assertEquals(listOf("Legs"), snapshot.resting.map { it.title })
        assertEquals("Winter", snapshot.resting.single().planTitle)
        assertEquals(listOf(1, 4), snapshot.resting.single().weekdays)
        assertEquals(1, snapshot.resting.single().exerciseCount)
    }
}
