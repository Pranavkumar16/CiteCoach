package com.citecoach.citecoach

import android.app.*
import android.os.*
import android.content.*
import android.provider.Settings
import android.net.Uri
import android.content.pm.PackageManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.util.Calendar
import java.text.DateFormat

private const val CHANNEL = "local_tasks"
private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

private class Tasks(val ctx:Context){
    private val store=ctx.getSharedPreferences("thinkly_tasks",Context.MODE_PRIVATE)
    private val alarm=ctx.getSystemService(AlarmManager::class.java)!!
    private val nm=ctx.getSystemService(NotificationManager::class.java)!!
    init {
        if(Build.VERSION.SDK_INT>=26) nm.createNotificationChannel(NotificationChannel(CHANNEL,"Reminders",NotificationManager.IMPORTANCE_HIGH))
    }
    fun allowed()=nm.areNotificationsEnabled() && (Build.VERSION.SDK_INT<26 || nm.getNotificationChannel(CHANNEL)?.importance!=NotificationManager.IMPORTANCE_NONE)
    fun read(id:Int)=store.getString("task$id",null)?.let{JSONObject(it)}
    fun all()=store.all.keys.filter{it.startsWith("task")}.mapNotNull{read(it.drop(4).toInt())}.sortedBy{it.getLong("at")}
    private fun send(id:Int,op:String)=PendingIntent.getBroadcast(ctx,id,Intent(ctx,ReminderReceiver::class.java).setAction(op).putExtra("id",id),FLAGS)
    private fun schedule(t:JSONObject){
        val whenMs=t.getLong("at")
        alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,whenMs,send(t.getInt("id"),"fire"))
    }
    fun save(title:String,at:Long,daily:Boolean,id:Int):Int{
        require(title.isNotBlank() && title.length<=400 && at>System.currentTimeMillis())
        val key=if(id==0)store.getInt("next",1) else id
        val t=JSONObject().put("id",key).put("title",title).put("at",at).put("daily",daily).put("anchor",at).put("sent",false)
        val edit=store.edit().putString("task$key",t.toString())
        if(id==0)edit.putInt("next",key+1)
        check(edit.commit())
        schedule(t)
        nm.cancel(key)
        return key
    }
    private fun update(t:JSONObject){
        check(store.edit().putString("task"+t.getInt("id"),t.toString()).commit())
    }
    private fun next(t:JSONObject){
        val cal=Calendar.getInstance()
        cal.timeInMillis=t.getLong("anchor")
        do {cal.add(Calendar.DATE,1)} while(cal.timeInMillis<=System.currentTimeMillis())
        t.put("at",cal.timeInMillis).put("anchor",cal.timeInMillis).put("sent",false)
        update(t)
        schedule(t)
    }
    fun act(id:Int,op:String){
        val t=read(id)?:return
        if(op=="fire"){
            if(t.getLong("at")>System.currentTimeMillis()+1500L || t.optBoolean("sent"))return
            if(allowed()){
                val detail=PendingIntent.getActivity(ctx,id,Intent(ctx,ReminderDetail::class.java).putExtra("id",id),FLAGS)
                val b=if(Build.VERSION.SDK_INT>=26) Notification.Builder(ctx,CHANNEL) else Notification.Builder(ctx).setPriority(Notification.PRIORITY_HIGH).setDefaults(Notification.DEFAULT_ALL)
                val title=t.getString("title")
                b.setContentTitle("Thinkly reminder").setContentText(title).setStyle(Notification.BigTextStyle().bigText(title))
                  .setSmallIcon(R.drawable.notice).setContentIntent(detail).setCategory(Notification.CATEGORY_REMINDER)
                  .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true)
                  .addAction(R.drawable.notice,"Mark done",send(id,"done"))
                  .addAction(R.drawable.notice,"Snooze 10 min",send(id,"snooze"))
                  .addAction(R.drawable.notice,"View details",detail)
                try{nm.notify(id,b.build())}catch(_:SecurityException){return}
                t.put("sent",true).put("last",t.getLong("at"))
                update(t)
            }
            if(t.getBoolean("daily"))next(t)
            return
        }
        nm.cancel(id)
        if(op=="snooze"){
            t.put("at",System.currentTimeMillis()+600000L).put("sent",false).remove("last")
            update(t)
            schedule(t)
        }else if(op=="done" && t.getBoolean("daily")){
            if(t.has("last")){t.remove("last");update(t)}else next(t)
        }else if(op=="done" || op=="delete"){
            store.edit().remove("task$id").commit()
            alarm.cancel(send(id,"fire"))
        }
    }
    fun restore(){
        for(t in all())if(!t.optBoolean("sent")){
            if(t.getLong("at")<=System.currentTimeMillis())act(t.getInt("id"),"fire") else schedule(t)
        }
    }
}
class ReminderReceiver:BroadcastReceiver(){
    override fun onReceive(context:Context,intent:Intent){
        val tasks=Tasks(context)
        when(intent.action){
            Intent.ACTION_BOOT_COMPLETED,Intent.ACTION_MY_PACKAGE_REPLACED -> tasks.restore()
            else -> tasks.act(intent.getIntExtra("id",0),intent.action?:"")
        }
    }
}
class ReminderDetail:Activity(){
    override fun onCreate(savedInstanceState:Bundle?){
        super.onCreate(savedInstanceState)
        val id=intent.getIntExtra("id",0)
        val tasks=Tasks(this)
        val row=tasks.read(id)
        if(row==null){finish();return}
        val date=DateFormat.getDateTimeInstance().format(java.util.Date(row.optLong("last",row.getLong("at"))))
        AlertDialog.Builder(this).setTitle("Thinkly reminder").setMessage(row.getString("title")+"\n\n"+date)
          .setPositiveButton("Mark done"){_,_-> tasks.act(id,"done")}
          .setNegativeButton("Snooze 10 min"){_,_-> tasks.act(id,"snooze")}
          .setNeutralButton("Close",null).setOnDismissListener{finish()}.show()
    }
}
class ReminderBridge(private val host:Activity,messenger:BinaryMessenger){
    private val tasks=Tasks(host)
    private var permission:MethodChannel.Result?=null
    fun permissionResult(){permission?.success(tasks.allowed());permission=null}
    init{
        MethodChannel(messenger,"thinkly/reminders").setMethodCallHandler{call,result->
          try{
            val id=call.argument<Int>("id")?:0
            when(call.method){
                "permission" -> if(Build.VERSION.SDK_INT>=33 && host.checkSelfPermission("android.permission.POST_NOTIFICATIONS")!=PackageManager.PERMISSION_GRANTED && permission==null){
                    permission=result
                    host.requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"),7734)
                }else result.success(tasks.allowed())
                "settings" -> {
                    val intent=if(Build.VERSION.SDK_INT>=26)Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE,host.packageName) else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+host.packageName))
                    host.startActivity(intent);result.success(null)
                }
                "save" -> {
                    check(tasks.allowed())
                    result.success(tasks.save(call.argument<String>("title")!!,call.argument<Number>("at")!!.toLong(),call.argument<Boolean>("daily")==true,id))
                }
                "list" -> {
                    if(tasks.allowed())tasks.restore()
                    result.success(mapOf("enabled" to tasks.allowed(),"items" to tasks.all().map{it.toString()}))
                }
                "delete","done","snooze" -> { tasks.act(id,call.method);result.success(true) }
                else -> result.notImplemented()
            }
          }catch(e:Exception){result.error("REMINDER","Could not update reminders. Check notification settings.",null)}
        }
    }
}
