package com.noop.ui.forge

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color

/**
 * Every sheet of the app. Material's own keeps the whole sheet above the system's navigation strip, so the page behind it
 * showed through below the sheet's edge. This one reaches the screen's edge and keeps only its content above the strip.
 * A content that already pads itself with `navigationBarsPadding` is not padded twice: the inset is consumed here. So is
 * the status bar's: a page shown in a sheet lies below it and left an empty strip at its top with `statusBarsPadding`.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ForgeBottomSheet(onDismissRequest: () -> Unit, modifier: Modifier = Modifier,
                     sheetState: SheetState = rememberModalBottomSheetState(),
                     containerColor: Color = BottomSheetDefaults.ContainerColor,
                     dragHandle: @Composable (() -> Unit)? = { BottomSheetDefaults.DragHandle() },
                     content: @Composable ColumnScope.() -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismissRequest, modifier = modifier, sheetState = sheetState,
                     containerColor = containerColor, dragHandle = dragHandle, windowInsets = WindowInsets(0)) {
        Column(Modifier.navigationBarsPadding().consumeWindowInsets(WindowInsets.statusBars), content = content)
    }
}
