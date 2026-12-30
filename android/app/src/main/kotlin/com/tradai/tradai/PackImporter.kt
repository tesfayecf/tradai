package com.tradai.tradai

import android.content.ContentResolver
import android.net.Uri
import android.os.SystemClock
import android.provider.DocumentsContract
import android.system.ErrnoException
import android.system.OsConstants
import java.io.File
import java.io.IOException

/** The picked folder holds no language packs. */
class NoPacksException(message: String) : IOException(message)

/** What an import copied. */
class ImportSummary(val packs: Int, val files: Int, val bytes: Long)

/**
 * Copies language packs from a folder picked with the Storage Access Framework into [packsDir].
 *
 * The picked folder is either a packs folder (its children are pack folders) or a single pack
 * folder; a pack folder is one that directly holds the `.installed` marker. A pack's marker is
 * removed first and copied last, so an interrupted import never leaves a pack marked installed;
 * every file is copied again (an import also repairs a damaged pack), written to disk with fsync
 * and renamed into place.
 *
 * [import] blocks and must not run on the main thread. [onProgress] runs on the calling thread, at
 * most [PROGRESS_INTERVAL_MS] apart, with the bytes and files copied so far.
 */
class PackImporter(
    private val resolver: ContentResolver,
    private val packsDir: File,
    private val onProgress: (bytes: Long, files: Int) -> Unit,
) {
    private class Entry(val id: String, val name: String, val mime: String?, val size: Long?) {
        val isDir: Boolean get() = mime == DocumentsContract.Document.MIME_TYPE_DIR
    }

    private val buffer = ByteArray(BUFFER_BYTES)
    private var bytes = 0L
    private var files = 0
    private var lastProgress = 0L

    /** Copies the packs found in the folder [tree] and returns what was copied. */
    fun import(tree: Uri): ImportSummary {
        val rootId = DocumentsContract.getTreeDocumentId(tree)
        val children = list(tree, rootId)
        val packs = mutableListOf<Pair<String, Entry>>()
        val rejected = mutableListOf<String>()
        if (children.any { it.name == MARKER && !it.isDir }) {
            val name = displayName(tree, rootId)
            if (isPackName(name)) {
                packs += name to Entry(rootId, name, DocumentsContract.Document.MIME_TYPE_DIR, null)
            } else {
                rejected += name
            }
        } else {
            for (child in children.filter { it.isDir }) {
                if (!list(tree, child.id).any { it.name == MARKER && !it.isDir }) continue
                if (isPackName(child.name)) packs += child.name to child else rejected += child.name
            }
        }
        if (packs.isEmpty()) {
            val detail = if (rejected.isEmpty()) "" else " (unusable folder names: ${rejected.joinToString()})"
            throw NoPacksException("No language packs found in this folder$detail")
        }
        for ((packId, folder) in packs) {
            copyPack(tree, folder.id, File(packsDir, packId))
        }
        progress(force = true)
        return ImportSummary(packs.size, files, bytes)
    }

    private fun copyPack(tree: Uri, folderId: String, dest: File) {
        val installed = File(dest, MARKER)
        if (installed.exists() && !installed.delete()) throw IOException("Cannot replace ${dest.path}")
        var marker: Entry? = null
        copyFolder(tree, folderId, dest) { entry -> marker = entry }
        // The marker goes last: until it exists the pack is not installed.
        marker?.let { copyFile(tree, it, File(dest, MARKER)) }
    }

    /** Copies [folderId] into [dest]; hands the top-level marker to [onMarker] instead of copying it. */
    private fun copyFolder(tree: Uri, folderId: String, dest: File, onMarker: ((Entry) -> Unit)? = null) {
        if (!dest.isDirectory && !dest.mkdirs()) throw IOException("Cannot create ${dest.path}")
        for (entry in list(tree, folderId)) {
            if (!isEntryName(entry.name)) throw IOException("Unsafe file name: ${entry.name}")
            val target = File(dest, entry.name)
            when {
                entry.isDir -> copyFolder(tree, entry.id, target)
                onMarker != null && entry.name == MARKER -> onMarker(entry)
                else -> copyFile(tree, entry, target)
            }
        }
    }

    private fun copyFile(tree: Uri, entry: Entry, target: File) {
        val temp = File(target.parentFile, "${target.name}.part")
        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, entry.id)
        val input = resolver.openInputStream(uri) ?: throw IOException("Cannot read ${entry.name}")
        input.use { source ->
            temp.outputStream().use { sink ->
                while (true) {
                    val read = source.read(buffer)
                    if (read < 0) break
                    sink.write(buffer, 0, read)
                    bytes += read
                    progress()
                }
                sink.fd.sync()
            }
        }
        if (!temp.renameTo(target)) throw IOException("Cannot write ${target.path}")
        files++
        progress()
    }

    private fun progress(force: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        if (!force && now - lastProgress < PROGRESS_INTERVAL_MS) return
        lastProgress = now
        onProgress(bytes, files)
    }

    private fun list(tree: Uri, parentId: String): List<Entry> {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId)
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
        )
        val cursor = resolver.query(uri, columns, null, null, null) ?: throw IOException("Cannot list the folder")
        return cursor.use {
            buildList {
                while (it.moveToNext()) {
                    val size = if (it.isNull(3)) null else it.getLong(3)
                    add(Entry(it.getString(0), it.getString(1) ?: "", it.getString(2), size))
                }
            }
        }
    }

    private fun displayName(tree: Uri, documentId: String): String {
        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, documentId)
        val column = arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
        resolver.query(uri, column, null, null, null)?.use {
            if (it.moveToFirst()) return it.getString(0) ?: ""
        }
        return ""
    }

    private fun isPackName(name: String): Boolean = PACK_NAME.matches(name) && !name.contains("..")

    /** A file or sub-folder name that cannot leave the pack folder. */
    private fun isEntryName(name: String): Boolean =
        name.isNotEmpty() && name != "." && name != ".." && !name.contains('/') && !name.contains('\u0000')

    companion object {
        private const val MARKER = ".installed"
        private const val BUFFER_BYTES = 1 shl 20
        private const val PROGRESS_INTERVAL_MS = 200L
        private val PACK_NAME = Regex("^[a-z0-9][a-z0-9._-]*$")

        /** The code Dart turns into a message in the person's language. */
        fun errorCode(error: Throwable): String {
            if (error is NoPacksException) return "IMPORT_NO_PACKS"
            // Streams and sync() wrap the system's error in an IOException.
            val full = generateSequence(error) { it.cause }
                .any { it is ErrnoException && it.errno == OsConstants.ENOSPC }
            return if (full) "IMPORT_NO_SPACE" else "IMPORT_FAILED"
        }
    }
}
