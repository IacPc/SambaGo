package com.example.samba_go

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * Hands a loopback URL to another app, per section 4.4.2.
 *
 * What this file is careful about:
 *
 *  - **`setDataAndType`, not `setData`.** Players sniff the MIME type, and
 *    several refuse an `http` URL with no type at all.
 *  - **No chooser on the default action.** Section 4.4.2: wrapping it in
 *    `Intent.createChooser` bypasses the user's own default player. The
 *    chooser is a separate action the user asks for.
 *  - **Extras are best-effort and unconditional.** Other apps ignore extras
 *    they do not know, so VLC's, MX Player's and mpv's are all set on every
 *    launch rather than guessing which player will answer.
 *  - **Never an `smb://` URL.** Section 4.4.2 rejects passing credentials to
 *    another app, and this class is given a proxy URL it does not build.
 *
 * Launched with `startActivityForResult` so a position can come back: VLC
 * answers with `org.videolan.vlc.player.result`, MX Player when
 * `return_result` is true. Most players answer with nothing, which is not an
 * error -- [PlaybackLaunch.returnedPosition] says which happened.
 */
class PlayerHandoffImpl(private val context: Context) : PlayerHandoff {

    /** Set by [MainActivity] while it exists; null when it does not. */
    var activityProvider: () -> Activity? = { null }

    /** Starts an intent for result and reports the position it returns. */
    var launcher: ((Intent, (Int?, Boolean) -> Unit) -> Boolean)? = null

    override fun canOpen(mimeType: String): Boolean {
        val intent =
            Intent(Intent.ACTION_VIEW).apply {
                // A plausible loopback URL rather than a real one: this asks
                // the package manager a question about the *type*, and
                // resolution does not fetch anything.
                setDataAndType(Uri.parse("http://127.0.0.1/probe"), mimeType)
            }
        // queryIntentActivities needs the <queries> element in the manifest
        // on Android 11+, which is declared there for exactly this call.
        return context.packageManager
            .queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
            .isNotEmpty()
    }

    override suspend fun openInDefaultPlayer(
        request: PlaybackRequest,
    ): PlaybackLaunch = launch(viewIntent(request))

    override suspend fun openWithChooser(
        request: PlaybackRequest,
    ): PlaybackLaunch = launch(Intent.createChooser(viewIntent(request), null))

    override suspend fun openLocalFile(path: String, mimeType: String): Boolean =
        runCatching { view(path, mimeType) }.getOrDefault(false)

    override suspend fun shareLocalFile(
        path: String,
        mimeType: String,
    ): Boolean =
        runCatching {
            val send =
                Intent(Intent.ACTION_SEND).apply {
                    type = mimeType
                    putExtra(Intent.EXTRA_STREAM, contentUri(path))
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            start(Intent.createChooser(send, null))
        }.getOrDefault(false)

    private fun viewIntent(request: PlaybackRequest): Intent =
        Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(Uri.parse(request.url), request.mimeType)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)

            putExtra("title", request.title)

            request.subtitleUrl?.let { subtitle ->
                val uri = Uri.parse(subtitle)
                // VLC
                putExtra("subtitles_location", subtitle)
                // MX Player takes an array of Uri, and a parallel array of
                // names it shows in the track picker.
                putExtra("subs", arrayOf(uri))
                request.subtitleName?.let {
                    putExtra("subs.name", arrayOf(it))
                    putExtra("subs.filename", arrayOf(it))
                }
                putExtra("subs.enable", arrayOf(uri))
            }

            request.positionMillis?.let { position ->
                // Three spellings of the same idea, one per player. An app
                // that knows none of them starts from the beginning, which is
                // the behaviour without this extra anyway.
                putExtra("position", position)          // VLC, MX, mpv
                putExtra("from_start", false)           // VLC
                putExtra("return_result", true)         // MX Player
            } ?: run {
                putExtra("return_result", true)
                putExtra("from_start", true)
            }
        }

    /**
     * Starts [intent] and suspends until the player comes back.
     *
     * The suspension is the point: the Dart caller awaits the position, and
     * there is nothing to await until the user leaves the player. Cancellable,
     * so a Dart-side cancellation does not leak the continuation.
     */
    private suspend fun launch(intent: Intent): PlaybackLaunch {
        val viaResult = launcher
        if (viaResult == null) {
            // No Activity to launch from -- possible when the notification
            // outlived it. A plain context start works but cannot return a
            // result.
            val opened = runCatching { start(intent) }.getOrDefault(false)
            return PlaybackLaunch(opened = opened, returnedPosition = false)
        }

        return suspendCancellableCoroutine { continuation ->
            val started =
                runCatching {
                    viaResult(intent) { position, returned ->
                        if (continuation.isActive) {
                            continuation.resume(
                                PlaybackLaunch(
                                    opened = true,
                                    returnedPosition = returned,
                                    positionMillis = position?.toLong(),
                                ),
                            )
                        }
                    }
                }.getOrDefault(false)
            if (!started && continuation.isActive) {
                // No activity could handle it. Answered now rather than left
                // hanging, because section 4.4.2 wants the caller to offer the
                // in-app player instead.
                continuation.resume(
                    PlaybackLaunch(opened = false, returnedPosition = false),
                )
            }
        }
    }

    private fun view(path: String, mimeType: String): Boolean {
        val intent =
            Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(contentUri(path), mimeType)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        return start(intent)
    }

    private fun contentUri(path: String): Uri =
        FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            File(path),
        )

    private fun start(intent: Intent): Boolean {
        val activity = activityProvider()
        return try {
            if (activity != null) {
                activity.startActivity(intent)
            } else {
                // NEW_TASK is required when starting from a non-Activity
                // context, and wrong when starting from one.
                context.startActivity(
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            }
            true
        } catch (e: ActivityNotFoundException) {
            // Section 4.4.2: catch this and offer the in-app player.
            false
        }
    }
}
