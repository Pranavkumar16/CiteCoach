package com.citecoach.citecoach

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer

class LocalVoice(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "thinkly/listen")
    private val thread = Executors.newSingleThreadExecutor()
    private val ui = Handler(Looper.getMainLooper())
    @Volatile private var running = false
    @Volatile private var closed = false
    private var permission: MethodChannel.Result? = null
    private var pending = false
    private var model: Model? = null
    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "permission" -> {
                    if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO)==PackageManager.PERMISSION_GRANTED) result.success(true)
                    else if (permission != null) result.success(false)
                    else {
                        permission = result
                        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 7733)
                    }
                }
                "start" -> {
                    if (pending || closed || !activity.hasWindowFocus() || activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO)!=PackageManager.PERMISSION_GRANTED) result.success(false)
                    else {
                        pending = true
                        running = true
                        activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        thread.execute { capture() }
                        result.success(true)
                    }
                }
                "stop" -> { stop(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }
    fun granted(ok:Boolean) { permission?.success(ok); permission = null }
    fun stop() { running=false; activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
    fun close() {
        closed=true
        stop()
        channel.setMethodCallHandler(null)
        thread.execute { model?.close(); model=null }
        thread.shutdown()
    }
    private fun send(name:String, message:String="") {
        ui.post { if (!closed) channel.invokeMethod(name,message) }
    }
    private fun prepare(dir: File, path: String) {
        val files=activity.assets.list(path) ?: error("Missing speech data")
        if(files.isEmpty()){
            activity.assets.open(path).use { src -> dir.outputStream().use { dst -> src.copyTo(dst) } }
        } else {
            dir.mkdirs()
            for(f in files)prepare(File(dir,f),"$path/$f")
        }
    }
    private fun capture(){
        var mic:AudioRecord?=null
        var decoder:Recognizer?=null
        try {
            val root=File(activity.noBackupFilesDir,"voice-en-015")
            val marker=File(root,".complete")
            if(!marker.exists()){prepare(root,"voice-en");marker.createNewFile()}
            if(!running)return
            val engine=model ?: Model(root.absolutePath).also { model=it }
            if(!running)return
            val recognizer=Recognizer(engine,16000f)
            decoder=recognizer
            val mono=AudioFormat.CHANNEL_IN_MONO
            val fmt=AudioFormat.ENCODING_PCM_16BIT
            val recorder=AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION,16000,mono,fmt,maxOf(32000,AudioRecord.getMinBufferSize(16000,mono,fmt)*2))
            mic=recorder
            if(!running)return
            recorder.startRecording()
            check(recorder.recordingState==AudioRecord.RECORDSTATE_RECORDING)
            send("ready")
            val samples=ShortArray(3200)
            var last=""
            while(running){
                val count=recorder.read(samples,0,samples.size)
                check(count>0)
                if(recognizer.acceptWaveForm(samples,count)){
                    send("line",JSONObject(recognizer.result).optString("text"))
                    last=""
                }else{
                    val partial=JSONObject(recognizer.partialResult).optString("partial")
                    if(partial!=last){send("partial",partial);last=partial}
                }
            }
            send("line",JSONObject(recognizer.finalResult).optString("text"))
        }catch(e:Exception){send("failed")}catch(e:LinkageError){send("failed")}
        finally{
            try {mic?.release()} catch(_:Exception){}
            decoder?.close()
            running=false
            ui.post {
                pending=false
                if(!closed){stop(); channel.invokeMethod("done",null)}
            }
        }
    }
}
