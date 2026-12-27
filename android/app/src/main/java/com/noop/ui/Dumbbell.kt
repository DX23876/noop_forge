package com.noop.ui

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.VectorPath

/**
 * The strength symbol, lying flat as the iPhone's `dumbbell.fill` does. Material's own stands at an angle, and small in a
 * list it read like the arrow that makes a picture larger (photo round 2026-12-27). Every screen takes this one.
 */
val Icons.Rounded.Dumbbell: ImageVector get() = flatDumbbell

private val flatDumbbell: ImageVector by lazy {
    val slanted = Icons.Rounded.FitnessCenter
    ImageVector.Builder("Rounded.Dumbbell", slanted.defaultWidth, slanted.defaultHeight,
                        slanted.viewportWidth, slanted.viewportHeight).apply {
        addGroup(rotate = -45f, pivotX = slanted.viewportWidth / 2, pivotY = slanted.viewportHeight / 2)
        slanted.root.forEach { node -> if (node is VectorPath) addPath(node.pathData, fill = node.fill) }
        clearGroup()
    }.build()
}
