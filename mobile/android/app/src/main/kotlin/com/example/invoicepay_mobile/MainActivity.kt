package com.example.invoicepay_mobile

import android.content.ContentValues
import android.os.Build
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

/**
 * Enregistre un PDF dans « Téléchargements ». À partir d'Android 10, une
 * application peut y créer ses fichiers sans permission de stockage.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "invoicepay/files")
            .setMethodCallHandler { call, result ->
                val name = call.argument<String>("name")
                val bytes = call.argument<ByteArray>("bytes")
                when {
                    call.method != "savePdf" -> result.notImplemented()
                    name == null || bytes == null -> result.error("invalid", null, null)
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ->
                        result.error("old_android", null, null)
                    else -> try {
                        savePdf(name, bytes)
                        result.success(null)
                    } catch (e: IOException) {
                        result.error("write", null, null)
                    }
                }
            }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun savePdf(name: String, bytes: ByteArray) {
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, "application/pdf")
            put(MediaStore.Downloads.IS_PENDING, 1) // caché tant qu'il est incomplet
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException()
        try {
            val out = contentResolver.openOutputStream(uri) ?: throw IOException()
            out.use { it.write(bytes) }
        } catch (e: IOException) {
            contentResolver.delete(uri, null, null) // pas de fichier vide
            throw e
        }
        values.clear()
        values.put(MediaStore.Downloads.IS_PENDING, 0)
        contentResolver.update(uri, values, null, null)
    }
}
