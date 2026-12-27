package com.noop.ui.forge

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.noop.core.StudioText
import com.noop.notif.MessagePicture
import com.noop.ui.NoopPrefs

/**
 * "With a picture" for the message of the morning and the weekly review ([MessagePicture]), under Daily reports. Off until it is turned
 * on: a notification is seen on the lock screen, by others too.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun MessagePictureSwitch() {
    if (!pageReady("figure")) return
    val context = LocalContext.current
    var isOn by remember { mutableStateOf(MessagePicture.isOn(context)) }
    RowDivider()
    ToggleRow(StudioText.t("With a picture"),
              StudioText.t("The morning summary shows your night and the weekly review your week. The picture can be seen on the lock screen."), isOn) {
        isOn = it
        NoopPrefs.of(context).edit().putBoolean(MessagePicture.KEY, it).apply()
    }
}
