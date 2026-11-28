package com.ikolvi.tracelet.sdk.wrapper

import android.content.Context
import com.ikolvi.tracelet.sdk.ConfigManager
import com.ikolvi.tracelet.sdk.model.AndroidConfig
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class StationaryLocationIntervalConfigTest {
    private lateinit var context: Context
    private lateinit var config: ConfigManager

    @Before
    fun setUp() {
        context = RuntimeEnvironment.getApplication()
        config = ConfigManager(context)
        config.reset(null)
    }

    @After
    fun tearDown() {
        config.reset(null)
    }

    @Test
    fun defaultKeepsTheNormalUpdateInterval() {
        assertEquals(0L, config.getStationaryLocationUpdateInterval())
    }

    @Test
    fun explicitIntervalPersistsAcrossPartialUpdates() {
        val typed = AndroidConfig(stationaryLocationUpdateInterval = 10_000)
        assertEquals(typed, AndroidConfig.fromMap(typed.toMap()))
        config.setConfig(mapOf("android" to typed.toMap()))
        config.setConfig(mapOf("android" to mapOf("stationaryLocationUpdateInterval" to null)))
        assertEquals(10_000L, ConfigManager(context).getStationaryLocationUpdateInterval())
        config.setConfig(mapOf("android" to mapOf("stationaryLocationUpdateInterval" to 0)))
        assertEquals(0L, ConfigManager(context).getStationaryLocationUpdateInterval())
    }

    @Test
    fun invalidIntervalsAreRejectedBeforePersisting() {
        val before = config.getConfig()
        assertThrows(IllegalArgumentException::class.java) {
            config.setConfig(mapOf("android" to mapOf("stationaryLocationUpdateInterval" to -1)))
        }
        assertEquals(before, ConfigManager(context).getConfig())
    }
}
