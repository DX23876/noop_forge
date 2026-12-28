package com.noop.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CoreRevisionsTest {
    /** Every operation that writes food, whichever page calls it, has the counters read again. */
    @Test fun `a write of food is followed by a look at the counters`() {
        val writes = listOf("food.logCart", "coach.foodCartComplete", "coach.foodClassifyKept", "food.quick", "food.edit", "food.delete",
            "food.copy", "food.repeatDays", "food.saveOwn", "food.deleteOwn", "food.correct", "food.makeRecipe", "food.deleteRecipe",
            "food.setFavourite", "food.saveMeal", "food.deleteMeal", "food.logMeal", "food.blockLog", "food.potKeepDish",
            "food.potLog", "food.portionDelete", "food.potRefill", "food.potSplit", "food.potChange", "food.potDelete",
            "food.importHealth", "food.planSetDayComplete", "food.someNewWrite")
        assertEquals(emptyList<String>(), writes.filterNot(CoreRevisions::mayChangeFood))
    }

    @Test fun `the reads of a page, and looking at the counters, start no further look`() {
        listOf("food.day", "food.week", "food.quality", "store.revisions", "read.day", "coach.page").forEach {
            assertFalse(it, CoreRevisions.mayChangeFood(it))
        }
    }

    @Test fun `counters are read by kind and an error is no answer`() {
        assertEquals(mapOf("food" to 3, "sleep" to 1), CoreRevisions.parse("""{"food":3,"sleep":1}"""))
        assertNull(CoreRevisions.parse("""{"error":"noStore"}"""))
        assertTrue(CoreRevisions.FOOD_READS.all { it.startsWith("food.") })
    }
}
