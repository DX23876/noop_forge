package com.noop.ui.forge

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Looper
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.StudioText
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.firstOrNull
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Where the wearer is, once, for one answer: the nearest own route, a loop from here, a place to keep private. Asked only when
 * something that says so is tapped, handed to whoever asked and written nowhere.
 *
 * Analysis migration required: no.
 */
internal sealed interface WhereIAm {
    data class Here(val at: LatLng) : WhereIAm
    /** The wearer does not share the location with the app. */
    data object Refused : WhereIAm
    data object NotFound : WhereIAm
}

/** Shows the system's question where it has not been answered yet. A rough place is enough for these answers. */
@Composable
internal fun rememberWhereIAm(onAnswer: (WhereIAm) -> Unit): () -> Unit {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val answer by rememberUpdatedState(onAnswer)
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { granted ->
        if (granted.values.any { it }) scope.launch { answer(findMe(context)) } else answer(WhereIAm.Refused)
    }
    return {
        if (PERMISSIONS.any { ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED }) scope.launch { answer(findMe(context)) }
        else launcher.launch(PERMISSIONS)
    }
}

private val PERMISSIONS = arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

/** The first fix that is good enough, or after a while the best there was. */
@SuppressLint("MissingPermission")
private suspend fun findMe(context: Context): WhereIAm {
    val manager = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return WhereIAm.NotFound
    val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
        .plus(if (Build.VERSION.SDK_INT >= 31) listOf(LocationManager.FUSED_PROVIDER) else emptyList())
        .filter { runCatching { manager.isProviderEnabled(it) }.getOrDefault(false) }
    if (providers.isEmpty()) return WhereIAm.NotFound
    var best: Location? = null
    val fixes = callbackFlow<Location> {
        val listener = object : LocationListener {
            override fun onLocationChanged(location: Location) { trySend(location) }
            // Android 8 to 10 call these and have no body for them.
            @Deprecated("Deprecated in Java") override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
            override fun onProviderEnabled(provider: String) = Unit
            override fun onProviderDisabled(provider: String) = Unit
        }
        // Without the exact position allowed, the satellites refuse and the others answer.
        providers.forEach { runCatching { manager.requestLocationUpdates(it, 0L, 0f, listener, Looper.getMainLooper()) } }
        awaitClose { manager.removeUpdates(listener) }
    }
    withTimeoutOrNull(12_000) { fixes.onEach { fix -> if (fix.accuracy < (best?.accuracy ?: Float.MAX_VALUE)) best = fix }.firstOrNull { it.accuracy <= 50 } }
    return best?.let { WhereIAm.Here(LatLng(it.latitude, it.longitude)) } ?: WhereIAm.NotFound
}

/** What a page says when it could not learn where the wearer is. [instead] is what works without it. */
@Composable
internal fun WhereIAmNote(answer: WhereIAm, instead: String) {
    val context = LocalContext.current
    fun settings() {
        runCatching {
            context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
    when (answer) {
        is WhereIAm.Here -> Unit
        WhereIAm.Refused -> ForgeStateLine(ForgeShown.Empty(StudioText.t("Forge may not see where you are.") + " " + instead, StudioText.t("Open Settings") to ::settings))
        WhereIAm.NotFound -> ForgeStateLine(ForgeShown.Empty(StudioText.t("Your location was not found just now.") + " " + instead))
    }
}
