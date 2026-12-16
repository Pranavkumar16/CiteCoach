package com.citecoach.citecoach

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private lateinit var llmPlugin: LlmPlugin
    private var pages: PdfPages? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        llmPlugin = LlmPlugin()
        llmPlugin.register(flutterEngine, this)
        pages = PdfPages(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onDestroy() {
        pages?.close()
        llmPlugin.dispose()
        super.onDestroy()
    }
}
