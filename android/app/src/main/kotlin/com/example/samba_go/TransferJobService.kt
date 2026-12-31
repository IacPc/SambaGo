package com.example.samba_go

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.job.JobParameters
import android.app.job.JobService
import android.content.Context
import android.content.pm.PackageManager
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

        // The loader is usually already up, because the job is normally
        // scheduled by the running app -- but "usually" is not "always": the
        // platform may start this job in a fresh process with no Activity,
        // and `findAppBundlePath` on an uninitialised loader does not give a
        // usable path. Both calls are no-ops when it is already initialised.
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)

        // A stopped job leaves its engine up to write its checkpoint. By the
        // time the platform starts us again it has had far longer than the
        // seconds that takes.
        engine?.destroy()
        engine = null

        val started = FlutterEngine(applicationContext)

        // **Register before executing.**
        //
        // The plugins are already on: `FlutterEngine(Context)` registers
        // them itself, and a `GeneratedPluginRegistrant.registerWith` here as
        // well only earns twenty "already registered with this
        // FlutterEngine" warnings per job. This app's own Pigeon channels are
        // a different matter -- nothing generates a registrant for those, so
        // the engine has no `MediaStorePublisher` until it is given one, and
        // a download that finishes cannot be published to MediaStore.
        //
        // Ordering matters. The entry point starts running as soon as
        // `executeDartCallback` is called, so anything it may touch has to be
        // on the messenger first.
        SambaGoApplication.registerAppChannels(applicationContext, started)

        // `TransferJobHost` is needed *here* more than in the Activity.
        // `MainActivity` registered it on the Activity's engine and nowhere
        // else, so from this engine every call out of the isolate came back
        // as `channel-error`: `updateNotification`, which is the only way the
        // mandatory notification stays current, and `cancel`, which is how
        // the isolate ends the job once the queue drains. The transfer itself
        // still ran -- so the symptom was a notification frozen on the first
        // item and a finished job that sat holding its quota exemption until
        // the platform took it away.
        //
        // The channel name comes from the extras, not the default: it is
        // Dart's localised string, and a revised notification has to land on
        // the same channel as the one the platform posted.
        //
        // `activityProvider` is left unset on purpose. Without it
        // `isSupported` and `schedule` refuse with `NOT_IN_FOREGROUND`, which
        // is the right answer from a background engine -- a job must never
        // schedule another job.
        TransferJobHost.setUp(
            started.dartExecutor.binaryMessenger,
            TransferJobHostImpl(applicationContext).apply {
                channelName =
                    params.extras.getString(EXTRA_CHANNEL_NAME) ?: "Transfers"
            },
        )

        events = TransferJobEvents(started.dartExecutor.binaryMessenger)
        engine = started
        TransferJobBridge.attach(this, params)

        started.dartExecutor.executeDartCallback(
            DartExecutor.DartCallback(
                applicationContext.assets,
                loader.findAppBundlePath(),
                callback,
            ),
        )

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
     * Required once the job declares a network, and the platform says so in
     * the log every few seconds until it exists.
     *
     * Nothing to do: the transfer queue opens its own connections and handles
     * a network that comes and goes, so a changed network is not this
     * service's business. Overriding it silences a warning that would
     * otherwise bury anything useful in the log.
     */
    override fun onNetworkChanged(params: JobParameters) = Unit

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
            val connectivityLost =
                params.stopReason ==
                    JobParameters.STOP_REASON_CONSTRAINT_CONNECTIVITY
            CoroutineScope(Dispatchers.Main).launch {
                api.onStopJob(connectivityLost)
            }
        }
        // The job is over as far as the platform is concerned. Left attached,
        // `isRunning` would go on saying yes and no new job would be
        // scheduled in its place.
        TransferJobBridge.detach()
        // The engine is not destroyed here: it needs a moment to run the
        // checkpoint. The next `onStartJob` destroys it.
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

        /** Where the manifest declares the notification's small icon. */
        const val ICON_META_DATA =
            "com.example.samba_go.TRANSFER_NOTIFICATION_ICON"

        /**
         * The small icon, from the manifest if it says.
         *
         * The manifest declares `@drawable/ic_transfer_notification` under
         * [ICON_META_DATA], and that is what the foreground service already
         * resolves through `flutter_foreground_task`'s `metaDataName`. Asking
         * the manifest here too makes one source of truth out of what were
         * two that could drift -- and had: the name handed down to the job was
         * `ic_bg_service_small`, which is the *plugin's* own drawable and is
         * not in this APK at all. `getIdentifier` returned 0 for it, so every
         * job notification quietly wore Android's generic download arrow
         * instead of the app's icon. A fallback did its job and hid a defect,
         * which is the same way everything else in this path failed.
         *
         * [iconName] is still honoured when the manifest says nothing, and
         * the platform's own drawable is the last resort: a notification with
         * no icon is not allowed to be the outcome.
         */
        private fun iconFor(context: Context, iconName: String): Int {
            val declared =
                context.packageManager
                    .getApplicationInfo(
                        context.packageName,
                        PackageManager.ApplicationInfoFlags.of(
                            PackageManager.GET_META_DATA.toLong(),
                        ),
                    )
                    .metaData
                    ?.getInt(ICON_META_DATA, 0) ?: 0
            if (declared != 0) return declared

            val named =
                context.resources.getIdentifier(
                    iconName,
                    "drawable",
                    context.packageName,
                )
            return if (named != 0) named else android.R.drawable.stat_sys_download
        }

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
            percent: Int? = null,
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
            val icon = iconFor(context, iconName)
            val builder =
                NotificationCompat.Builder(context, CHANNEL_ID)
                    .setContentTitle(title)
                    .setContentText(text)
                    .setSmallIcon(
                        if (icon != 0) {
                            icon
                        } else {
                            android.R.drawable.stat_sys_download
                        },
                    )
                    .setOngoing(true)
            // The bar. A percentage in the text is not a progress
            // notification: on a device the text read "Downloading 1 file -
            // 42%" with nothing under it, which is not what section 6.2's
            // "progress notification" means and not what the collapsed
            // notification shows. `percent` is null when no size is known
            // yet, and an indeterminate bar is the honest way to say "running,
            // position unknown" rather than drawing a zero.
            if (percent != null) {
                builder.setProgress(100, percent.coerceIn(0, 100), false)
            }
            return builder.build()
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
