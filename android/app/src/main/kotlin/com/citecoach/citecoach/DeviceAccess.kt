package com.citecoach.citecoach

import android.app.NotificationManager
import android.content.*
import android.graphics.Color
import android.net.Uri
import android.os.*
import android.view.*
import android.widget.*
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

internal fun privateMode(ctx:Context)=ctx.getSharedPreferences("access",0).getBoolean("lock",false)

class DeviceAccess(private val host:FlutterFragmentActivity, messenger:BinaryMessenger){
    private val channel=MethodChannel(messenger,"thinkly/device")
    private val prefs=host.getSharedPreferences("access",0)
    private val auth=BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL
    private var curtain:LinearLayout?=null
    private var waiting=false
    private var incoming:Intent?=null
    private var active=false
    private var request:MethodChannel.Result?=null
    private val prompt=BiometricPrompt(host,ContextCompat.getMainExecutor(host),object:BiometricPrompt.AuthenticationCallback(){
        override fun onAuthenticationError(code:Int,msg:CharSequence){
            waiting=false
            request?.success(false)
            request=null
        }
        override fun onAuthenticationSucceeded(result:BiometricPrompt.AuthenticationResult){
            waiting=false
            if(request!=null){
                val enabled=!privateMode(host)
                prefs.edit().putBoolean("lock",enabled).commit()
                if(enabled){
                    host.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    host.getSystemService(NotificationManager::class.java)!!.cancelAll()
                }else host.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                request?.success(true)
                request=null
            }
            if(active){
                curtain?.let{(it.parent as? ViewGroup)?.removeView(it)}
                curtain=null
                channel.invokeMethod("ready",null)
            }
        }
    })
    private fun unlock(){
        if(waiting||!active)return
        waiting=true
        try{
            prompt.authenticate(BiometricPrompt.PromptInfo.Builder().setTitle("Unlock Thinkly")
              .setSubtitle("Use biometrics or your device screen lock").setAllowedAuthenticators(auth).build())
        }catch(_:Exception){waiting=false;request?.success(false);request=null}
    }
    fun cover(){
        active=false
        if(!privateMode(host)||curtain!=null)return
        val view=LinearLayout(host).apply{
            gravity=Gravity.CENTER
            orientation=LinearLayout.VERTICAL
            setBackgroundColor(Color.rgb(14,47,65))
            isClickable=true
            isFocusableInTouchMode=true
            addView(TextView(host).apply{text="Thinkly is locked";textSize=24f;setTextColor(Color.WHITE)})
            addView(Button(host).apply{text="Unlock";setOnClickListener{unlock()}})
        }
        curtain=view
        host.addContentView(view,ViewGroup.LayoutParams(-1,-1))
        view.requestFocus()
    }
    fun resume(){
        active=true
        if(privateMode(host)&&curtain!=null)unlock() else channel.invokeMethod("ready",null)
    }
    fun receive(intent:Intent){
        if(intent.action!=Intent.ACTION_SEND)return
        incoming=intent
        host.intent=Intent(host,MainActivity::class.java)
        if(active&&curtain==null)channel.invokeMethod("ready",null)
    }
    private fun consume(result:MethodChannel.Result){
        val intent=incoming
        if(intent==null||curtain!=null||!active){result.success(null);return}
        incoming=null
        if(intent.type=="text/plain"){
            result.success(mapOf("text" to intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString().orEmpty().take(50000)))
            return
        }
        val uri=intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        if(uri==null||uri.scheme!="content"||host.packageManager.resolveContentProvider(uri.authority?:"",0)?.packageName==host.packageName){
            result.error("SHARE","Unsupported attachment",null);return
        }
        val resolver=host.contentResolver
        Thread{
            var file:File?=null
            try{
                val ext=when(resolver.getType(uri)?:intent.type){
                    "image/jpeg","image/jpg"->".jpg"
                    "image/png"->".png"
                    "image/webp"->".webp"
                    "application/pdf"->".pdf"
                    else->error("Unsupported attachment")
                }
                val tmp=File.createTempFile("incoming_",ext,host.cacheDir)
                file=tmp
                resolver.openInputStream(uri)!!.use{input->
                    tmp.outputStream().use{out->
                        val buf=ByteArray(32768)
                        var total=0
                        while(true){
                            val n=input.read(buf)
                            if(n<=0)break
                            total+=n
                            require(total<=25*1024*1024)
                            out.write(buf,0,n)
                        }
                    }
                }
                host.runOnUiThread{result.success(mapOf("path" to tmp.absolutePath))}
            }catch(_:Exception){file?.delete();host.runOnUiThread{result.error("SHARE","Cannot open attachment",null)}}
        }.start()
    }
    private fun diagnostics():Map<String,Any>{
        val nm=host.getSystemService(NotificationManager::class.java)!!
        val power=host.getSystemService(PowerManager::class.java)!!
        return mapOf("lock" to privateMode(host),"notifications" to nm.areNotificationsEnabled(),
        "channel" to (Build.VERSION.SDK_INT<26||nm.getNotificationChannel("local_tasks")?.importance!=NotificationManager.IMPORTANCE_NONE),
        "quiet" to (nm.currentInterruptionFilter!=NotificationManager.INTERRUPTION_FILTER_ALL),
        "battery" to power.isPowerSaveMode,
        "restricted" to (Build.VERSION.SDK_INT>=28&&host.getSystemService(android.app.ActivityManager::class.java)!!.isBackgroundRestricted),
        "last" to prefs.getLong("posted",0))
    }
    init {
        receive(host.intent)
        channel.setMethodCallHandler{call,result->
            try{
                when(call.method){
                    "share"->consume(result)
                    "status"->result.success(diagnostics())
                    "toggle"->if(waiting||!active||BiometricManager.from(host).canAuthenticate(auth)!=BiometricManager.BIOMETRIC_SUCCESS)result.success(false)
                        else{request=result;unlock()}
                    else->result.notImplemented()
                }
            }catch(_:Exception){result.error("DEVICE","Device feature unavailable",null)}
        }
    }
}
