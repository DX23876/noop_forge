package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Test

class ForgeMenuHuesTest {
    @Test
    fun topicsMatchTheSharedTable() {
        val table = MenuTopic.entries.associate { it.name to it.hue.name }
        assertEquals(
            linkedMapOf(
                "heart" to "red", "sleep" to "indigo", "training" to "orange", "food" to "green", "water" to "teal",
                "coach" to "purple", "body" to "pink", "device" to "blue", "mind" to "mint", "journal" to "brown",
                "goals" to "yellow", "neutral" to "gray",
            ).toList(),
            table.toList(),
        )
    }

    @Test
    fun noTwoTopicsShareAHue() {
        assertEquals(MenuTopic.entries.size, MenuTopic.entries.map { it.hue }.toSet().size)
    }

    @Test
    fun everyHueIsItsSystemToken() {
        assertSame(ForgeTokens.Color.systemBlue, MenuHue.blue.token)
        assertSame(ForgeTokens.Color.systemTeal, MenuHue.teal.token)
        assertSame(ForgeTokens.Color.systemCyan, MenuHue.cyan.token)
        assertSame(ForgeTokens.Color.systemIndigo, MenuHue.indigo.token)
        assertSame(ForgeTokens.Color.systemPurple, MenuHue.purple.token)
        assertSame(ForgeTokens.Color.systemPink, MenuHue.pink.token)
        assertSame(ForgeTokens.Color.systemRed, MenuHue.red.token)
        assertSame(ForgeTokens.Color.systemOrange, MenuHue.orange.token)
        assertSame(ForgeTokens.Color.systemYellow, MenuHue.yellow.token)
        assertSame(ForgeTokens.Color.systemGreen, MenuHue.green.token)
        assertSame(ForgeTokens.Color.systemMint, MenuHue.mint.token)
        assertSame(ForgeTokens.Color.systemBrown, MenuHue.brown.token)
        assertSame(ForgeTokens.Color.systemGray, MenuHue.gray.token)
    }
}
