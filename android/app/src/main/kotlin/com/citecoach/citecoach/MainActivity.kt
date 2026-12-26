package com.citecoach.citecoach

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    private lateinit var llmPlugin: LlmPlugin
    private lateinit var device: DeviceAccess
    private lateinit var alerts: ReminderBridge
    private var store: PlayStore? = null
    private var voice: LocalVoice? = null
    private var pages: PdfPages? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        store = PlayStore(this, flutterEngine.dartExecutor.binaryMessenger)
        llmPlugin = LlmPlugin()
        llmPlugin.register(flutterEngine, this)
        device=DeviceAccess(this,flutterEngine.dartExecutor.binaryMessenger)
        alerts = ReminderBridge(this,flutterEngine.dartExecutor.binaryMessenger)
        voice = LocalVoice(this,flutterEngine.dartExecutor.binaryMessenger)
        pages = PdfPages(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onRequestPermissionsResult(requestCode:Int, permissions:Array<out String>, grantResults:IntArray) {
        if(requestCode==7734){alerts.permissionResult();return}
        if(requestCode==7733) voice?.granted(grantResults.firstOrNull()==android.content.pm.PackageManager.PERMISSION_GRANTED)
        else super.onRequestPermissionsResult(requestCode,permissions,grantResults)
    }
    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if(::device.isInitialized)device.receive(intent)
    }
    override fun onCreate(savedInstanceState: android.os.Bundle?){
        if(privateMode(this))window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
        if(::device.isInitialized)device.cover()
    }
    override fun onStart(){
        super.onStart()
        if(::device.isInitialized)device.cover()
    }
    override fun onResume(){
        super.onResume()
        store?.resume()
        if(::device.isInitialized)device.resume()
        if(::alerts.isInitialized)alerts.retryDue()
    }
    override fun onStop(){if(::device.isInitialized)device.cover();super.onStop()}
    override fun onPause() {
        voice?.stop()
        super.onPause()
    }
    override fun onDestroy() {
        store?.close()
        voice?.close()
        pages?.close()
        if(::llmPlugin.isInitialized) llmPlugin.dispose()
        super.onDestroy()
    }
}
