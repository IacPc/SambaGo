package com.example.samba_go

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.job.JobParameters
import android.app.job.JobService
import android.content.Context
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.view.FlutterCallbackInformation
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/**
 * Section 6.2's stretch: a user-initiated data transfer job.
 *
 * > SHOULD (stretch, API 34+): migrate to user-initiated data transfer jobs
 * > (`JobInfo.Builder.setUserInitiated(true)`, `RUN_USER_INITIATED_JOBS`,
 * > mandatory notification). This is Android's recommended path for
 * > user-started transfers and is exempt from regular job quotas. There is no
 * > Jetpack wrapper, so it's custom Kotlin.
 *
 * What it buys over the `dataSync` foreground service is one thing: the
 * 6 h / 24 h cap. The app already survives that cap -- `Service.onTimeout`
 * checkpoints the queue and marks items "paused -- open the app to continue"
 * -- but surviving it is not the same as not hitting it, and a user copying a
 * large library should not have to restart it every six hours.
 *
 * **This service hosts its own Flutter engine.** The transfer queue runs in
 * Dart, so a job that is to run transfers has to start an isolate, and unlike
 * [StreamingService] -- which runs no Dart at all and exists only to keep the
 * main isolate warm -- this one does the full handshake: a callback handle
 * from the Dart side, a fresh [FlutterEngine], and the entry point executed
 * in it. That is why this file is the length it is.
 *
 * The engine is **not** shared with `flutter_foreground_task`'s. Two engines
 * on one queue would be two isolates on one database, so the Dart side never
 * starts both: `TransferJobHostAdapter` schedules a job *or* starts the
 * service, never both, and its tests pin that.
 */
@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class TransferJobService : JobService() {

    private var engine: FlutterEngine? = null
    private var events: TransferJobEvents? = null

    /**
     * `onStartJob` runs on the main thread and must return promptly.
     *
     * Returning true means "still working", which is the whole point: the job
     * lives until [jobFinished] or [onStopJob]. The engine is started here
     * rather than in a worker, because `FlutterEngine` must be created on the
     * main thread.
     */
    override fun onStartJob(params: JobParameters): Boolean {
        val handle = params.extras.getLong(EXTRA_CALLBACK_HANDLE, 0L)
        if (handle == 0L) {
            // Nothing to run. Finishing without reschedule: a job with no
            // entry point will never have one, so asking the system to try
            // again would burn the quota exemption on a no-op.
            jobFinished(params, false)
            return false
        }

        val callback = FlutterCallbackInformation.lookupCallbackInformation(handle)
        if (callback == null) {
            jobFinished(params, false)
            return false
        }

        val started = FlutterEngine(applicationContext)
        val loader = FlutterInjector.instance().flutterLoader()
        started.dartExecutor.executeDartCallback(
            DartExecutor.DartCallback(
                applicationContext.assets,
                loader.findAppBundlePath(),
                callback,
            ),
        )
        engine = started
        events = TransferJobEvents(started.dartExecutor.binaryMessenger)
        TransferJobBridge.attach(this, params)

        // The mandatory notification, and `setNotification` is on JobService
        // rather than on JobInfo.Builder -- so it is posted here, by the
        // running job, not attached by whoever scheduled it. A
        // user-initiated job that does not call this is stopped by the
        // platform, which is why it is not in a try/catch: there would be
        // nothing useful to do with the failure.
        setNotification(
            params,
            JOB_ID,
            notification(
                applicationContext,
                params.extras.getString(EXTRA_TITLE) ?: "",
                params.extras.getString(EXTRA_TEXT) ?: "",
                params.extras.getString(EXTRA_ICON) ?: "",
                params.extras.getString(EXTRA_CHANNEL_NAME) ?: "Transfers",
            ),
            JOB_END_NOTIFICATION_POLICY_REMOVE,
        )
        return true
    }

    /**
     * The platform is taking the job away.
     *
     * The same situation as `Service.onTimeout` and iOS's expiring background
     * task: seconds, not minutes. Dart is told so it can checkpoint, and the
     * return value asks for a reschedule -- unlike the two cases above, a
     * stopped job *can* be given back, so there is no reason to refuse it.
     *
     * Dart is told on the main thread, which is where a Pigeon FlutterApi
     * must be called from.
     */
    override fun onStopJob(params: JobParameters): Boolean {
        val api = events
        if (api != null) {
            // Pigeon generates this as a suspend function, and a FlutterApi
            // must be called from the main thread, so: main dispatcher.
            CoroutineScope(Dispatchers.Main).launch { api.onStopJob() }
        }
        // Not destroyed here. The engine needs a moment to run the
        // checkpoint, and the system gives it one; `TransferJobBridge.finish`
        // tears it down when Dart says it is done.
        return true
    }

    /** Ends the job and the engine with it. */
    fun finish(params: JobParameters, needsReschedule: Boolean) {
        jobFinished(params, needsReschedule)
        engine?.destroy()
        engine = null
        events = null
        TransferJobBridge.detach()
    }

    companion object {
        const val JOB_ID = 0x5A3B
        const val EXTRA_CALLBACK_HANDLE = "callbackHandle"
        const val EXTRA_TITLE = "notificationTitle"
        const val EXTRA_TEXT = "notificationText"
        const val EXTRA_ICON = "notificationIcon"
        const val EXTRA_CHANNEL_NAME = "notificationChannelName"
        const val CHANNEL_ID = "samba_go.transfers.job"

        /**
         * The mandatory notification.
         *
         * A user-initiated job must show one for its whole life -- that is the
         * platform's side of the quota exemption, not decoration -- and it is
         * attached to the `JobInfo` rather than posted, so the system owns its
         * lifetime.
         */
        fun notification(
            context: Context,
            title: String,
            text: String,
            iconName: String,
            channelName: String,
        ): Notification {
            val manager =
                context.getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    channelName,
                    // Low: a transfer's progress should not make a sound every
                    // time it ticks.
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
            val icon =
                context.resources.getIdentifier(
                    iconName,
                    "drawable",
                    context.packageName,
                )
            return NotificationCompat.Builder(context, CHANNEL_ID)
                .setContentTitle(title)
                .setContentText(text)
                .setSmallIcon(
                    if (icon != 0) icon else android.R.drawable.stat_sys_download,
                )
                .setOngoing(true)
                .build()
        }
    }
}

/**
 * Lets the running job be reached from the Pigeon channel, and vice versa.
 *
 * The same shape as [StreamingServiceBridge], and for the same reason: the
 * platform constructs the service, so nothing else can hold a reference to it
 * except through a place both sides know about.
 */
object TransferJobBridge {
    private var service: TransferJobService? = null
    private var params: JobParameters? = null

    fun attach(instance: TransferJobService, jobParams: JobParameters) {
        service = instance
        params = jobParams
    }

    fun detach() {
        service = null
        params = null
    }

    /** Whether a job of ours is running right now. */
    fun isRunning(): Boolean = service != null

    /** Ends the running job, if there is one. */
    fun finish(needsReschedule: Boolean) {
        val instance = service
        val jobParams = params
        if (instance != null && jobParams != null) {
            instance.finish(jobParams, needsReschedule)
        }
    }
}
