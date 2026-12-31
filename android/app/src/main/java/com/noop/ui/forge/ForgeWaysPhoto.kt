package com.noop.ui.forge

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** A photograph with a sentence on it. The text decides the height, so large type makes the picture taller. The iPhone's `RoutePhotoCard`. */
@Composable
internal fun RoutePhotoCard(@DrawableRes photo: Int, title: String, line: String, room: Dp = 120.dp, onClick: (() -> Unit)? = null) {
    Box(Modifier.fillMaxWidth().height(IntrinsicSize.Min).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(Color.Black)  // theme-ok: on a photo
            .then(if (onClick == null) Modifier else Modifier.clickable(role = Role.Button, onClick = onClick))) {
        Image(painterResource(photo), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(0.25f to Color.Transparent, 0.7f to Color.Black.copy(alpha = 0.62f),  // theme-ok: on a photo
                                                                         1f to Color.Black.copy(alpha = 0.8f))))  // theme-ok: on a photo
        Column(Modifier.fillMaxWidth().padding(ForgeMetrics.space4), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Spacer(Modifier.height(room))
            Text(title, Modifier.semantics { heading() }, style = Forge.type.title2, color = Color.White)  // theme-ok: on a photo
            Text(line, style = Forge.type.body, color = Color.White.copy(alpha = 0.88f))  // theme-ok: on a photo
        }
    }
}
