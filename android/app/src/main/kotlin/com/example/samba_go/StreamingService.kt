package com.example.samba_go

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Keeps the process alive and unfrozen while the loopback proxy is serving.
 *
 * Section 6.2: since Android 14 the cached-apps freezer freezes a cached
 * process about ten seconds after it becomes cached. Handing a URL to VLC
 * makes this app cached immediately, so without a foreground service the
 * proxy stops before the film has finished buffering.
 *
 * `specialUse` rather than `dataSync`, per ADR 0001: `dataSync` may run at
 * most 6 h per 24 h when targeting 35+, and a cap that cuts a long film is
 * worse than one that cuts a download. The subtype is declared in the
 * manifest, and Google Play wants a Play Console declaration for it --
 * flagged in KNOWN_LIMITATIONS.md.
 *
 * This service runs **no Dart**. It is not a second Flutter engine: the proxy
 * lives in the app's main isolate, which this service exists to keep warm.
 * That is what makes it a 100-line Kotlin file rather than the isolate
 * handshake the transfer service needs.
 *
 * Stopping is Dart's decision, not this service's. The notification's stop
 * button sends [ACTION_STOP_REQUESTED] back through
 * [StreamingServiceBridge], because only Dart knows whether some other
 * playback is still using the proxy.
 */
class StreamingService : Service() {
    companion object {
        const val CHANNEL_ID = "samba_go.streaming"
        const val NOTIFICATION_ID = 2502

        /** Start, or update the notification of a service already running. */
        const val ACTION_START = "com.example.samba_go.streaming.START"

        /** Stop and remove the notification. */
        const val ACTION_STOP = "com.example.samba_go.streaming.STOP"

        /** The notification's stop button was tapped. */
        const val ACTION_STOP_REQUESTED =
            "com.example.samba_go.streaming.STOP_REQUESTED"

        const val EXTRA_CHANNEL_NAME = "channelName"
        const val EXTRA_CHANNEL_DESCRIPTION = "channelDescription"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_STOP_ACTION = "stopAction"

        /** Whether an instance is currently in the foreground. */
        @Volatile
        var isRunning: Boolean = false
            private set
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int,
    ): Int {
        when (intent?.action) {
            ACTION_STOP_REQUESTED -> {
                // Tell Dart and wait: it decides whether the proxy is still
                // needed. Nothing is torn down here.
                StreamingServiceBridge.notifyStopRequested()
                return START_NOT_STICKY
            }
            ACTION_STOP -> {
                stopSelf()
                return START_NOT_STICKY
            }
        }

        val title = intent?.getStringExtra(EXTRA_TITLE) ?: ""
        val body = intent?.getStringExtra(EXTRA_BODY) ?: ""
        val stopLabel = intent?.getStringExtra(EXTRA_STOP_ACTION) ?: "Stop"
        ensureChannel(
            intent?.getStringExtra(EXTRA_CHANNEL_NAME) ?: "Streaming",
            intent?.getStringExtra(EXTRA_CHANNEL_DESCRIPTION) ?: "",
        )

        val notification = build(title, body, stopLabel)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        isRunning = true
        // Not START_STICKY: a proxy restarted without its registry would serve
        // 404s for every URL the player still holds, which looks like a
        // broken file rather than a stopped stream. Dart starts it again.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        isRunning = false
        super.onDestroy()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // The user swiped the app away. Unlike a transfer, a stream has no
        // value without the player it is feeding, and the player is a
        // separate task that survives this -- but the proxy's registry lives
        // in the main isolate, which is going away. Stopping now means the
        // notification does not outlive what it describes.
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    private fun ensureChannel(name: String, description: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        val channel =
            NotificationChannel(
                CHANNEL_ID,
                name,
                // Low: this notification is a status and a stop button, not
                // something to interrupt a film for.
                NotificationManager.IMPORTANCE_LOW,
            )
        channel.description = description
        channel.setShowBadge(false)
        manager.createNotificationChannel(channel)
    }

    private fun build(
        title: String,
        body: String,
        stopLabel: String,
    ): Notification {
        val open =
            PendingIntent.getActivity(
                this,
                0,
                Intent(this, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
                },
                PendingIntent.FLAG_UPDATE_CURRENT or
                    PendingIntent.FLAG_IMMUTABLE,
            )
        val stop =
            PendingIntent.getService(
                this,
                1,
                Intent(this, StreamingService::class.java).apply {
                    action = ACTION_STOP_REQUESTED
                },
                PendingIntent.FLAG_UPDATE_CURRENT or
                    PendingIntent.FLAG_IMMUTABLE,
            )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_transfer_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(open)
            .addAction(0, stopLabel, stop)
            .setOngoing(true)
            .setSilent(true)
            .setForegroundServiceBehavior(
                NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE,
            )
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()
    }
}

/** Carries the stop request from the service to whichever engine is up. */
object StreamingServiceBridge {
    @Volatile
    private var events: StreamingServiceEvents? = null

    fun attach(events: StreamingServiceEvents) {
        this.events = events
    }

    fun detach() {
        events = null
    }

    /**
     * Scope for the one fire-and-forget call this object makes.
     *
     * Pigeon's `@FlutterApi` methods are `suspend` in Kotlin, and this is
     * called from `Service.onStartCommand`, which is not a coroutine. A
     * SupervisorJob so a failed send -- an engine torn down mid-call -- does
     * not cancel the scope for the next one.
     */
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    fun notifyStopRequested() {
        // Null when the Activity's engine is gone, which is possible: the
        // notification outlives it. Dropping the request is right -- the
        // process is about to be reclaimed anyway, and the service stops with
        // it.
        val target = events ?: return
        scope.launch { runCatching { target.onStopRequested() } }
    }
}

/** The Pigeon host API, implemented over [StreamingService]. */
class StreamingServiceController(private val context: Context) :
    StreamingServiceHost {

    override suspend fun start(notification: StreamingNotification): Boolean {
        val intent =
            Intent(context, StreamingService::class.java).apply {
                action = StreamingService.ACTION_START
                putExtra(
                    StreamingService.EXTRA_CHANNEL_NAME,
                    notification.channelName,
                )
                putExtra(
                    StreamingService.EXTRA_CHANNEL_DESCRIPTION,
                    notification.channelDescription,
                )
                putExtra(StreamingService.EXTRA_TITLE, notification.title)
                putExtra(StreamingService.EXTRA_BODY, notification.body)
                putExtra(
                    StreamingService.EXTRA_STOP_ACTION,
                    notification.stopAction,
                )
            }
        return runCatching {
            // startForegroundService, not startService: the service calls
            // startForeground itself within the five seconds the platform
            // allows. A plain startService from a process about to be cached
            // is killed.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
            true
        }.getOrElse { error ->
            // ForegroundServiceStartNotAllowedException (API 31+) when the app
            // is not in the foreground, and SecurityException when the type is
            // refused. Section 6.2 wants this reported, not thrown: the caller
            // falls back to the in-app player, which needs no service because
            // this process stays foreground.
            android.util.Log.w(
                "StreamingService",
                "refused to start: ${error.javaClass.simpleName}",
            )
            false
        }
    }

    override suspend fun update(title: String, body: String) {
        if (!StreamingService.isRunning) return
        val intent =
            Intent(context, StreamingService::class.java).apply {
                action = StreamingService.ACTION_START
                putExtra(StreamingService.EXTRA_TITLE, title)
                putExtra(StreamingService.EXTRA_BODY, body)
            }
        runCatching { context.startService(intent) }
    }

    override suspend fun stop() {
        runCatching {
            context.stopService(Intent(context, StreamingService::class.java))
        }
    }

    override suspend fun isRunning(): Boolean = StreamingService.isRunning
}
