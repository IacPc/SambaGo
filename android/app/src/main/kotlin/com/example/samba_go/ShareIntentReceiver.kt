package com.example.samba_go

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Reads what the share sheet hands the app, through the sharer's grant.
 *
 * ADR 0032: `receive_sharing_intent` turns a shared file into a filesystem
 * path, which this app has no permission to open, and crashes on one it
 * cannot read. So the files are taken off the intent here, before any plugin
 * sees it, and copied off the main thread when Dart asks.
 */
class ShareIntentReceiver(private val context: Context) : ShareIntentHost {

    private val pending = mutableListOf<Uri>()

    /**
     * Takes the shared files off [intent], keeping them when [keep].
     *
     * Returns whether any were kept. The intent is neutralised either way, so
     * that the plugin, still registered for iOS's sake, finds nothing in it.
     */
    fun capture(intent: Intent, keep: Boolean): Boolean {
        val uris =
            when (intent.action) {
                Intent.ACTION_SEND -> listOfNotNull(single(intent))
                Intent.ACTION_SEND_MULTIPLE -> multiple(intent)
                else -> return false
            }
        intent.action = Intent.ACTION_MAIN
        intent.removeExtra(Intent.EXTRA_STREAM)
        intent.clipData = null
        intent.data = null

        // An intent replayed from Recents names files whose grant is gone.
        val replayed =
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!keep || replayed) return false
        // `content` only, and never our own provider: any app can send this
        // intent, and could otherwise name a private file of ours to have it
        // uploaded.
        val accepted =
            uris.filter {
                it.scheme == ContentResolver.SCHEME_CONTENT &&
                    it.authority?.startsWith(context.packageName) != true
            }
        pending.addAll(accepted)
        return accepted.isNotEmpty()
    }

    override suspend fun take(): List<String> {
        // Called on the main dispatcher, as is capture(), so no lock.
        val uris = pending.toList()
        pending.clear()
        return withContext(Dispatchers.IO) { uris.mapNotNull(::copy) }
    }

    private fun copy(uri: Uri): String? {
        var folder: File? = null
        return try {
            val root = File(context.cacheDir, "shared")
            // Folders emptied by earlier shares; delete() leaves the rest.
            root.listFiles()?.forEach { it.delete() }
            // A folder each, so two files of one name keep that name.
            val own = File(root, java.util.UUID.randomUUID().toString())
            folder = own
            check(own.mkdirs())
            val target = File(own, nameOf(uri))
            context.contentResolver.openInputStream(uri)!!.use { input ->
                target.outputStream().use { input.copyTo(it) }
            }
            target.path
        } catch (e: Exception) {
            // The class only: the message can carry the file's name.
            android.util.Log.w(
                "ShareIntent",
                "could not read a shared file: ${e.javaClass.simpleName}",
            )
            folder?.deleteRecursively()
            null
        }
    }

    /** The provider's name for [uri], never one that leaves its folder. */
    private fun nameOf(uri: Uri): String {
        val shown =
            context.contentResolver
                .query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME),
                    null,
                    null,
                    null,
                )
                ?.use { if (it.moveToFirst()) it.getString(0) else null }
        val name = File(shown ?: uri.lastPathSegment ?: "").name
        return if (name in setOf("", ".", "..")) "shared" else name
    }

    @Suppress("DEPRECATION")
    private fun single(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    @Suppress("DEPRECATION")
    private fun multiple(intent: Intent): List<Uri> =
        (if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableArrayListExtra(
                    Intent.EXTRA_STREAM,
                    Uri::class.java,
                )
            } else {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
            })
            ?.filterNotNull() ?: emptyList()
}
