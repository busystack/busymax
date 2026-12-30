package io.busystack.busymax_android_platform

import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test

class DeviceCalendarPolicyTest {
    private class Reply : MethodChannel.Result {
        val values = mutableListOf<Any?>()
        override fun success(value: Any?) { values.add(value) }
        override fun error(code: String, message: String?, details: Any?) { values.add(code) }
        override fun notImplemented() { values.add("unsupported") }
    }

    @Test fun headlessPermissionAndRetiredChannelsAreUnavailable() {
        val plugin = BusymaxAndroidPlatformPlugin()
        val reply = Reply()
        plugin.onMethodCall(MethodCall("requestCalendarPermission", mapOf("write" to true)), reply)
        assertEquals(listOf("calendar/no-activity"), reply.values)
        for (method in listOf("authorizeGoogleInteractive", "authorizeGoogleSilent",
            "clearRejectedGoogleToken", "googleAuthorizationAvailable")) {
            val retired = Reply()
            plugin.onMethodCall(MethodCall(method, null), retired)
            assertEquals(listOf("unsupported"), retired.values)
        }
    }

    @Test fun denialInterruptionAndRevocationCannotGrantAnotherPermission() {
        val plugin = BusymaxAndroidPlatformPlugin()
        val reply = Reply()
        val read = android.Manifest.permission.READ_CALENDAR
        val write = android.Manifest.permission.WRITE_CALENDAR
        plugin.launchPermission(1, read, reply) {}
        plugin.onDetachedFromActivityForConfigChanges()
        assertFalse(plugin.onRequestPermissionsResult(2, arrayOf(read), intArrayOf(0)))
        assertTrue(plugin.onRequestPermissionsResult(1, arrayOf(write), intArrayOf(0)))
        plugin.launchPermission(2, write, reply) { error("activity disappeared") }
        plugin.launchPermission(3, read, reply) {}
        plugin.onDetachedFromActivity()
        assertFalse(plugin.onRequestPermissionsResult(3, arrayOf(read), intArrayOf(0)))
        plugin.launchPermission(4, read, reply) {}
        assertTrue(plugin.onRequestPermissionsResult(4, arrayOf(read), intArrayOf(0)))
        plugin.launchPermission(5, write, reply) {}
        assertTrue(plugin.onRequestPermissionsResult(5, emptyArray(), intArrayOf()))
        assertEquals(listOf(false, false, false, true, false), reply.values)
    }

    @Test fun calendarPrivilegesAndDisabledAdapters() {
        assertFalse(DeviceCalendarPolicy.writable(200, true, false))
        assertFalse(DeviceCalendarPolicy.writable(700, false, false))
        assertTrue(DeviceCalendarPolicy.writable(700, false, true))
        assertTrue(DeviceCalendarPolicy.writable(500, true, false))
    }

    @Test fun exclusiveUtcDaysAndElapsedDurations() {
        assertEquals("P2D", DeviceCalendarPolicy.duration(0, 172800000, true))
        assertEquals("PT3600S", DeviceCalendarPolicy.duration(1, 3600001, false))
        assertThrows(IllegalArgumentException::class.java) { DeviceCalendarPolicy.duration(1, 86400000, true) }
        assertThrows(IllegalArgumentException::class.java) { DeviceCalendarPolicy.duration(1, 0, false) }
    }

    @Test fun singleExceptionNeedsASeriesThatTheProviderCanReexpand() {
        assertFalse(DeviceCalendarPolicy.supportsException(null, "series"))
        assertFalse(DeviceCalendarPolicy.supportsException("FREQ=DAILY", null))
        assertFalse(DeviceCalendarPolicy.supportsException("FREQ=DAILY", ""))
        assertTrue(DeviceCalendarPolicy.supportsException("FREQ=DAILY", "series"))
    }
}
