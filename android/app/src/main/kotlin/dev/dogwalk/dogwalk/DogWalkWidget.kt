package dev.dogwalk.dogwalk

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import android.view.View
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

data class WidgetState(val active:Boolean=false,val draft:Boolean=false,
    val elapsed:Long=0,val place:String="",val started:String="",val approximate:Boolean=false,
    val theme:String="system",val unavailable:Boolean=false,
    val id:String="",val token:String="",val steps:Long?=null,val stepsPartial:Boolean=false,val segmentMono:Long=0)

/** This entire component runs in :widget_reader; it never loads the Drift engine. */
object WidgetRenderer {
    fun read(context:Context):WidgetState = try { readDatabase(context) } catch(_:Exception) { WidgetState(unavailable=true) }
    private fun readDatabase(context:Context):WidgetState {
        val path=context.getDatabasePath("dogwalk.sqlite").canonicalFile
        if(!path.exists())return WidgetState()
        return SQLiteDatabase.openDatabase(path.path,null,SQLiteDatabase.OPEN_READONLY or SQLiteDatabase.NO_LOCALIZED_COLLATORS).use { db ->
            if(db.version!=3)return@use WidgetState(unavailable=true)
            val theme=db.rawQuery("SELECT value FROM app_settings WHERE key='theme'",null).use {if(it.moveToFirst())it.getString(0)else "system"}
            db.rawQuery("SELECT status,started_at_utc_ms,accumulated_ms,anchor_mono_ms,checkpoint_wall_ms,boot_count,time_quality,finish_draft,place_name,duration_ms,start_offset_minutes,id,tracking_token,steps,steps_partial FROM walks WHERE deleted_at_ms IS NULL AND (status='active' OR finish_draft=1) ORDER BY CASE WHEN status='active' THEN 0 ELSE 1 END,started_at_utc_ms DESC LIMIT 1",null).use { c ->
                if(!c.moveToFirst())return@use WidgetState(theme=theme)
                val active=c.getString(0)=="active"
                val boot=Settings.Global.getInt(context.contentResolver,Settings.Global.BOOT_COUNT,-1)
                val sameBoot=c.getInt(5)>=0 && c.getInt(5)==boot
                val elapsed=if(!active)c.getLong(9) else c.getLong(2)+if(sameBoot)(SystemClock.elapsedRealtime()-c.getLong(3)).coerceAtLeast(0) else (System.currentTimeMillis()-c.getLong(4)).coerceAtLeast(0)
                val format=SimpleDateFormat("HH:mm",Locale.ROOT).apply {timeZone=TimeZone.getTimeZone("UTC")}
                WidgetState(id=c.getString(11),token=c.getString(12),
                    steps=if(c.isNull(13))null else c.getLong(13),stepsPartial=c.getInt(14)==1,
                    segmentMono=if(sameBoot)c.getLong(3)else 0,
                    active=active,draft=c.getInt(7)==1,elapsed=elapsed,
                    place=c.getString(8),started=format.format(Date(c.getLong(1)+c.getInt(10)*60000L)),
                    approximate=active && (!sameBoot || c.getString(6)!="precise"),theme=theme)
            }
        }
    }
    fun update(context:Context, state:WidgetState=read(context)) {
        val manager=AppWidgetManager.getInstance(context)
        val ids=manager.getAppWidgetIds(ComponentName(context,DogWalkWidget::class.java))
        if(ids.isEmpty())return
        val dark=state.theme=="dark" || state.theme=="system" && context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK==Configuration.UI_MODE_NIGHT_YES
        val primary=android.graphics.Color.parseColor(if(dark)"#F5F5F7"else"#1D1D1F")
        val secondary=android.graphics.Color.parseColor(if(dark)"#A1A1A6"else"#86868B")
        for(id in ids) {
            val compact=manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,320)<280
            val views=RemoteViews(context.packageName,if(compact)R.layout.dogwalk_widget_compact else R.layout.dogwalk_widget)
            views.setInt(R.id.widget_root,"setBackgroundResource",if(dark)R.drawable.widget_background_dark else R.drawable.widget_background_light)
            views.setTextColor(R.id.widget_title,primary);views.setTextColor(R.id.widget_timer,primary)
            views.setTextColor(R.id.widget_details,secondary)
            views.setTextViewText(R.id.widget_title,when {state.unavailable->"Откройте DogWalk";state.active->"Сейчас гуляем";state.draft->"Прогулка на паузе";else->"Готовы гулять?"})
            views.setTextViewText(R.id.widget_details,when {state.unavailable->"Проверим сохранённые данные";state.active->"${state.place} · с ${state.started}"+(if(state.approximate)" · ≈"else "");state.draft->state.place;else->"Немного времени вместе"})
            views.setViewVisibility(R.id.widget_timer,if(state.active || state.draft)View.VISIBLE else View.GONE)
            views.setChronometer(R.id.widget_timer,SystemClock.elapsedRealtime()-state.elapsed,null,state.active)
            views.setProgressBar(R.id.widget_progress,1800,(state.elapsed/1000).coerceIn(0,1800).toInt(),false)
            views.setTextViewText(R.id.widget_goal,"${state.elapsed/60000} мин  ·  20 минимум / 30 норма")
            views.setTextColor(R.id.widget_goal,secondary)
            val snapshot=StepJournal.snapshot(context)
            val stepCount=if(state.active && snapshot.getString("stepWalkId")==state.id && snapshot.getString("stepToken")==state.token && snapshot.containsKey("steps")) maxOf(snapshot.getLong("steps"),state.steps ?: 0) else state.steps
            views.setTextViewText(R.id.widget_steps,if(stepCount==null)"Шаги —" else "$stepCount шагов"+(if(state.stepsPartial || snapshot.getBoolean("stepsPartial"))" · частично"else ""))
            views.setTextColor(R.id.widget_steps,secondary)
            views.setViewVisibility(R.id.widget_steps,if(state.active || state.draft)View.VISIBLE else View.GONE)
            if(compact && state.draft) {
                views.setViewVisibility(R.id.widget_steps,View.GONE)
                views.setViewVisibility(R.id.widget_title,View.GONE)
            }
            views.setViewVisibility(R.id.widget_save,if(state.draft)View.VISIBLE else View.GONE)
            val saveIntent=Intent(context,MainActivity::class.java).putExtra("dogwalk_action","finish").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            views.setOnClickPendingIntent(R.id.widget_save,PendingIntent.getActivity(context,id+20000,saveIntent,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            views.setTextColor(R.id.widget_save,primary)
            val action=when {state.unavailable->"home";state.active->"finish";state.draft->"resume";else->"start"}
            views.setTextViewText(R.id.widget_action,when {state.unavailable->"Открыть";state.active->"Завершить";state.draft->"Продолжить";else->"Начать прогулку"})
            val intent=Intent(context,MainActivity::class.java).putExtra("dogwalk_action",action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val pending=PendingIntent.getActivity(context,id,intent,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            views.setOnClickPendingIntent(R.id.widget_action,pending)
            views.setOnClickPendingIntent(R.id.widget_root,PendingIntent.getActivity(context,id+10000,Intent(context,MainActivity::class.java),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            manager.updateAppWidget(id,views)
        }
    }
}

class DogWalkWidget:AppWidgetProvider() {
    override fun onUpdate(context:Context,manager:AppWidgetManager,ids:IntArray) {val state=WidgetRenderer.read(context);WidgetRenderer.update(context,state);WalkTrackingService.sync(context,state)}
    override fun onAppWidgetOptionsChanged(context:Context,manager:AppWidgetManager,id:Int,options:Bundle) {WidgetRenderer.update(context)}
}
class WidgetBootReceiver:BroadcastReceiver() {
    override fun onReceive(context:Context,intent:Intent) {
        val pending=goAsync();Thread {try {val state=WidgetRenderer.read(context);WidgetRenderer.update(context,state);WalkTrackingService.sync(context,state)}finally{pending.finish()}}.start()
    }
}
class WidgetReaderProvider:ContentProvider() {
    override fun onCreate()=true
    override fun call(method:String,arg:String?,extras:Bundle?):Bundle {
        val ctx=requireNotNull(context)
        if(method=="steps")return StepJournal.snapshot(ctx)
        check(method=="update")
        val state=WidgetRenderer.read(ctx)
        WidgetRenderer.update(ctx,state)
        return Bundle().apply { putBoolean("trackingStarted",WalkTrackingService.sync(ctx,state)) }
    }
    override fun query(uri:Uri,p:Array<out String>?,s:String?,a:Array<out String>?,o:String?):Cursor?=null
    override fun getType(uri:Uri):String?=null
    override fun insert(uri:Uri,values:ContentValues?):Uri?=null
    override fun delete(uri:Uri,where:String?,args:Array<out String>?):Int=0
    override fun update(uri:Uri,values:ContentValues?,where:String?,args:Array<out String>?):Int=0
}
