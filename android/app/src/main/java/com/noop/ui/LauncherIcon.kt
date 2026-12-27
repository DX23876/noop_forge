package com.noop.ui

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import com.noop.R

/**
 * The launcher icon. The manifest declares one `activity-alias` per icon of the core's list (`AppIconCatalog`), and the
 * one that is enabled is the app's entry on the home screen. Which one that is, is read from the system, never from a
 * preference of our own, so an icon chosen in an older version stays chosen and the gallery cannot show another one.
 */
object LauncherIcon {
    /** Every launcher entry of the manifest with its icon; the first is the one a new install has. */
    val aliases: Map<String, Int> = linkedMapOf(
        "com.noop.IconDefault" to R.mipmap.ic_launcher,
        "com.noop.IconForged" to R.mipmap.ic_launcher_forged,
        "com.noop.IconChrome" to R.mipmap.ic_launcher_chrome,
        "com.noop.IconTitanium" to R.mipmap.ic_launcher_titanium,
        "com.noop.IconLumen" to R.mipmap.ic_launcher_lumen,
        "com.noop.IconCopper" to R.mipmap.ic_launcher_copper,
        "com.noop.IconBlack" to R.mipmap.ic_launcher_black,
        "com.noop.IconNavy" to R.mipmap.ic_launcher_navy,
    )

    /** The entry that is enabled now. */
    fun current(context: Context): String = current(states(context))

    /** Of the entries' own [states], the one switched on; none was ever touched: the manifest's default. */
    internal fun current(states: Map<String, Int>): String =
        states.entries.firstOrNull { it.value == PackageManager.COMPONENT_ENABLED_STATE_ENABLED }?.key ?: aliases.keys.first()

    /** What has to change so that [chosen] is the only entry: it comes first, so there is never a moment without one. */
    internal fun changes(chosen: String, states: Map<String, Int>): List<Pair<String, Int>> {
        val on = PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        val off = PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        return (listOf(chosen to on) + aliases.keys.filter { it != chosen }.map { it to off }).filter { (alias, state) ->
            when (val now = states[alias]) {
                // Untouched, an entry is what the manifest says: the first one on, every other one off.
                null, PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> (alias == aliases.keys.first()) != (state == on)
                else -> now != state
            }
        }
    }

    private fun states(context: Context): Map<String, Int> =
        aliases.keys.associateWith { context.packageManager.getComponentEnabledSetting(ComponentName(context, it)) }

    /**
     * Makes [alias] the app's entry. Our process stays (the strap's connection runs in it), but Android closes a page
     * that was opened through the entry now switched off, so the gallery asks before it calls this and never does
     * while a workout runs. Widgets belong to their own receivers and are not touched; the launcher shortcuts hang on
     * the entry and are published again for the new one.
     */
    fun set(context: Context, alias: String) {
        require(alias in aliases)
        val app = context.applicationContext
        val pm = app.packageManager
        val changes = changes(alias, states(app))
        if (changes.isEmpty()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // In one step, so the launcher reads the finished state and keeps the icon where it is.
            pm.setComponentEnabledSettings(changes.map { (name, state) ->
                PackageManager.ComponentEnabledSetting(ComponentName(app, name), state, PackageManager.DONT_KILL_APP)
            })
        } else {
            changes.forEach { (name, state) ->
                pm.setComponentEnabledSetting(ComponentName(app, name), state, PackageManager.DONT_KILL_APP)
            }
        }
        QuickShortcuts.publish(app)
    }
}
