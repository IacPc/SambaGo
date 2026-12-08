package com.example.samba_go

import android.app.Application
import android.content.Context
import com.pravera.flutter_foreground_task.FlutterForegroundTaskLifecycleListener
import com.pravera.flutter_foreground_task.FlutterForegroundTaskStarter
import com.pravera.flutter_foreground_task.service.ForegroundService
import io.flutter.embedding.engine.FlutterEngine

/**
 * Registers the app's own platform channels on every Flutter engine.
 *
 * The transfer foreground service runs a *second* engine (section 3.3), and
 * the embedding only auto-registers real plugins on it. `MediaStorePublisher`
 * is a Pigeon API belonging to this app rather than a plugin, so without this
 * a download finishing inside the service would have nowhere to publish to --
 * which is the common case, since the service exists precisely for when the
 * app is not in the foreground.
 *
 * Registered from `Application.onCreate` rather than from the Activity: the
 * platform can start the service in a fresh process without the Activity ever
 * running, and the listener has to already be in place when the engine is
 * built.
 */
class SambaGoApplication : Application() {
    companion object {
        /**
         * Puts this app's own Pigeon channels on [engine].
         *
         * Shared because there are two background engines, not one -- the
         * transfer foreground service's and [TransferJobService]'s -- and
         * when only one of them was set up, the other looked perfectly
         * healthy: on a real device the job started, showed its notification
         * and sat there for minutes without opening a single SMB connection,
         * because its isolate had no plugins and so could not resolve the
         * database it runs the queue from. Registering from one function is
         * what stops the two engines drifting apart again.
         */
        fun registerAppChannels(context: Context, engine: FlutterEngine) {
            val messenger = engine.dartExecutor.binaryMessenger
            MediaStorePublisher.setUp(messenger, MediaStoreWriter(context))
            // The streaming service is not started from a background engine
            // -- the proxy is in the Activity's isolate -- but these engines
            // can outlive the Activity, and a stop request has to reach
            // *some* engine. Registering the host API costs nothing and means
            // `isRunning` answers truthfully from either side.
            StreamingServiceHost.setUp(
                messenger,
                StreamingServiceController(context),
            )
        }
    }

    override fun onCreate() {
        super.onCreate()
        ForegroundService.addTaskLifecycleListener(serviceEngineListener)
    }

    private val serviceEngineListener =
        object : FlutterForegroundTaskLifecycleListener {
            override fun onEngineCreate(flutterEngine: FlutterEngine?) {
                flutterEngine ?: return
                registerAppChannels(applicationContext, flutterEngine)
            }

            override fun onTaskStart(starter: FlutterForegroundTaskStarter) = Unit

            override fun onTaskRepeatEvent() = Unit

            override fun onTaskDestroy() = Unit

            override fun onEngineWillDestroy() = Unit
        }
}
