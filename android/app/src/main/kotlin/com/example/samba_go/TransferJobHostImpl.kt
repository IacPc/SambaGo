package com.example.samba_go

import android.app.Activity
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.PersistableBundle

/**
 * Schedules section 6.2's user-initiated data transfer job.
 *
 * Every refusal is a value rather than an exception, because every one of
 * them is ordinary: below API 34 there is no such job, the permission may be
 * absent from a build, the app may not be in the foreground, and the
 * scheduler may simply say no. The Dart side falls back to the `dataSync`
 * foreground service in all four cases, so none of them is an error.
 */
class TransferJobHostImpl(private val context: Context) : TransferJobHost {

    /** Set by [MainActivity]; a job must be scheduled from a visible app. */
    var activityProvider: () -> Activity? = { null }

    /** The channel name for the mandatory notification, from Dart's ARB. */
    var channelName: String = "Transfers"

    override fun isSupported(): Boolean = refusalFor() == null

    override fun schedule(request: TransferJobRequest): TransferJobRefusal {
        refusalFor()?.let { return it }

        // Scheduling an id that is already running *stops* the running job to
        // replace it. A second Download tapped during a first one did exactly
        // that. The running job reads the queue from the database, so it
        // finds the new item by itself. A job that is only pending is still
        // replaced: it may be sitting out a backoff, and this is a user
        // asking for it now.
        if (TransferJobBridge.isRunning()) return TransferJobRefusal.NONE

        // The notification's words travel in the job's extras, because the
        // notification itself is posted by the *service* once running --
        // `setNotification` is on JobService, not on JobInfo.Builder -- and
        // the service is constructed by the platform with no other way to be
        // told what to say.
        val extras =
            PersistableBundle().apply {
                putLong(
                    TransferJobService.EXTRA_CALLBACK_HANDLE,
                    request.callbackHandle,
                )
                putString(
                    TransferJobService.EXTRA_TITLE,
                    request.notificationTitle,
                )
                putString(TransferJobService.EXTRA_TEXT, request.notificationText)
                putString(
                    TransferJobService.EXTRA_ICON,
                    request.notificationIconName,
                )
                putString(TransferJobService.EXTRA_CHANNEL_NAME, channelName)
            }

        val builder =
            JobInfo.Builder(
                    TransferJobService.JOB_ID,
                    ComponentName(context, TransferJobService::class.java),
                )
                .setUserInitiated(true)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setExtras(extras)

        // Zero means unknown, and Android wants UNKNOWN rather than 0 --
        // telling it a transfer will move no bytes would be a lie that
        // affects scheduling.
        if (request.estimatedBytes > 0) {
            builder.setEstimatedNetworkBytes(
                request.estimatedBytes,
                JobInfo.NETWORK_BYTES_UNKNOWN.toLong(),
            )
        }

        val scheduler = context.getSystemService(JobScheduler::class.java)
        return try {
            if (scheduler.schedule(builder.build()) == JobScheduler.RESULT_SUCCESS) {
                TransferJobRefusal.NONE
            } else {
                TransferJobRefusal.SCHEDULER_REFUSED
            }
        } catch (e: IllegalStateException) {
            // What the platform throws when the app is not in a state that
            // permits a user-initiated job -- backgrounded, or in a
            // restricted standby bucket. Documented as throwing, so it is
            // caught rather than left to crash a download.
            TransferJobRefusal.NOT_IN_FOREGROUND
        }
    }

    // Running, not merely scheduled. A pending job may be held back by a
    // backoff long after its constraints are met, and answering yes for it
    // meant nothing the user did could start it.
    override fun isRunning(): Boolean = TransferJobBridge.isRunning()

    override fun cancel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        // The running job first, so Dart gets its checkpoint, then the
        // pending one. Cancelling only the scheduler's copy would leave a
        // running engine with nothing to report to.
        TransferJobBridge.finish(false)
        context
            .getSystemService(JobScheduler::class.java)
            .cancel(TransferJobService.JOB_ID)
    }

    override fun updateNotification(title: String, text: String, percent: Long?) {
        // A job's notification is owned by the system, attached to the
        // JobInfo. Updating it means handing the system a new one, which
        // `setNotification` on a running job does not allow -- so this posts
        // to the same channel and id, which is what the platform documents as
        // the way to revise it.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        val manager =
            context.getSystemService(android.app.NotificationManager::class.java)
        manager.notify(
            TransferJobService.JOB_ID,
            TransferJobService.notification(
                context,
                title,
                text,
                DEFAULT_ICON,
                channelName,
                percent?.toInt(),
            ),
        )
    }

    /**
     * Why a job cannot be had here, or null if it can.
     *
     * One place, so [isSupported] and [schedule] cannot disagree -- a
     * `isSupported` that said yes where `schedule` refused would send the
     * Dart side down the job path on every start, and the fallback would do
     * the work while the diagnostics claimed a job was running.
     */
    private fun refusalFor(): TransferJobRefusal? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            return TransferJobRefusal.TOO_OLD
        }
        val held =
            context.checkSelfPermission(PERMISSION) ==
                PackageManager.PERMISSION_GRANTED
        if (!held) return TransferJobRefusal.PERMISSION_MISSING
        if (activityProvider() == null) {
            return TransferJobRefusal.NOT_IN_FOREGROUND
        }
        return null
    }

    private companion object {
        const val PERMISSION = "android.permission.RUN_USER_INITIATED_JOBS"
        /**
         * Only reached if the manifest's meta-data is missing.
         *
         * Was `ic_bg_service_small` -- `flutter_foreground_task`'s drawable,
         * not this app's, and not in this APK. It named a resource that could
         * never resolve, and the fallback to the platform's own icon meant
         * nothing ever said so.
         */
        const val DEFAULT_ICON = "ic_transfer_notification"
    }
}
