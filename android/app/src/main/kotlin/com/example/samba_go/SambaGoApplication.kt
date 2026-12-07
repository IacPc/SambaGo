package com.example.samba_go

import android.app.Application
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
    override fun onCreate() {
        super.onCreate()
        ForegroundService.addTaskLifecycleListener(serviceEngineListener)
    }

    private val serviceEngineListener =
        object : FlutterForegroundTaskLifecycleListener {
            override fun onEngineCreate(flutterEngine: FlutterEngine?) {
                val messenger =
                    flutterEngine?.dartExecutor?.binaryMessenger ?: return
                MediaStorePublisher.setUp(
                    messenger,
                    MediaStoreWriter(applicationContext),
                )
            }

            override fun onTaskStart(starter: FlutterForegroundTaskStarter) = Unit

            override fun onTaskRepeatEvent() = Unit

            override fun onTaskDestroy() = Unit

            override fun onEngineWillDestroy() = Unit
        }
}
