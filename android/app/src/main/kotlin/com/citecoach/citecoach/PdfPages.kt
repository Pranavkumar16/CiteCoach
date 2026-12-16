package com.citecoach.citecoach

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.max

/** Render one page at a time on a worker. Dart removes the temporary image after OCR. */
internal class PdfPages(context: Context, messenger: BinaryMessenger) {
    private val cache = context.cacheDir
    private val worker = Executors.newSingleThreadExecutor()
    private val ui = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "thinkly/pdf")
    init {
        channel.setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            val index = call.argument<Int>("index")
            if (call.method != "page" || path == null || index == null) {
                result.notImplemented()
            } else {
                worker.execute {
                    try {
                        val file = render(File(path), index)
                        ui.post { result.success(file.path) }
                    } catch (e: Exception) {
                        ui.post { result.error("PDF", "Cannot read this page", null) }
                    }
                }
            }
        }
    }
    private fun render(input: File, index: Int): File {
        ParcelFileDescriptor.open(input, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use { renderer ->
                renderer.openPage(index).use { page ->
                    val scale = 1920.0 / max(page.width, page.height)
                    val bitmap = Bitmap.createBitmap(max(1,(page.width * scale).toInt()),
                        max(1,(page.height * scale).toInt()), Bitmap.Config.ARGB_8888)
                    try {
                        bitmap.eraseColor(Color.WHITE)
                        page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        val file = File.createTempFile("scan_", ".png", cache)
                        try {
                            file.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG,100,it)) }
                            return file
                        } catch (e: Exception) {
                            file.delete()
                            throw e
                        }
                    } finally { bitmap.recycle() }
                }
            }
        }
    }
    fun close() {
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }
}
