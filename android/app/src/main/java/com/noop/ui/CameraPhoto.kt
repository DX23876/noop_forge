package com.noop.ui

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import java.io.File

/**
 * One photo from the system camera into [file], a file in a folder the app's FileProvider shares. Returns what a "Take a
 * photo" button does. The app declares the camera permission for the barcode scanner, and Android then refuses to open
 * the camera app for it until that permission is granted, so it is asked for first; [onUnavailable] says that the
 * answer was no, or that the phone has no camera app.
 */
@Composable
internal fun rememberCameraPhoto(file: File, onUnavailable: () -> Unit = {}, onPhoto: (Uri) -> Unit): () -> Unit {
    val context = LocalContext.current
    val uri = remember(file) {
        runCatching { FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file) }.getOrNull()
    }
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        if (ok && uri != null) onPhoto(uri)
    }
    fun open() {
        if (uri == null || runCatching { camera.launch(uri) }.isFailure) onUnavailable()
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) open() else onUnavailable()
    }
    return {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) open()
        else permission.launch(Manifest.permission.CAMERA)
    }
}
