package com.citecoach.citecoach

import android.app.*
import android.content.*
import android.os.Build
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

private val sources = mapOf("com.whatsapp" to "WhatsApp","com.microsoft.teams" to "Teams","com.google.android.calendar" to "Google Calendar")
private const val alertId = -160
private val sensitive = Regex("""(?i)\b(otp|code|pin|login|password|bank|card|token|verify|verification|passcode|secret|account|payment|transaction|balance)\b|\d{4}|@|https?://""")
private val action = Regex("""(?i)\b(send|submit|prepare|review|check|finish|call|deliver|share|schedule|update|sent|submitted|reviewed|finished|completed|delivered|shared|updated)\b""")
private fun Context.prefs16()=getSharedPreferences("optIn16",Context.MODE_PRIVATE)
private fun Context.access16():Boolean {
    val component=ComponentName(this,Signals::class.java)
    return if(Build.VERSION.SDK_INT>=27)getSystemService(NotificationManager::class.java)!!.isNotificationListenerAccessGranted(component)
    else Settings.Secure.getString(contentResolver,"enabled_notification_listeners").orEmpty().split(':').any{ComponentName.unflattenFromString(it)==component}
}
private fun Context.items16():List<JSONObject>{
    val prefs=prefs16()
    val enabled=prefs.getStringSet("apps",emptySet()).orEmpty()
    val a=JSONArray(prefs.getString("inbox","[]")?:"[]")
    val now=System.currentTimeMillis()
    return (0 until a.length()).map{a.getJSONObject(it)}.filter{it.getString("app") in enabled && now-it.getLong("at") in 0L..86400000L}
}
private fun Context.save16(rows:List<JSONObject>){
    prefs16().edit().putString("inbox",JSONArray(rows).toString()).apply()
    if(rows.isEmpty())getSystemService(NotificationManager::class.java)?.cancel(alertId)
}
class Signals:NotificationListenerService(){
    override fun onNotificationPosted(sbn:StatusBarNotification){
        val app=sources[sbn.packageName]?:return
        val p=prefs16()
        if(app !in p.getStringSet("apps",emptySet()).orEmpty())return
        val n=sbn.notification
        if(sbn.isOngoing || n.flags and Notification.FLAG_GROUP_SUMMARY != 0 || n.visibility==Notification.VISIBILITY_SECRET)return
        val now=System.currentTimeMillis()
        if(now-sbn.postTime !in 0L..300000L)return
        val msg=try{n.extras.getCharSequence(Notification.EXTRA_TEXT)?.take(321)?.toString()?.trim()}catch(_:Exception){null}?:return
        if(msg.length !in 6..320 || sensitive.containsMatchIn(msg)|| !action.containsMatchIn(msg))return
        val rows=items16()
        if(rows.any{it.getString("text")==msg && it.getString("app")==app})return
        val item=JSONObject().put("id",java.util.UUID.randomUUID().toString()).put("at",now).put("text",msg).put("app",app)
        save16(listOf(item)+rows.take(11))
        if(now-p.getLong("ping",0)<1800000L)return
        val nm=getSystemService(NotificationManager::class.java)?:return
        if(!nm.areNotificationsEnabled())return
        if(Build.VERSION.SDK_INT>=26)nm.createNotificationChannel(NotificationChannel("review16","Task suggestions",NotificationManager.IMPORTANCE_LOW))
        val b=if(Build.VERSION.SDK_INT>=26)Notification.Builder(this,"review16")else Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
        val open=PendingIntent.getActivity(this,16,Intent(this,MainActivity::class.java),PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        try{
            nm.notify(alertId,b.setSmallIcon(R.drawable.notice).setContentTitle("Thinkly · Autopilot").setContentText("Review possible tasks in Home.").setContentIntent(open).setAutoCancel(true).setOnlyAlertOnce(true).build())
            p.edit().putLong("ping",now).apply()
        }catch(_:SecurityException){}
    }
}
fun connectSignals(host:Activity,m:BinaryMessenger){
    MethodChannel(m,"thinkly/signals").setMethodCallHandler{call,r->
        try{
            val p=host.prefs16()
            when(call.method){
                "open" -> host.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                "select" -> p.edit().putStringSet("apps",call.argument<List<String>>("apps").orEmpty().intersect(sources.values.toSet())).apply()
                "remove","state","clear" -> Unit
                else -> {r.notImplemented();return@setMethodCallHandler}
            }
            val granted=host.access16()
            val rows=if(!granted||call.method=="clear")emptyList() else host.items16().filterNot{it.getString("id")==call.argument<String>("id")}
            host.save16(rows)
            r.success(mapOf("allowed" to granted,"apps" to p.getStringSet("apps",emptySet()).orEmpty().toList(),"items" to rows.map{it.toString()}))
        }catch(_:Exception){r.error("access","Notification access unavailable",null)}
    }
}
