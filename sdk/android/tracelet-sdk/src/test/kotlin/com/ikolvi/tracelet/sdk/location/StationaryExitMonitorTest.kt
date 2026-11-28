package com.ikolvi.tracelet.sdk.location

import android.content.Context
import android.location.Location
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28])
class StationaryExitMonitorTest {
    private val now = 1_000_000L
    private val monitor = StationaryExitMonitor(ApplicationProvider.getApplicationContext<Context>()) {}

    private fun fix(lat: Double, error: Float = 10f, offset: Long = 0) =
        Location("test").apply {
            latitude = lat
            longitude = 0.0
            accuracy = error
            elapsedRealtimeNanos = (now + offset) * 1_000_000
        }

    @Test
    fun distanceUsesFixedAnchorAndSubtractsBothErrors() {
        monitor.observe(fix(0.0, offset = -90_000), now)
        monitor.arm(1_000.0, now)
        assertNotNull(monitor.identifier)
        assertNull(monitor.observe(fix(0.010, error = 200f), now))
        assertNull(monitor.observe(fix(0.008), now))
        assertEquals(monitor.identifier, monitor.observe(fix(0.012), now))
    }

    @Test
    fun staleAndInaccurateFixesCannotAnchorOrWake() {
        monitor.observe(fix(0.0, offset = -121_000), now)
        monitor.arm(1_000.0, now)
        assertNull(monitor.observe(fix(0.0, error = 110f), now))
        assertNull(monitor.observe(fix(0.02, offset = -5_000), now))
        assertNull(monitor.observe(fix(0.0, offset = -20_000), now))
        assertNull(monitor.observe(fix(0.02), now))
        assertEquals(monitor.identifier, monitor.observe(fix(0.0), now))
    }

    @Test
    fun firstReliableFixAfterLongGapCanWakeBeforeSettingAnchor() {
        val gap = 600_000L
        monitor.observe(fix(0.0, offset = -gap), now - gap)
        monitor.arm(1_000.0, now)

        assertNull(monitor.observe(fix(1.35, error = 110f), now))
        assertNull(monitor.observe(fix(1.35, offset = -16_000), now))
        assertEquals(monitor.identifier, monitor.observe(fix(1.35), now))
    }

    @Test
    fun disarmInvalidatesOldCycleAndStopDropsAnchorCandidate() {
        monitor.arm(0.0, now)
        assertNull(monitor.identifier)
        monitor.observe(fix(0.0, offset = -1_000), now)
        monitor.arm(1_000.0, now)
        val previous = monitor.identifier
        monitor.disarm(endingSession = true)
        monitor.arm(1_000.0, now)
        assertNotEquals(previous, monitor.identifier)
        assertNull(monitor.observe(fix(0.012), now))
    }
}
