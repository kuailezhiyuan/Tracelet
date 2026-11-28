package com.ikolvi.tracelet.sdk.location

import android.Manifest
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.os.Build
import android.os.SystemClock
import androidx.core.content.ContextCompat
import androidx.core.location.LocationCompat
import com.ikolvi.tracelet.sdk.receiver.GeofenceBroadcastReceiver
import com.ikolvi.tracelet.sdk.util.TraceletLog
import com.ikolvi.tracelet.sdk.wrapper.AospGeofencingClient
import com.ikolvi.tracelet.sdk.wrapper.TraceletGeofence
import com.ikolvi.tracelet.sdk.wrapper.TraceletGeofencingClient
import com.ikolvi.tracelet.sdk.wrapper.TraceletGeofencingRequest
import com.ikolvi.tracelet.sdk.wrapper.TraceletServices
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/** Tracks one stationary interval without using the persisted user-geofence list. */
internal class StationaryExitMonitor(
    private val context: Context,
    private val onSystemExit: (String) -> Unit,
) {
    companion object {
        const val ACTION = "com.ikolvi.tracelet.STATIONARY_EXIT"
        private const val EXIT = 2
        private const val MAX_ANCHOR_AGE_MS = 120_000L
        private const val MAX_CURRENT_FIX_AGE_MS = 15_000L

        // Keep an orphaned system registration bounded if the process dies
        // before cleanup. The location-stream check has no time limit.
        private const val REGION_EXPIRATION_MS = 24 * 60 * 60 * 1000L
        private val systemCallbacks = ConcurrentHashMap<String, (String) -> Unit>()

        fun deliverSystemExit(identifier: String) {
            systemCallbacks[identifier]?.invoke(identifier)
        }
    }

    private var latestAnchorCandidate: Location? = null
    private var anchor: Location? = null
    @Volatile
    var identifier: String? = null
        private set
    private var radius = 0.0
    private var regionClient: TraceletGeofencingClient? = null

    @Synchronized
    fun arm(radius: Double, now: Long = SystemClock.elapsedRealtime()) {
        if (!radius.isFinite() || radius <= 0 || identifier != null) return
        this.radius = radius
        identifier = UUID.randomUUID().toString()
        latestAnchorCandidate?.takeIf { isAnchorCandidate(it, now) }?.let(::setAnchor)
    }

    @Synchronized
    fun observe(location: Location, now: Long = SystemClock.elapsedRealtime()): String? {
        val previous = latestAnchorCandidate
        val canAnchor = isAnchorCandidate(location, now)
        val isCurrent = isUsable(location, MAX_CURRENT_FIX_AGE_MS, now)
        if (canAnchor && (identifier == null || isCurrent) &&
            (previous == null || location.elapsedRealtimeNanos > previous.elapsedRealtimeNanos)
        ) {
            latestAnchorCandidate = Location(location)
        }
        val identifier = identifier ?: return null
        if (!isCurrent || (anchor == null && !canAnchor)) return null

        // An older fix from this recording can prove displacement even when it
        // is too old to place a system region at the start of this interval.
        val reference = anchor ?: previous
        if (reference != null) {
            if (location.elapsedRealtimeNanos <= reference.elapsedRealtimeNanos) return null
            val displacement = location.distanceTo(reference).toDouble() - location.accuracy - reference.accuracy
            if (displacement >= radius) return identifier
        }
        if (anchor == null) setAnchor(Location(location))
        return null
    }

    @Synchronized
    fun disarm(endingSession: Boolean = false) {
        val previous = identifier
        val client = regionClient
        identifier = null
        regionClient = null
        anchor = null
        if (endingSession) latestAnchorCandidate = null
        if (previous != null) {
            systemCallbacks.remove(previous)
            if (client != null) removeRegion(client, previous)
        }
    }

    private fun isUsable(location: Location, maxAge: Long, now: Long): Boolean {
        val elapsed = location.elapsedRealtimeNanos / 1_000_000
        return elapsed > 0 && now - elapsed in 0L..maxAge &&
            location.latitude in -90.0..90.0 && location.longitude in -180.0..180.0 &&
            location.hasAccuracy() && location.accuracy.isFinite() && location.accuracy > 0 &&
            !LocationCompat.isMock(location)
    }

    private fun isAnchorCandidate(location: Location, now: Long): Boolean =
        isUsable(location, MAX_ANCHOR_AGE_MS, now) && location.accuracy <= 100

    private fun setAnchor(location: Location) {
        anchor = location
        val identifier = identifier ?: return
        val fine = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION)
        val background = Build.VERSION.SDK_INT < 29 ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (radius < 100 || !radius.toFloat().isFinite() ||
            fine != PackageManager.PERMISSION_GRANTED || !background || !TraceletServices.isGmsAvailable(context)
        ) {
            TraceletLog.lifecycle("stationary exit: system region unavailable; using recording fixes")
            return
        }
        try {
            val client = TraceletServices.getProvider(context).getGeofencingClient(context)
            if (client is AospGeofencingClient) {
                TraceletLog.lifecycle("stationary exit: system region unavailable; using recording fixes")
                return
            }
            val intent = Intent(context, GeofenceBroadcastReceiver::class.java).setAction(ACTION)
            val pending = PendingIntent.getBroadcast(
                context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
            )
            val geofence = TraceletGeofence(
                identifier, location.latitude, location.longitude,
                radius.toFloat(), REGION_EXPIRATION_MS, EXIT, 0,
            )
            regionClient = client
            systemCallbacks[identifier] = onSystemExit
            client.addGeofences(
                TraceletGeofencingRequest(listOf(geofence), initialTrigger = EXIT),
                pending,
                onSuccess = {
                    // stop() may finish before the asynchronous registration.
                    if (!systemCallbacks.containsKey(identifier)) {
                        removeRegion(client, identifier)
                    } else {
                        TraceletLog.lifecycle("stationary exit: system region registered")
                    }
                },
                onFailure = { error ->
                    systemCallbacks.remove(identifier)
                    TraceletLog.warning("stationary exit: could not register system region", error)
                },
            )
        } catch (error: RuntimeException) {
            systemCallbacks.remove(identifier)
            TraceletLog.warning("stationary exit: could not request system region", error)
        }
    }

    private fun removeRegion(client: TraceletGeofencingClient, identifier: String) {
        try {
            client.removeGeofences(
                listOf(identifier), onSuccess = {},
                onFailure = { error ->
                    TraceletLog.warning("stationary exit: could not remove system region", error)
                },
            )
        } catch (error: RuntimeException) {
            TraceletLog.warning("stationary exit: could not request system region removal", error)
        }
    }
}
