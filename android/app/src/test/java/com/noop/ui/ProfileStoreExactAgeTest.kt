package com.noop.ui

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

/** The exact age (whole years plus the share of the year since the last birthday) that the AgeLess page uses. */
class ProfileStoreExactAgeTest {

    private val zone: ZoneId = ZoneId.systemDefault()

    private fun dobMillis(date: LocalDate): Long = date.atStartOfDay(zone).toInstant().toEpochMilli()

    @Test
    fun halfway_through_the_year_gives_twenty_and_a_half() {
        val dob = LocalDate.of(2006, 6, 12)
        val today = LocalDate.of(2026, 12, 12) // 183 days after the 20th birthday, of 365
        val age = ProfileStore.exactYearsFromDob(dobMillis(dob), today)
        assertEquals(20.5, age, 0.01)
    }

    @Test
    fun on_the_birthday_the_age_is_the_whole_number() {
        val dob = LocalDate.of(2006, 6, 12)
        assertEquals(20.0, ProfileStore.exactYearsFromDob(dobMillis(dob), LocalDate.of(2026, 6, 12)), 1e-9)
    }

    @Test
    fun whole_years_match_the_integer_age_everywhere_in_the_year() {
        val dob = LocalDate.of(2006, 6, 12)
        for (day in listOf(LocalDate.of(2026, 6, 13), LocalDate.of(2026, 9, 1), LocalDate.of(2027, 6, 11))) {
            val exact = ProfileStore.exactYearsFromDob(dobMillis(dob), day)
            assertEquals(ProfileStore.yearsFromDob(dobMillis(dob)).toDouble(), Math.floor(exact), 1e-9)
        }
    }

    @Test
    fun the_fraction_stays_between_zero_and_one() {
        val dob = LocalDate.of(2006, 6, 12)
        val exact = ProfileStore.exactYearsFromDob(dobMillis(dob), LocalDate.of(2027, 6, 11))
        assert(exact >= 20.0 && exact < 21.0) { "was $exact" }
    }
}
