package com.citecoach.citecoach

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private lateinit var llmPlugin: LlmPlugin
    private var voice: LocalVoice? = null
    private var pages: PdfPages? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        llmPlugin = LlmPlugin()
        llmPlugin.register(flutterEngine, this)
        voice = LocalVoice(this,flutterEngine.dartExecutor.binaryMessenger)
        pages = PdfPages(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onRequestPermissionsResult(requestCode:Int, permissions:Array<out String>, grantResults:IntArray) {
        if(requestCode==7733) voice?.granted(grantResults.firstOrNull()==android.content.pm.PackageManager.PERMISSION_GRANTED)
        else super.onRequestPermissionsResult(requestCode,permissions,grantResults)
    }
    override fun onPause() {
        voice?.stop()
        super.onPause()
    }
    override fun onDestroy() {
        voice?.close()
        pages?.close()
        llmPlugin.dispose()
        super.onDestroy()
    }
}
