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
        if(op=="brief"){digest();return}
        val t=read(id)?:return
        val tracked=t.has("key")
        if(t.optBoolean("done") && op!="delete")return
        if(op=="fire"){
            if(t.optBoolean("sent"))return
            if(t.getLong("at")>System.currentTimeMillis()){schedule(t);return}
            // Keep blocked reminders due until notification access returns.
            if(!allowed())return
            run {
                val locked=privateMode(ctx)
                val detail=if(locked)PendingIntent.getActivity(ctx,id,Intent(ctx,MainActivity::class.java),FLAGS) else PendingIntent.getActivity(ctx,id,Intent(ctx,ReminderDetail::class.java).putExtra("id",id),FLAGS)
                val b=if(Build.VERSION.SDK_INT>=26) Notification.Builder(ctx,CHANNEL) else Notification.Builder(ctx).setPriority(Notification.PRIORITY_HIGH).setDefaults(Notification.DEFAULT_ALL)
                val title=if(locked)"Unlock Thinkly to view your task" else t.getString("title")
                val due=t.optLong("due")
                val heading=when {
                    !tracked -> "Thinkly reminder"
                    due==0L -> "Still pending?"
                    due>System.currentTimeMillis()+60000 -> "Due tomorrow"
                    due<System.currentTimeMillis()-60000 -> "Overdue · Still pending?"
                    else -> "Due now"
                }
                b.setContentTitle(heading).setContentText(title).setStyle(Notification.BigTextStyle().bigText(title))
                  .setSmallIcon(R.drawable.notice).setContentIntent(detail).setCategory(Notification.CATEGORY_REMINDER)
                  .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true)
                if(!locked)b.addAction(R.drawable.notice,"Mark done",send(id,"done"))
                  .addAction(R.drawable.notice,"Snooze 10 min",send(id,"snooze"))
                  .addAction(R.drawable.notice,"View details",detail)
                try{nm.notify(id,b.build());ctx.getSharedPreferences("access",0).edit().putLong("posted",System.currentTimeMillis()).apply()}catch(_:SecurityException){return}
                t.put("sent",true).put("last",t.getLong("at"))
                update(t)
            }
            if(tracked){
                val now=System.currentTimeMillis()
                val due=t.getLong("due")
                val follow=if(due>now+1500) due else now+(86400000L)
                t.put("at",follow).put("sent",false)
                update(t)
                schedule(t)
            }else if(t.getBoolean("daily"))next(t)
            return
        }
        nm.cancel(id)
        if(tracked && op=="done"){
            t.put("completedAt",System.currentTimeMillis()).put("done",true).put("sent",true)
            update(t)
            alarm.cancel(send(id,"fire"))
            briefing()
        }else if(op=="snooze"){
            t.put("snoozed",true).put("at",System.currentTimeMillis()+600000L).put("sent",false).remove("last")
            update(t)
            schedule(t)
        }else if(op=="done" && t.getBoolean("daily")){
            if(t.has("last")){t.remove("last");update(t)}else next(t)
        }else if(op=="done" || op=="delete"){
            store.edit().remove("task$id").commit()
            alarm.cancel(send(id,"fire"))
            briefing()
        }
    }
    fun setTier(item:JSONObject,pro:Boolean){
        item.put("pro",pro)
        val due=item.getLong("due")
        val now=System.currentTimeMillis()
        if(due>now+86460000L && !item.has("last") && !item.optBoolean("snoozed")){
            item.put("at",if(pro)due-86400000L else due)
            schedule(item)
        }
        update(item)
    }
    fun track(lines:List<Map<String,Any>>,pro:Boolean):Int {
        val existing=all().filter{it.has("key")}
        val keys=existing.map{it.getString("key")}.toMutableSet()
        var count=existing.count{!it.optBoolean("done")}
        var added=0
        for(line in lines){
            val key=line["key"] as String
            if(!keys.add(key)){
                val prior=existing.firstOrNull{it.optString("key")==key}
                if(prior!=null&&!prior.optBoolean("done")&&prior.optInt("agentId")==0&&line.containsKey("agentId")){
                    prior.put("agentId",line["agentId"]).put("partner",line["partner"])
                    update(prior)
                }
                continue
            }
            if(!pro && count>=5) return -1
            val due=(line["due"] as Number).toLong()
            val now=System.currentTimeMillis()
            val id=store.getInt("next",1)
            val at=when{
                due==0L -> now+86400000L
                pro && due-now>86460000L -> due-86400000L
                else -> maxOf(now+5000L,due)
            }
            val item=JSONObject(line).put("createdAt",now).put("id",id).put("at",at).put("daily",false)
              .put("sent",false).put("pro",pro)
            check(store.edit().putInt("next",id+1).putString("task$id",item.toString()).commit())
            schedule(item)
            count++
            added++
        }
        return added
    }
    fun briefing(){
        val items=all().filter{it.has("key") && !it.optBoolean("done")}
        val now=System.currentTimeMillis()
        val next=Calendar.getInstance().apply{
            set(Calendar.HOUR_OF_DAY,8);set(Calendar.MINUTE,0);set(Calendar.SECOND,0)
            if(timeInMillis<=now)add(Calendar.DATE,1)
        }
        val pi=send(0,"brief")
        if(items.isEmpty()){alarm.cancel(pi);nm.cancel(0);return}
        alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,next.timeInMillis,pi)
    }
    fun ping():Boolean{
        if(!allowed())return false
        val b=if(Build.VERSION.SDK_INT>=26) Notification.Builder(ctx,CHANNEL) else Notification.Builder(ctx).setPriority(Notification.PRIORITY_HIGH).setDefaults(Notification.DEFAULT_ALL)
        b.setContentTitle("Thinkly notification check").setContentText("This is a test alert.").setSmallIcon(R.drawable.notice).setAutoCancel(true)
        nm.notify(-10,b.build())
        ctx.getSharedPreferences("access",0).edit().putLong("posted",System.currentTimeMillis()).apply()
        return true
    }
    private fun digest(){
        val items=all().filter{it.has("key") && !it.optBoolean("done")}
        if(items.isNotEmpty() && allowed()){
            val now=System.currentTimeMillis()
            val late=items.count{it.getLong("due") in 1L until now}
            val first=items.minByOrNull{ if(it.getLong("due")==0L) Long.MAX_VALUE else it.getLong("due") }!!
            val msg=if(privateMode(ctx))"Unlock Thinkly to read your briefing" else "${items.size} pending · $late overdue"+if(first.optBoolean("pro"))" · "+first.getString("title") else ""
            val open=PendingIntent.getActivity(ctx,0,Intent(ctx,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),FLAGS)
            val b=if(Build.VERSION.SDK_INT>=26) Notification.Builder(ctx,CHANNEL) else Notification.Builder(ctx)
            b.setSmallIcon(R.drawable.notice).setContentTitle("Thinkly Today").setContentText(msg)
               .setStyle(Notification.BigTextStyle().bigText(msg)).setAutoCancel(true).setContentIntent(open)
               .setVisibility(Notification.VISIBILITY_PRIVATE)
            try{nm.notify(0,b.build())}catch(_:SecurityException){}
        }
        briefing()
    }
    private fun config(id:Int)=store.getString("agent$id",null)?.let{JSONObject(it)}
    fun configs()=store.all.keys.filter{it.startsWith("agent")}.mapNotNull{store.getString(it,null)?.let{v->JSONObject(v)}}
    private fun active(c:JSONObject)=c.optBoolean("enabled") && (store.getBoolean("pro",false)||store.getInt("keep",-1)==c.getInt("id"))
    private fun writeAgent(c:JSONObject){
        store.edit().putString("agent"+c.getInt("id"),c.toString()).apply()
    }
    fun tier(pro:Boolean,keep:Int){
        store.edit().putBoolean("pro",pro).putInt("keep",keep).apply()
        configs().forEach{plan(it)}
    }
    fun removeAgent(id:Int){
        alarm.cancel(send(id,"report"))
        nm.cancel("report",id)
        store.edit().remove("agent$id").apply()
        for(c in configs())if(c.optInt("partner")==id)writeAgent(c.put("partner",0))
        for(t in all())if(t.optInt("agentId")==id||t.optInt("partner")==id){
            if(t.optInt("agentId")==id)t.remove("agentId")
            if(t.optInt("partner")==id)t.remove("partner")
            update(t)
        }
    }
    fun configure(c:JSONObject,pro:Boolean,keep:Int){
        val id=c.getInt("id")
        require(id>0 && (pro||id==keep))
        val old=config(id)
        if(old!=null && c.optBoolean("memory") && old.has("reports"))c.put("reports",old.getJSONArray("reports"))
        store.edit().putBoolean("pro",pro).putInt("keep",keep).apply()
        plan(c)
    }
    private fun plan(c:JSONObject){
        val id=c.getInt("id")
        val pi=send(id,"report")
        alarm.cancel(pi)
        val interval=c.optString("frequency")
        var next=0L
        if(active(c)&&c.optString("mode")!="Assistant" && interval in listOf("Daily","Weekly")){
            val date=Calendar.getInstance()
            date.set(Calendar.HOUR_OF_DAY,c.getInt("hour"))
            date.set(Calendar.MINUTE,c.getInt("minute"))
            date.set(Calendar.SECOND,0)
            date.set(Calendar.MILLISECOND,0)
            while(date.timeInMillis<=System.currentTimeMillis() || (interval=="Weekly" && date.get(Calendar.DAY_OF_WEEK)!=c.getInt("weekday")%7+1))date.add(Calendar.DATE,1)
            next=date.timeInMillis
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,next,pi)
        }
        writeAgent(c.put("next",next))
    }
    fun report(id:Int,manual:Boolean):String{
        val c=config(id)?:return "Agent is unavailable"
        if(!active(c))return "Agent is paused"
        val now=System.currentTimeMillis()
        if(!manual && (c.optLong("next")==0L||c.optLong("next")>now+1000L))return ""
        val rows=all().filter{it.has("key")&&(it.optInt("agentId")==id||it.optInt("partner")==id)}
        val open=rows.filter{!it.optBoolean("done")}.sortedBy{if(it.optLong("due")==0L)Long.MAX_VALUE else it.optLong("due")}
        val late=open.count{it.optLong("due") in 1L until now}
        val days=if(c.optString("frequency")=="Weekly")7 else 1
        val closed=rows.count{it.optLong("completedAt")>=now-days*86400000L}
        val headline="${open.size} open · $late overdue · $closed completed in ${days*24}h"
        val body=buildString{
            append(headline)
            for(t in open.take(8)){
                append("\n• ").append(t.getString("title"))
                if(t.optLong("due")>0)append(" — ").append(DateFormat.getDateTimeInstance(DateFormat.SHORT,DateFormat.SHORT).format(java.util.Date(t.getLong("due"))))
            }
            if(open.size>8)append("\n+ ${open.size-8} more in Today")
        }
        if(c.optBoolean("memory")){
            val history=c.optJSONArray("reports")?:org.json.JSONArray()
            history.put(JSONObject().put("at",now).put("body",body))
            while(history.length()>12)history.remove(0)
            writeAgent(c.put("reports",history))
        }
        if(!manual){
            plan(c)
            if(allowed()){
                val locked=privateMode(ctx)
                val text=if(locked)"Unlock to view your update" else body
                val b=if(Build.VERSION.SDK_INT>=26)Notification.Builder(ctx,CHANNEL)else Notification.Builder(ctx)
                val tap=PendingIntent.getActivity(ctx,id,Intent(ctx,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),FLAGS)
                b.setSmallIcon(R.drawable.notice).setContentTitle(if(locked)"Thinkly report" else c.getString("name")+" · "+c.getString("frequency"))
                  .setContentText(if(locked)text else headline).setStyle(Notification.BigTextStyle().bigText(text))
                  .setContentIntent(tap).setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true)
                try{nm.notify("report",id,b.build())}catch(_:SecurityException){}
            }
        }
        return body
    }
    fun restoreReports(){
        for(c in configs()){
            if(active(c)&&c.optLong("next") in 1L..System.currentTimeMillis())report(c.getInt("id"),false)
            else plan(c)
        }
    }
    fun restore(){
        briefing()
        for(t in all())if(!t.optBoolean("sent")){
            if(t.getLong("at")<=System.currentTimeMillis())act(t.getInt("id"),"fire") else schedule(t)
        }
    }
}
class ReminderReceiver:BroadcastReceiver(){
    override fun onReceive(context:Context,intent:Intent){
        val tasks=Tasks(context)
        when(intent.action){
            Intent.ACTION_BOOT_COMPLETED,Intent.ACTION_MY_PACKAGE_REPLACED,Intent.ACTION_TIME_CHANGED,Intent.ACTION_TIMEZONE_CHANGED -> {tasks.restore();tasks.restoreReports()}
            "report" -> tasks.report(intent.getIntExtra("id",0),false)
            else -> tasks.act(intent.getIntExtra("id",0),intent.action?:"")
        }
    }
}
class ReminderDetail:Activity(){
    override fun onCreate(savedInstanceState:Bundle?){
        super.onCreate(savedInstanceState)
        if(privateMode(this)){finish();return}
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
    fun retryDue(){
        if(!tasks.allowed())return
        val now=System.currentTimeMillis()
        for(task in tasks.all()){
            if(!task.optBoolean("sent") && !task.optBoolean("done") && task.getLong("at")<=now){
                tasks.act(task.getInt("id"),"fire")
            }
        }
    }
    fun permissionResult(){
        permission?.success(tasks.allowed())
        permission=null
        retryDue()
    }
    init{
        MethodChannel(messenger,"thinkly/reminders").setMethodCallHandler{call,result->
          try{
            val id=call.argument<Int>("id")?:0
            when(call.method){
                "ping" -> result.success(tasks.ping())
                "permission" -> if(Build.VERSION.SDK_INT>=33 && host.checkSelfPermission("android.permission.POST_NOTIFICATIONS")!=PackageManager.PERMISSION_GRANTED && permission==null){
                    permission=result
                    host.requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"),7734)
                }else result.success(tasks.allowed())
                "settings" -> {
                    val intent=if(Build.VERSION.SDK_INT>=26)Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE,host.packageName) else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+host.packageName))
                    host.startActivity(intent);result.success(null)
                }
                "configs" -> result.success(tasks.configs().map{it.toString()})
                "configure" -> {
                    tasks.configure(JSONObject(call.argument<String>("json")!!),call.argument<Boolean>("pro")==true,call.argument<Int>("keep")?:0)
                    result.success(true)
                }
                "removeAgent" -> {tasks.removeAgent(id); result.success(true)}
                "report" -> result.success(tasks.report(id,true))
                "calendar" -> {
                    val at=call.argument<Number>("at")!!.toLong()
                    val edit=Intent(Intent.ACTION_INSERT,android.provider.CalendarContract.Events.CONTENT_URI)
                       .putExtra(android.provider.CalendarContract.Events.TITLE,call.argument<String>("title"))
                       .putExtra(android.provider.CalendarContract.EXTRA_EVENT_BEGIN_TIME,at)
                       .putExtra(android.provider.CalendarContract.EXTRA_EVENT_END_TIME,at+1800000L)
                    host.startActivity(edit)
                    result.success(true)
                }
                "track" -> {
                    val count=tasks.track(call.argument<List<Map<String,Any>>>("lines")!!,call.argument<Boolean>("pro")==true)
                    tasks.briefing()
                    result.success(count)
                }
                "tier" -> {
                    tasks.tier(call.argument<Boolean>("pro")==true,call.argument<Int>("keep")?:0)
                    for(item in tasks.all().filter{it.has("key") && !it.optBoolean("done")}){
                        tasks.setTier(item,call.argument<Boolean>("pro")==true)
                    }
                    result.success(true)
                }
                "save" -> {
                    check(tasks.allowed())
                    result.success(tasks.save(call.argument<String>("title")!!,call.argument<Number>("at")!!.toLong(),call.argument<Boolean>("daily")==true,id))
                }
                "list" -> {
                    if(tasks.allowed() && tasks.all().any{!it.optBoolean("sent") && it.getLong("at")<=System.currentTimeMillis()})tasks.restore()
                    result.success(mapOf("enabled" to tasks.allowed(),"items" to tasks.all().map{it.toString()}))
                }
                "delete","done","snooze" -> { tasks.act(id,call.method);result.success(true) }
                else -> result.notImplemented()
            }
          }catch(e:Exception){result.error("REMINDER","Could not update reminders. Check notification settings.",null)}
        }
    }
}
