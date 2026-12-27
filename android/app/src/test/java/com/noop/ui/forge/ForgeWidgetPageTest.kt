package com.noop.ui.forge

import com.noop.widget.WidgetPage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** Every widget page has a place in both designs, and only the pages Today opens itself have none here. */
class ForgeWidgetPageTest {
    @Test fun everyPageHasAPlace() {
        val rosters = FreeTab.offered.values.map { ForgeDesign.tabs(newDesign = true, free = it) } +
            listOf(ForgeDesign.tabs(newDesign = false, free = ForgeTab.Nutrition))
        rosters.forEach { tabs ->
            WidgetPage.entries.forEach { page ->
                val place = widgetPlace(page, tabs)
                if (page == WidgetPage.Weight || page == WidgetPage.Charge) assertNull(place) else assertNotNull(page.name, place)
                // A tab the bar does not show would leave the tap without an effect.
                if (place is WidgetPlace.Tab) assertEquals(page.name, true, place.tab in tabs)
            }
        }
    }

    @Test fun foodAndHealthOpenAsPagesWithoutTheirTab() {
        assertEquals(WidgetPlace.Tab(ForgeTab.Nutrition), widgetPlace(WidgetPage.Food, listOf(ForgeTab.Nutrition)))
        assertEquals(WidgetPlace.Dest(MoreDest.Food), widgetPlace(WidgetPage.Food, emptyList()))
        assertEquals(WidgetPlace.Dest(MoreDest.Vitals), widgetPlace(WidgetPage.Health, emptyList()))
        // Nutrition gave its place to the goals: its widget opens the page, the goals widget the tab.
        val goalsInstead = ForgeDesign.tabs(newDesign = true, free = ForgeTab.Goals)
        assertEquals(WidgetPlace.Dest(MoreDest.Food), widgetPlace(WidgetPage.Food, goalsInstead))
        assertEquals(WidgetPlace.Tab(ForgeTab.Goals), widgetPlace(WidgetPage.Goals, goalsInstead))
        assertEquals(WidgetPlace.Dest(MoreDest.Goals), widgetPlace(WidgetPage.Goals, ForgeDesign.tabs(true, ForgeTab.Nutrition)))
    }
}
