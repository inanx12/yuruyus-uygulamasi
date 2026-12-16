package io.github.inanx12.patika

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.documentfile.provider.DocumentFile

/**
 * Yedek dosyaları için sistem dosya seçicisi (Storage Access Framework).
 * Hiçbir depolama izni gerekmez: kullanıcı nereyi seçerse (İndirilenler,
 * Google Drive, USB...) yalnızca oraya erişiriz.
 */
object BackupFiles {
    const val REQ_SAVE = 4801
    const val REQ_OPEN = 4802
    const val REQ_FOLDER = 4803

    fun saveIntent(name: String): Intent =
        Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/json")
            .putExtra(Intent.EXTRA_TITLE, name)

    fun openIntent(): Intent =
        Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            // Bazı sağlayıcılar .json'u farklı türle bildiriyor; içeriği biz doğrularız.
            .setType("*/*")

    fun folderIntent(): Intent =
        Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
        )

    fun write(ctx: Context, uri: Uri, bytes: ByteArray) {
        ctx.contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
    }

    fun read(ctx: Context, uri: Uri): ByteArray {
        val size = try {
            ctx.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: -1
        } catch (_: Exception) {
            -1L
        }
        require(size < 200L * 1024 * 1024) { "Dosya çok büyük" }
        return ctx.contentResolver.openInputStream(uri)!!.use { it.readBytes() }
    }

    /** Seçilen klasörü kalıcı olarak hatırlar ve görünen adını döner. */
    fun keepFolder(activity: Activity, uri: Uri): Map<String, String> {
        activity.contentResolver.takePersistableUriPermission(
            uri,
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
        )
        val name = DocumentFile.fromTreeUri(activity, uri)?.name ?: "Seçilen klasör"
        return mapOf("uri" to uri.toString(), "name" to name)
    }

    /** Klasördeki [name] dosyasını oluşturur ya da üzerine yazar. */
    fun writeToFolder(ctx: Context, treeUri: String, name: String, bytes: ByteArray) {
        val dir = DocumentFile.fromTreeUri(ctx, Uri.parse(treeUri))
            ?: error("Klasör açılamadı")
        require(dir.canWrite()) { "Klasöre yazma izni yok" }
        val file = dir.findFile(name) ?: dir.createFile("application/json", name)
            ?: error("Dosya oluşturulamadı")
        write(ctx, file.uri, bytes)
    }

    fun releaseFolder(ctx: Context, treeUri: String) {
        try {
            ctx.contentResolver.releasePersistableUriPermission(
                Uri.parse(treeUri),
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: Exception) {
        }
    }
}
