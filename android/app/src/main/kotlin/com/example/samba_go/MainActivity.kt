package com.example.samba_go

import android.app.Activity
import android.content.Intent
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * `FlutterFragmentActivity`, not `FlutterActivity`.
 *
 * Section 4.4.2 asks for the Activity Result API, so that a position VLC or
 * MX Player reports on exit can be read and resumed from.
 * `registerForActivityResult` is declared on `ComponentActivity`, and
 * `FlutterActivity` extends plain `android.app.Activity` -- it simply does not
 * have it. `FlutterFragmentActivity` extends `FragmentActivity`, hence
 * `ComponentActivity`, and is the embedding's own answer for this. The
 * deprecated `startActivityForResult` / `onActivityResult` pair would also
 * work on the plain Activity; this is the one the platform is moving to.
 */
class MainActivity : FlutterFragmentActivity() {

    private val handoff by lazy { PlayerHandoffImpl(applicationContext) }

    private val localNetwork by lazy {
        LocalNetworkPermissionImpl(applicationContext)
    }

    private val transferJob by lazy { TransferJobHostImpl(applicationContext) }

    private val shares by lazy { ShareIntentReceiver(applicationContext) }

    private var shareEvents: ShareIntentEvents? = null

    private val scope = MainScope()

    private lateinit var permissionLauncher: ActivityResultLauncher<String>

    /** The callback waiting for the current launch, if any. */
    private var pendingResult: ((Int?, Boolean) -> Unit)? = null

    private lateinit var playerLauncher: ActivityResultLauncher<Intent>

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        // Registered before the engine is configured, because
        // registerForActivityResult must happen before the Activity is
        // STARTED and configureFlutterEngine can run later than that.
        // Section 6.4's ACCESS_LOCAL_NETWORK. Registered here for the same
        // reason as the player launcher: before the Activity is STARTED.
        permissionLauncher =
            registerForActivityResult(
                ActivityResultContracts.RequestPermission(),
            ) { _ ->
                // The result is deliberately dropped. Dart re-reads status()
                // when the app resumes, which covers both this dialog and a
                // change the user made in Settings -- one path instead of two.
            }

        playerLauncher =
            registerForActivityResult(
                ActivityResultContracts.StartActivityForResult(),
            ) { result ->
                val callback = pendingResult
                pendingResult = null
                callback?.invoke(
                    positionOf(result.data),
                    hasPosition(result.data),
                )
            }
        // Before super.onCreate, which is where the plugins read the intent.
        // A recreated Activity is handed the same share again.
        shares.capture(intent, keep = savedInstanceState == null)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        val shared = shares.capture(intent, keep = true)
        super.onNewIntent(intent)
        if (shared) {
            scope.launch { runCatching { shareEvents?.onShared() } }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // This covers the Activity's engine. The transfer foreground service
        // runs a second engine and is registered separately, from
        // SambaGoApplication, because the platform can start that service
        // without this Activity ever existing.
        MediaStorePublisher.setUp(messenger, MediaStoreWriter(applicationContext))

        handoff.activityProvider = { this as Activity }
        handoff.launcher = { intent, onResult ->
            // One launch at a time: the previous callback is answered with
            // nothing rather than dropped, so no Dart future is left hanging.
            pendingResult?.invoke(null, false)
            pendingResult = onResult
            try {
                playerLauncher.launch(intent)
                true
            } catch (e: android.content.ActivityNotFoundException) {
                pendingResult = null
                false
            }
        }
        PlayerHandoff.setUp(messenger, handoff)

        ShareIntentHost.setUp(messenger, shares)
        shareEvents = ShareIntentEvents(messenger)

        localNetwork.activityProvider = { this as Activity }
        localNetwork.requester = { permission, _ ->
            try {
                permissionLauncher.launch(permission)
                true
            } catch (e: IllegalStateException) {
                false
            }
        }
        LocalNetworkPermission.setUp(messenger, localNetwork)

        // Section 6.2's user-initiated data transfer job. The activity
        // provider is what makes `isSupported` honest: Android only lets such
        // a job be scheduled from a visible app, so with no Activity the
        // answer is no, and the Dart side takes the foreground service
        // instead of scheduling a job that would be refused.
        transferJob.activityProvider = { this as Activity }
        TransferJobHost.setUp(messenger, transferJob)

        StreamingServiceHost.setUp(
            messenger,
            StreamingServiceController(applicationContext),
        )
        StreamingServiceBridge.attach(StreamingServiceEvents(messenger))
    }

    override fun onDestroy() {
        StreamingServiceBridge.detach()
        shareEvents = null
        scope.cancel()
        handoff.activityProvider = { null }
        handoff.launcher = null
        localNetwork.activityProvider = { null }
        localNetwork.requester = null
        transferJob.activityProvider = { null }
        super.onDestroy()
    }

    /**
     * The position a player reported, in milliseconds.
     *
     * VLC answers `org.videolan.vlc.player.result` with `extra_position`; MX
     * Player answers with `position` when it was asked with `return_result`.
     * Read defensively: these are another app's extras, documented loosely
     * and changed without notice, so a wrong type must not crash playback.
     */
    private fun positionOf(data: Intent?): Int? {
        if (data == null) return null
        for (key in POSITION_KEYS) {
            if (!data.hasExtra(key)) continue
            val value =
                when (val raw = data.extras?.get(key)) {
                    is Int -> raw
                    is Long -> raw.toInt()
                    is Double -> raw.toInt()
                    is Float -> raw.toInt()
                    else -> null
                }
            if (value != null && value >= 0) return value
        }
        return null
    }

    private fun hasPosition(data: Intent?): Boolean =
        data != null && POSITION_KEYS.any { data.hasExtra(it) }

    private companion object {
        val POSITION_KEYS = listOf("extra_position", "position")
    }
}
