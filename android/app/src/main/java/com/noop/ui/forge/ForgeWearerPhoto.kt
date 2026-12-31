package com.noop.ui.forge

import androidx.annotation.DrawableRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import com.noop.ui.ProfileStore

/*
 * Whose picture stands on a page, for the pages that name their own (iOS `WearerPicture`): the one that fits the profile, and
 * [unsaid] while it does not say. The Training and goal pages get the finished name from the core, which picks by the same rule.
 */

@Composable
@DrawableRes
internal fun wearerPhoto(@DrawableRes man: Int, @DrawableRes woman: Int, @DrawableRes unsaid: Int): Int = wearing(man, woman, unsaid)

/** The same by the shared asset name, for `StudioPhotoHeader` and `StudioPhotoImage`. */
@Composable
internal fun wearerPhoto(man: String, woman: String, unsaid: String = man): String = wearing(man, woman, unsaid)

@Composable
private fun <T> wearing(man: T, woman: T, unsaid: T): T {
    val context = LocalContext.current
    return when (remember { ProfileStore.from(context).picturePerson }) { "m" -> man; "f" -> woman; else -> unsaid }
}
