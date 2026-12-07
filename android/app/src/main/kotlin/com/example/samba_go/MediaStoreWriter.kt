package com.example.samba_go

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.io.FileInputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Publishes a finished download into the Downloads collection.
 *
 * Section 4.3 requires downloads to end up where the user can find them,
 * which from API 29 means MediaStore. Section 3.2 forbids pushing file bytes
 * over a platform channel, so the Dart side sends the path of its finished
 * `.part` file and the copy happens here, `FileInputStream` to the
 * `OutputStream` MediaStore hands back.
 *
 * Below API 29 this class reports the legacy public Downloads directory
 * instead and lets Dart rename into it, which needs no content provider and
 * is covered by `WRITE_EXTERNAL_STORAGE` with `maxSdkVersion="28"`.
 */
class MediaStoreWriter(private val context: Context) : MediaStorePublisher {

    override fun usesMediaStore(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q

    override fun legacyDownloadsDirectory(): String? {
        if (usesMediaStore()) return null
        // `getExternalStoragePublicDirectory` is deprecated from API 29, which
        // is exactly the boundary above -- this branch only ever runs on 24
        // to 28, where it is the supported call.
        @Suppress("DEPRECATION")
        val dir = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_DOWNLOADS,
        )
        if (!dir.exists() && !dir.mkdirs()) return null
        return dir.absolutePath
    }

    override fun downloadsContains(
        fileName: String,
        relativeSubdirectory: String?,
    ): Boolean {
        if (!usesMediaStore()) {
            val dir = legacyDownloadsDirectory() ?: return false
            return File(dir, fileName).exists()
        }
        val resolver = context.contentResolver
        // RELATIVE_PATH is stored with a trailing separator, and a query that
        // leaves it out matches a file of the same name in any folder --
        // which would make the app rename a download for a clash that is not
        // one.
        val selection =
            "${MediaStore.Downloads.DISPLAY_NAME} = ? AND " +
                "${MediaStore.Downloads.RELATIVE_PATH} = ?"
        val args = arrayOf(fileName, relativePath(relativeSubdirectory))
        resolver.query(
            collection(),
            arrayOf(MediaStore.Downloads._ID),
            selection,
            args,
            null,
        ).use { cursor ->
            return cursor != null && cursor.count > 0
        }
    }

    override suspend fun publishToDownloads(
        sourcePath: String,
        fileName: String,
        mimeType: String,
        relativeSubdirectory: String?,
    ): PublishResult = withContext(Dispatchers.IO) {
        // Pigeon invokes the suspend function on the main dispatcher, and
        // this copies up to several gigabytes.
        val source = File(sourcePath)
        if (!source.isFile) {
            throw MediaStoreException("The downloaded file is no longer there")
        }
        if (!usesMediaStore()) {
            throw MediaStoreException(
                "MediaStore is not used below API 29",
            )
        }

        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, fileName)
            put(MediaStore.Downloads.MIME_TYPE, mimeType)
            put(MediaStore.Downloads.RELATIVE_PATH, relativePath(relativeSubdirectory))
            put(MediaStore.Downloads.SIZE, source.length())
            // Hides the row from other apps until every byte is there. A
            // media scanner that indexed a half-written video would show the
            // user a broken file and cache its duration as whatever had
            // arrived so far.
            put(MediaStore.Downloads.IS_PENDING, 1)
        }

        val uri: Uri = resolver.insert(collection(), values)
            ?: throw MediaStoreException("Downloads would not accept the file")

        try {
            resolver.openOutputStream(uri, "w").use { out ->
                if (out == null) {
                    throw MediaStoreException("Could not open the file for writing")
                }
                FileInputStream(source).use { input -> input.copyTo(out, BUFFER_BYTES) }
                // Without this the bytes can still be in a buffer when
                // IS_PENDING is cleared, and a reader that opens the file
                // immediately sees a short one.
                out.flush()
            }

            resolver.update(
                uri,
                ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) },
                null,
                null,
            )

            // MediaStore may have renamed the file to avoid a collision it
            // knew about and the caller did not, so the name is read back
            // rather than assumed.
            val published = displayNameOf(uri) ?: fileName
            // Only now, with the row committed: deleting the source earlier
            // would lose the file if the update failed.
            source.delete()
            PublishResult(uri.toString(), published)
        } catch (e: Throwable) {
            // Leave the `.part` file alone -- section 4.3 wants a failed
            // publish to be retryable without re-fetching every byte -- and
            // take the half-written row out, since a pending row is invisible
            // but still occupies the user's storage.
            runCatching { resolver.delete(uri, null, null) }
            throw e
        }
    }

    private fun collection(): Uri =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else {
            MediaStore.Files.getContentUri("external")
        }

    private fun relativePath(subdirectory: String?): String {
        val base = Environment.DIRECTORY_DOWNLOADS
        val sub = subdirectory?.trim('/')?.takeIf { it.isNotEmpty() }
        return if (sub == null) "$base/" else "$base/$sub/"
    }

    private fun displayNameOf(uri: Uri): String? =
        context.contentResolver.query(
            uri,
            arrayOf(MediaStore.Downloads.DISPLAY_NAME),
            null,
            null,
            null,
        ).use { cursor ->
            if (cursor != null && cursor.moveToFirst()) cursor.getString(0) else null
        }

    private companion object {
        /**
         * 1 MiB, rather than `copyTo`'s 8 KiB default.
         *
         * The source is a local file and the sink is a content provider, so
         * each write is a binder-mediated call; 8 KiB chunks make about
         * 130,000 of them per gigabyte.
         */
        const val BUFFER_BYTES = 1024 * 1024
    }
}

/** A failure the Dart side maps onto a `StorageFailure`. */
class MediaStoreException(message: String) : Exception(message)
