package com.noop.ui.forge

import android.Manifest
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import com.noop.R
import com.noop.notif.JournalReminder

/** The journal reminder's switch and time, the same on the journal page and in Settings (iOS `JournalReminderRow`). */
@Composable
internal fun JournalReminderRows() {
    val context = LocalContext.current
    var on by remember { mutableStateOf(JournalReminder.enabled(context)) }
    var minutes by remember { mutableIntStateOf(JournalReminder.minutes(context)) }
    var denied by remember { mutableStateOf(false) }
    fun turn(value: Boolean) {
        denied = !JournalReminder.setEnabled(context, value)
        on = JournalReminder.enabled(context)
    }
    // Android 13 and later ask before the first notification.
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { turn(true) }
    var morning by remember { mutableStateOf(com.noop.ui.JournalMorning.isEnabled(context)) }
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        // Yesterday's journal over Today on the first opening of the morning (`JournalMorning`).
        ToggleRow(stringResource(R.string.jb_ask_yesterday_morning), null, morning) { value ->
            com.noop.ui.JournalMorning.setEnabled(context, value)
            morning = value
        }
        RowDivider()
        ToggleRow(stringResource(R.string.journal_reminder), stringResource(R.string.journal_reminder_note), on) { value ->
            if (value && needsNotificationPermission(context)) ask.launch(Manifest.permission.POST_NOTIFICATIONS) else turn(value)
        }
        if (on) {
            RowDivider()
            SettingRow(stringResource(R.string.journal_reminder_time)) {
                TimeChip(minutes, stringResource(R.string.journal_reminder_time)) {
                    minutes = it
                    JournalReminder.setMinutes(context, it)
                }
            }
        }
        // As iOS (Settings, Journal): once each morning after a night was recorded, the "Last night" sheet.
        var morning by remember { mutableStateOf(ForgeMorningSheet.enabled(context)) }
        RowDivider()
        ToggleRow(stringResource(R.string.forge_morning_setting_title), stringResource(R.string.forge_morning_setting_note),
                  morning) { value ->
            morning = value
            ForgeMorningSheet.setEnabled(context, value)
        }
        if (denied) Text(stringResource(R.string.body_reminder_denied), style = Forge.type.caption,
                         color = ForgeTokens.Color.systemOrange.resolve())
    }
}
