package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreTrainingLayout
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * "Arrange page" for the Training tab (#96), as iOS's `ForgeTrainingLayoutEditor`: every section in its order, an eye
 * to hide or show it and arrows to move it (iOS drags), Reset while the layout is not the default. Start training is
 * not a section and always stays on top. Each change goes through the core and is kept at once.
 */
@Composable
internal fun ForgeTrainingLayoutEditor(layout: CoreTrainingLayout.Layout, onChange: (CoreTrainingLayout.Layout) -> Unit,
                                       onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val colors = Forge.colors
    fun apply(change: () -> CoreTrainingLayout.Layout) {
        scope.launch { onChange(withContext(Dispatchers.IO) { change() }) }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.forge_tr_arrange_page)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                layout.order.forEachIndexed { index, section ->
                    val hidden = section in layout.hidden
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text(sectionTitle(section), style = Forge.type.body,
                             color = if (hidden) colors.textTertiary else colors.text, modifier = Modifier.weight(1f))
                        IconButton(onClick = { apply { CoreTrainingLayout.setHidden(context, section, !hidden) } }) {
                            Icon(if (hidden) Icons.Rounded.VisibilityOff else Icons.Rounded.Visibility,
                                 contentDescription = stringResource(if (hidden) R.string.forge_tr_arrange_show else R.string.forge_tr_arrange_hide),
                                 tint = if (hidden) colors.textTertiary else colors.text, modifier = Modifier.size(22.dp))
                        }
                        IconButton(onClick = { apply { CoreTrainingLayout.move(context, index, index - 1) } }, enabled = index > 0) {
                            Icon(Icons.Rounded.KeyboardArrowUp, contentDescription = stringResource(R.string.forge_tr_arrange_up),
                                 tint = if (index > 0) colors.textSecondary else colors.textTertiary.copy(alpha = 0.4f))
                        }
                        IconButton(onClick = { apply { CoreTrainingLayout.move(context, index, index + 1) } },
                                   enabled = index < layout.order.lastIndex) {
                            Icon(Icons.Rounded.KeyboardArrowDown, contentDescription = stringResource(R.string.forge_tr_arrange_down),
                                 tint = if (index < layout.order.lastIndex) colors.textSecondary else colors.textTertiary.copy(alpha = 0.4f))
                        }
                    }
                }
                Spacer(Modifier.width(4.dp))
                Text(stringResource(R.string.forge_tr_arrange_footer), style = Forge.type.footnote, color = colors.textSecondary)
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.l10n_today_screen_done_e9b450d1)) }
        },
        dismissButton = if (layout.isDefault) null else {
            { TextButton(onClick = { apply { CoreTrainingLayout.reset(context) } }) { Text(stringResource(R.string.forge_tr_arrange_reset)) } }
        },
        containerColor = colors.surface,
    )
}

/** The section's name, the same words as its heading on the page and as iOS's editor. */
@Composable
private fun sectionTitle(section: String): String = when (section) {
    CoreTrainingLayout.ADVICE -> stringResource(R.string.forge_tg_overline)
    CoreTrainingLayout.PLANS -> stringResource(R.string.forge_tr_your_plans)
    CoreTrainingLayout.LIBRARY -> stringResource(R.string.forge_tr_plan_library)
    CoreTrainingLayout.MUSCLES -> stringResource(R.string.forge_report_muscles)
    CoreTrainingLayout.BODY -> stringResource(R.string.forge_tr_section_body)
    else -> stringResource(R.string.forge_tr_your_week)
}
