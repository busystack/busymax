package io.busystack.busymax_android_platform

import androidx.core.text.util.LocalePreferences
import com.microsoft.identity.client.exception.MsalClientException
import com.microsoft.identity.client.exception.MsalServiceException
import com.microsoft.identity.client.exception.MsalUiRequiredException
import com.microsoft.identity.client.IAccount
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Test
import sun.misc.Unsafe
import org.mockito.Mockito

internal class BusymaxAndroidPlatformPluginTest {
    @Test
    fun documentLaunchFailureAllowsRetryAndOnlyPermanentDetachCancels() {
        val plugin = BusymaxAndroidPlatformPlugin()
        val replies = mutableListOf<String>()
        val result = object : MethodChannel.Result {
            override fun success(value: Any?) { replies.add("success") }
            override fun error(code: String, message: String?, details: Any?) { replies.add(code) }
            override fun notImplemented() { throw AssertionError("Unexpected method") }
        }
        val open = BusymaxAndroidPlatformPlugin.PendingDocument.Open(result, 1024, false)
        val create = BusymaxAndroidPlatformPlugin.PendingDocument.Create(result, byteArrayOf(1))
        val tree = BusymaxAndroidPlatformPlugin.PendingDocument.Tree(result, "Export", emptyList())
        for (request in listOf(open, create, tree)) {
            replies.clear()
            plugin.launchDocument(request) { throw IllegalStateException("no picker") }
            assertEquals(listOf("android/document-failed"), replies)
            var launched = -1
            plugin.launchDocument(request) { launched = it }
            assertEquals(request.requestCode, launched)
            plugin.onDetachedFromActivityForConfigChanges()
            plugin.launchDocument(open) { error("second launch") }
            assertEquals("android/document-in-progress", replies.last())
            assertEquals(true, plugin.onActivityResult(launched, 0, null))
            assertEquals(false, plugin.onActivityResult(launched, 0, null))
            assertEquals(listOf("android/document-failed", "android/document-in-progress", "success"), replies)
        }
        replies.clear()
        plugin.launchDocument(tree) {}
        plugin.onDetachedFromActivity()
        plugin.onDetachedFromActivity()
        plugin.launchDocument(open) { plugin.onActivityResult(it, 0, null) }
        assertEquals(listOf("android/activity-unavailable", "success"), replies)
    }

    @Test
    fun sharedAuthorizationLeases_overlapAcrossEnginesAndExcludeReplacement() {
        val id = "authorization:shared-fixture"
        val first = EngineOwnedAccountGateRegistry.acquire(id, "foreground", 1, true)
        val second = EngineOwnedAccountGateRegistry.acquire(id, "background", 1, true)
        assertNotNull(first)
        assertNotNull(second)
        assertNull(EngineOwnedAccountGateRegistry.acquire(id, "writer", 1))
        assertEquals(false, EngineOwnedAccountGateRegistry.release(first, "other-engine"))
        EngineOwnedAccountGateRegistry.releaseOwned("foreground")
        assertNull(EngineOwnedAccountGateRegistry.acquire(id, "writer", 1))
        EngineOwnedAccountGateRegistry.releaseOwned("background")
        val writer = EngineOwnedAccountGateRegistry.acquire(id, "writer", 1)
        assertNotNull(writer)
        assertNull(EngineOwnedAccountGateRegistry.acquire(id, "foreground", 1, true))
        val other = EngineOwnedAccountGateRegistry.acquire("authorization:other", "background", 1, true)
        assertNotNull(other)
        EngineOwnedAccountGateRegistry.releaseOwned("background")
        EngineOwnedAccountGateRegistry.releaseOwned("writer")
        assertNotNull(EngineOwnedAccountGateRegistry.acquire(id, "foreground", 1, true))
        EngineOwnedAccountGateRegistry.releaseOwned("foreground")
    }

    @Test
    fun silentRecovery_propagatesForceRefreshIntoPinnedMsalParameters() {
        val account = object : IAccount {
            override fun getId() = "qa-account"
            override fun getAuthority() = "https://login.microsoftonline.com/tenant"
            override fun getIdToken() = "qa-id-token"
            override fun getClaims(): Map<String, Any> = emptyMap()
            override fun getUsername() = "qa@example.test"
            override fun getTenantId() = "tenant"
        }
        val scopes = listOf("User.Read", "Tasks.ReadWrite", "Calendars.ReadWrite.Shared")
        val authority = "https://login.microsoftonline.com/tenant"
        for (refresh in listOf(false, true)) {
            val call = MethodCall("authorizeMicrosoftSilent", mapOf(
                "forceRefresh" to refresh,
                "claims" to "{\"access_token\":{\"example\":{\"essential\":true}}}",
            ))
            val parameters = microsoftSilentParameters(call, scopes, account, authority)
            assertEquals(refresh, parameters.forceRefresh)
            assertEquals(account, parameters.account)
            assertEquals(scopes, parameters.scopes)
            assertEquals(authority, parameters.authority)
            assertNotNull(parameters.claimsRequest)
        }
        val ordinary = microsoftSilentParameters(MethodCall("authorizeMicrosoftSilent", emptyMap<String, Any>()), scopes, account, authority)
        assertEquals(false, ordinary.forceRefresh)
    }

    @Test
    fun scopedCancellation_cannotCancelNewerInteractiveReservation() {
        val plugin = BusymaxAndroidPlatformPlugin()
        val activityField = BusymaxAndroidPlatformPlugin::class.java.getDeclaredField("activity")
        activityField.isAccessible = true
        // This JVM test only needs the production host-presence check. No
        // Activity method/SDK is invoked; device execution is a separate check.
        val unsafeField = Unsafe::class.java.getDeclaredField("theUnsafe")
        unsafeField.isAccessible = true
        val allocator = unsafeField.get(null) as Unsafe
        activityField.set(plugin, allocator.allocateInstance(android.app.Activity::class.java))
        val reserve = BusymaxAndroidPlatformPlugin::class.java.getDeclaredMethod(
            "reserveInteractive", String::class.java, MethodChannel.Result::class.java, String::class.java)
        reserve.isAccessible = true
        class RecordingResult : MethodChannel.Result {
            val errors = mutableListOf<String>()
            override fun success(value: Any?) {}
            override fun error(code: String, message: String?, details: Any?) { errors.add(code) }
            override fun notImplemented() { throw AssertionError("Unexpected method") }
        }
        val old = RecordingResult()
        val fresh = RecordingResult()
        val cancel = RecordingResult()
        assertEquals(true, reserve.invoke(plugin, "microsoft", old, "old"))
        plugin.onMethodCall(MethodCall("cancelInteractiveAuthorization", mapOf("authorizationAttemptId" to "old")), cancel)
        assertEquals(listOf("android/auth-cancelled"), old.errors)
        assertEquals(true, reserve.invoke(plugin, "microsoft", fresh, "fresh"))
        plugin.onMethodCall(MethodCall("cancelInteractiveAuthorization", mapOf("authorizationAttemptId" to "old")), cancel)
        assertEquals(emptyList<String>(), fresh.errors)
        plugin.onMethodCall(MethodCall("cancelInteractiveAuthorization", mapOf("authorizationAttemptId" to "fresh")), cancel)
        assertEquals(listOf("android/auth-cancelled"), fresh.errors)
    }

    @Test
    fun firstWeekday_convertsEveryAndroidxValueToDartNumbering() {
        val values = listOf(
            LocalePreferences.FirstDayOfWeek.MONDAY to 1,
            LocalePreferences.FirstDayOfWeek.TUESDAY to 2,
            LocalePreferences.FirstDayOfWeek.WEDNESDAY to 3,
            LocalePreferences.FirstDayOfWeek.THURSDAY to 4,
            LocalePreferences.FirstDayOfWeek.FRIDAY to 5,
            LocalePreferences.FirstDayOfWeek.SATURDAY to 6,
            LocalePreferences.FirstDayOfWeek.SUNDAY to 7,
        )
        values.forEach { (value, expected) ->
            assertEquals(expected, dartWeekday(value))
        }
        assertEquals(null, dartWeekday(null))
        assertEquals(null, dartWeekday("unexpected"))
    }

    @Test
    fun firstWeekday_readsUnicodeOverrideThroughAndroidx() {
        val original = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("en-US-u-fw-mon"))
            assertEquals(1, androidxFirstWeekday())

            Locale.setDefault(Locale.forLanguageTag("en-US-u-fw-thu"))
            assertEquals(4, androidxFirstWeekday())
        } finally {
            Locale.setDefault(original)
        }
    }

    @Test
    fun systemSettingsReceiver_detachesAndReattachesWithoutDuplicatesOrStaleListener() {
        var registrations = 0
        var unregistrations = 0
        var listenerActive = true
        val lifecycle = SystemSettingsReceiverLifecycle(
            register = { registrations++ },
            unregister = { unregistrations++ },
            clearListener = { listenerActive = false },
        )

        lifecycle.attach()
        lifecycle.attach()
        assertEquals(1, registrations)

        lifecycle.detach()
        lifecycle.detach()
        assertEquals(1, unregistrations)
        assertEquals(false, listenerActive)

        lifecycle.attach()
        assertEquals(2, registrations)
    }

    @Test
    fun activityRecreation_removesListenersBeforeReattachingThem() {
        val additions = mutableListOf<String>()
        val removals = mutableListOf<String>()
        val lifecycle = ActivityListenerLifecycle<String>(
            add = additions::add,
            remove = removals::add,
        )

        lifecycle.attach("first activity")
        lifecycle.detach()
        lifecycle.attach("recreated activity")
        lifecycle.detach()
        lifecycle.detach()

        assertEquals(listOf("first activity", "recreated activity"), additions)
        assertEquals(listOf("first activity", "recreated activity"), removals)
    }

    @Test
    fun unknownMethod_isReportedAsNotImplemented() {
        val plugin = BusymaxAndroidPlatformPlugin()
        val call = MethodCall("unsupported", null)
        val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(call, mockResult)
        Mockito.verify(mockResult).notImplemented()
    }

    @Test
    fun releasingEngineOwnedLeases_unblocksAnotherEngine() {
        val first = EngineOwnedAccountGateRegistry.acquire("account", "engine-1", 1)
        assertNotNull(first)

        EngineOwnedAccountGateRegistry.releaseOwned("engine-1")

        val second = EngineOwnedAccountGateRegistry.acquire("account", "engine-2", 1)
        assertNotNull(second)
        EngineOwnedAccountGateRegistry.releaseOwned("engine-2")
    }

    @Test
    fun microsoftSilentFailures_preserveAuthenticationForTransientErrors() {
        assertEquals(
            "android/auth-interaction-required",
            classifyMicrosoftSilentFailure(MicrosoftAccountMissingException()).code,
        )
        assertEquals(
            "android/auth-interaction-required",
            classifyMicrosoftSilentFailure(
                MsalUiRequiredException(MsalUiRequiredException.NO_TOKENS_FOUND, "No token"),
            ).code,
        )
        assertEquals(
            "android/auth-temporary-failure",
            classifyMicrosoftSilentFailure(
                MsalServiceException(MsalServiceException.SERVICE_NOT_AVAILABLE, "Unavailable", null),
            ).code,
        )
        assertEquals(
            "android/auth-temporary-failure",
            classifyMicrosoftSilentFailure(
                MsalClientException(MsalClientException.DEVICE_NETWORK_NOT_AVAILABLE, "Offline"),
            ).code,
        )
        assertEquals(
            "android/microsoft-not-configured",
            classifyMicrosoftSilentFailure(
                MsalClientException(MsalClientException.REDIRECT_URI_VALIDATION_ERROR, "Bad redirect"),
            ).code,
        )
    }
}
