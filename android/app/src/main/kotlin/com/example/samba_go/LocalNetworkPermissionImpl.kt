package com.example.samba_go

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings

/**
 * Android's `ACCESS_LOCAL_NETWORK`, implemented before the constant exists.
 *
 * Section 6.4 asks for this flow now, gated on SDK and target checks, so that
 * the app is ready when Google Play requires `targetSdk 37`. Three things
 * about it are unusual and deliberate:
 *
 * 1. **The permission name is a literal string.** `Manifest.permission` has no
 *    `ACCESS_LOCAL_NETWORK` in the SDK this builds against, so referencing the
 *    constant would not compile. A string works at every API level:
 *    `checkSelfPermission` on an unknown permission returns DENIED, which is
 *    why every call is behind an SDK gate rather than relying on that.
 *
 * 2. **It reports `NOT_REQUIRED` rather than `GRANTED` when it does not
 *    apply.** The two are different facts and the UI treats them differently:
 *    nothing is shown for `NOT_REQUIRED`, whereas `GRANTED` after a request is
 *    worth confirming. Conflating them would also mean that a future bug in
 *    the gate looked like success.
 *
 * 3. **The gate is on both the device and the target.** Below Android 16 the
 *    permission does not exist. On 16 it is opt-in, so an app targeting 36 is
 *    not subject to it. From 17, an app targeting 37 is. Reading
 *    `targetSdkVersion` from the running package rather than hard-coding it
 *    means the flow switches itself on when `targetSdk` is raised to 37, with
 *    no second change needed here -- which is the whole point of writing it
 *    early.
 */
class LocalNetworkPermissionImpl(
    private val context: Context,
) : LocalNetworkPermission {

    /** Supplies the current Activity; a request needs one. */
    var activityProvider: () -> Activity? = { null }

    /** Asks for the permission and reports the outcome. */
    var requester: ((String, (Boolean, Boolean) -> Unit) -> Boolean)? = null

    /** The callback waiting on the current request, if any. */
    private var pending: ((LocalNetworkAccess) -> Unit)? = null

    override fun status(): LocalNetworkAccess {
        if (!isRequired()) return LocalNetworkAccess.NOT_REQUIRED
        return if (isGranted()) {
            LocalNetworkAccess.GRANTED
        } else {
            // Without an Activity there is no way to tell DENIED from
            // PERMANENTLY_DENIED: `shouldShowRequestPermissionRationale` is an
            // Activity method. DENIED is the safer guess, because it leads to
            // a request rather than to a dead end telling the user to open
            // Settings they may not need.
            val activity = activityProvider()
            if (activity == null) {
                LocalNetworkAccess.DENIED
            } else {
                deniedState(activity, asked = false)
            }
        }
    }

    override fun request(): LocalNetworkAccess {
        if (!isRequired()) return LocalNetworkAccess.NOT_REQUIRED
        if (isGranted()) return LocalNetworkAccess.GRANTED

        val activity = activityProvider() ?: return LocalNetworkAccess.DENIED
        val ask = requester ?: return LocalNetworkAccess.DENIED

        // Pigeon's synchronous signature cannot await the system dialog, so
        // the request is fired and the state as-of-now returned. The Dart side
        // re-reads `status()` when the app resumes, which is the only moment a
        // permission result is observable without a callback-based channel --
        // and a callback channel here would mean a second generated API for
        // one boolean.
        val started = ask(PERMISSION) { _, _ -> }
        return if (started) {
            LocalNetworkAccess.DENIED
        } else {
            deniedState(activity, asked = true)
        }
    }

    override fun openSettings(): Boolean {
        val activity = activityProvider()
        val intent =
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", context.packageName, null),
            ).apply {
                if (activity == null) addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        return try {
            (activity ?: context).startActivity(intent)
            true
        } catch (e: android.content.ActivityNotFoundException) {
            // A device with no Settings activity for this: rare, and a
            // rooted or heavily cut-down build. The UI falls back to telling
            // the user where to go rather than taking them there.
            false
        }
    }

    /** Whether this build and this device are subject to the permission. */
    private fun isRequired(): Boolean {
        // 36 is Android 16, where it is opt-in; 37 is Android 17, where it is
        // enforced for apps targeting 37. Written as integers because the
        // `Build.VERSION_CODES` constants for them do not exist yet either.
        if (Build.VERSION.SDK_INT < ANDROID_17) return false
        return targetSdk() >= ANDROID_17
    }

    private fun targetSdk(): Int =
        try {
            context.packageManager
                .getApplicationInfo(context.packageName, 0)
                .targetSdkVersion
        } catch (e: PackageManager.NameNotFoundException) {
            0
        }

    private fun isGranted(): Boolean =
        context.checkSelfPermission(PERMISSION) ==
            PackageManager.PERMISSION_GRANTED

    /**
     * Whether a denial is still askable.
     *
     * `shouldShowRequestPermissionRationale` is false both before the first
     * ask and after a permanent denial, which is why [asked] exists: only
     * after a request has actually been made does false mean "permanent".
     */
    private fun deniedState(activity: Activity, asked: Boolean): LocalNetworkAccess =
        if (activity.shouldShowRequestPermissionRationale(PERMISSION)) {
            LocalNetworkAccess.DENIED
        } else if (asked) {
            LocalNetworkAccess.PERMANENTLY_DENIED
        } else {
            LocalNetworkAccess.DENIED
        }

    companion object {
        /**
         * The permission string.
         *
         * Not `Manifest.permission.ACCESS_LOCAL_NETWORK`: that constant is not
         * in any released SDK. The value is the one Android documents for the
         * NEARBY_DEVICES group.
         */
        const val PERMISSION = "android.permission.ACCESS_LOCAL_NETWORK"

        /** API 37. `Build.VERSION_CODES` has no name for it yet. */
        const val ANDROID_17 = 37
    }
}
