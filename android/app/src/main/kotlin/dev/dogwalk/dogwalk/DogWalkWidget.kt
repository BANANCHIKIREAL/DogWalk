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
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import android.graphics.Color
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

data class WidgetState(val active:Boolean=false,val draft:Boolean=false,
    val elapsed:Long=0,val place:String="",val started:String="",val approximate:Boolean=false,
    val theme:String="system",val unavailable:Boolean=false,
    val id:String="",val token:String="",val steps:Long?=null,val stepsPartial:Boolean=false,val segmentMono:Long=0,
    val recordRoute:Boolean=false,val minimumMinutes:Int=20)

/** This entire component runs in :widget_reader; it never loads the Drift engine. */
object WidgetRenderer {
    fun read(context:Context):WidgetState = try { readDatabase(context) } catch(_:Exception) { WidgetState(unavailable=true) }
    private fun readDatabase(context:Context):WidgetState {
        val path=context.getDatabasePath("dogwalk.sqlite").canonicalFile
        if(!path.exists())return WidgetState()
        return SQLiteDatabase.openDatabase(path.path,null,SQLiteDatabase.OPEN_READONLY or SQLiteDatabase.NO_LOCALIZED_COLLATORS).use { db ->
            if(db.version!=4)return@use WidgetState(unavailable=true)
            val theme=db.rawQuery("SELECT value FROM app_settings WHERE key='theme'",null).use {if(it.moveToFirst())it.getString(0)else "system"}
            db.rawQuery("""
                SELECT status,started_at_utc_ms,accumulated_ms,anchor_mono_ms,checkpoint_wall_ms,boot_count,
                    time_quality,finish_draft,place_name,duration_ms,start_offset_minutes,id,tracking_token,
                    steps,steps_partial,record_route,
                    CASE WHEN walk_type='morning' AND strftime('%w',local_start_date) IN ('1','2','3','4','5','6')
                        THEN 15 ELSE 20 END
                FROM walks WHERE deleted_at_ms IS NULL AND (status='active' OR finish_draft=1)
                ORDER BY CASE WHEN status='active' THEN 0 ELSE 1 END,started_at_utc_ms DESC LIMIT 1
            """, null).use { c ->
                if(!c.moveToFirst())return@use WidgetState(theme=theme)
                val active=c.getString(0)=="active"
                val boot=Settings.Global.getInt(context.contentResolver,Settings.Global.BOOT_COUNT,-1)
                val sameBoot=c.getInt(5)>=0 && c.getInt(5)==boot
                val elapsed=if(!active)c.getLong(9) else c.getLong(2)+if(sameBoot)(SystemClock.elapsedRealtime()-c.getLong(3)).coerceAtLeast(0) else (System.currentTimeMillis()-c.getLong(4)).coerceAtLeast(0)
                val format=SimpleDateFormat("HH:mm",Locale.ROOT).apply {timeZone=TimeZone.getTimeZone("UTC")}
                WidgetState(id=c.getString(11),token=c.getString(12),recordRoute=c.getInt(15)==1,minimumMinutes=c.getInt(16),
                    steps=if(c.isNull(13))null else c.getLong(13),stepsPartial=c.getInt(14)==1,
                    segmentMono=if(sameBoot)c.getLong(3)else 0,
                    active=active,draft=c.getInt(7)==1,elapsed=elapsed,
                    place=c.getString(8),started=format.format(Date(c.getLong(1)+c.getInt(10)*60000L)),
                    approximate=active && (!sameBoot || c.getString(6)!="precise"),theme=theme)
            }
        }
    }
    private enum class WidgetSize(val width: Int, val height: Int) {
        COMPACT(132, 160), STANDARD(172, 220), LARGE(240, 292), EXPANDED(240, 388)
    }

    private data class Today(
        val walks: Int, val minutes: Long, val steps: Long?,
        val lastWalk: String?, val medals: Int
    )

    private fun readToday(context: Context): Today? {
        val path = context.getDatabasePath("dogwalk.sqlite").canonicalFile
        if (!path.exists()) return Today(0, 0, null, null, 0)
        val day = SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(Date())
        return try {
            SQLiteDatabase.openDatabase(path.path, null,
                SQLiteDatabase.OPEN_READONLY or SQLiteDatabase.NO_LOCALIZED_COLLATORS).use { db ->
                val lastWalk = db.rawQuery(
                    """SELECT place_name, duration_ms FROM walks WHERE status='completed'
                       AND finish_draft=0 AND deleted_at_ms IS NULL ORDER BY started_at_utc_ms DESC LIMIT 1""", null
                ).use { cursor ->
                    if (cursor.moveToFirst()) "${cursor.getString(0)} · ${shortDuration(cursor.getLong(1) / 60000)}" else null
                }
                val medals = db.rawQuery(
                    "SELECT COUNT(*) FROM app_settings WHERE key LIKE 'achievement.%' AND value IN ('earned','pending')", null
                ).use { cursor -> cursor.moveToFirst(); cursor.getInt(0) }
                db.rawQuery(
                    """SELECT COUNT(*), COALESCE(SUM(duration_ms), 0), SUM(steps)
                       FROM walks WHERE local_start_date=? AND status='completed'
                       AND finish_draft=0 AND deleted_at_ms IS NULL""", arrayOf(day)
                ).use { cursor ->
                    cursor.moveToFirst()
                    Today(cursor.getInt(0), cursor.getLong(1) / 60000,
                        if (cursor.isNull(2)) null else cursor.getLong(2), lastWalk, medals)
                }
            }
        } catch (_: Exception) {
            null
        }
    }

    fun update(context: Context, state: WidgetState = read(context)) {
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, DogWalkWidget::class.java))
        if (ids.isEmpty()) return

        val dark = state.theme == "dark" || state.theme == "system" &&
            (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        val primary = Color.parseColor(if (dark) "#EDF2E9" else "#1D1D1F")
        val secondary = Color.parseColor(if (dark) "#A6AFA5" else "#616A64")
        val accent = Color.parseColor(if (dark) "#CAF4A4" else "#416534")
        val today by lazy { readToday(context) }
        val snapshot = StepJournal.snapshot(context)
        val matchingSteps = state.active && snapshot.getString("stepWalkId") == state.id &&
            snapshot.getString("stepToken") == state.token
        val steps = if (matchingSteps && snapshot.containsKey("steps"))
            maxOf(snapshot.getLong("steps"), state.steps ?: 0) else state.steps
        val partialSteps = state.stepsPartial || matchingSteps && snapshot.getBoolean("stepsPartial")

        for (id in ids) {
            fun render(size: WidgetSize): RemoteViews {
                val compact = size == WidgetSize.COMPACT
                val expanded = size == WidgetSize.EXPANDED
                val large = size == WidgetSize.LARGE || expanded
                val timerVisible = state.active || state.draft
                val views = RemoteViews(context.packageName,
                    if (compact) R.layout.dogwalk_widget_compact else R.layout.dogwalk_widget)
                views.setInt(R.id.widget_root, "setBackgroundResource",
                    if (dark) R.drawable.widget_background_dark else R.drawable.widget_background_light)
                views.setTextColor(R.id.widget_title, primary)
                views.setTextColor(R.id.widget_timer, primary)
                views.setTextViewText(R.id.widget_title, when {
                    state.unavailable -> "Откройте DogWalk"
                    state.active -> "Сейчас гуляем"
                    state.draft -> "Прогулка на паузе"
                    else -> "Готовы гулять?"
                })
                views.setViewVisibility(R.id.widget_title, if (timerVisible) View.GONE else View.VISIBLE)
                views.setTextColor(R.id.widget_more, secondary)
                views.setOnClickPendingIntent(R.id.widget_more, open(context, id, "menu", "widget_menu"))
                views.setViewVisibility(R.id.widget_timer, if (timerVisible) View.VISIBLE else View.GONE)
                val timerSize = if (compact) {
                    if (state.elapsed >= 360000000L) 16f else if (state.elapsed >= 36000000L) 20f else 25f
                } else if (state.elapsed >= 36000000L) 26f else 32f
                views.setTextViewTextSize(R.id.widget_timer, android.util.TypedValue.COMPLEX_UNIT_SP, timerSize)
                views.setChronometer(R.id.widget_timer, SystemClock.elapsedRealtime() - state.elapsed, null, state.active)
                views.setViewVisibility(R.id.widget_progress_container, if (timerVisible) View.VISIBLE else View.GONE)
                if (timerVisible) {
                    val progress = RemoteViews(context.packageName, if (state.minimumMinutes == 15)
                        R.layout.dogwalk_widget_progress_morning else R.layout.dogwalk_widget_progress)
                    renderProgress(progress, state, true, primary, secondary, accent)
                    views.removeAllViews(R.id.widget_progress_container)
                    views.addView(R.id.widget_progress_container, progress)
                }

                if (!compact) {
                    views.setTextColor(R.id.widget_details, secondary)
                    views.setTextViewText(R.id.widget_details, when {
                        state.active -> "${state.place} · с ${state.started}" + if (state.approximate) " · ≈" else ""
                        state.draft -> state.place
                        state.unavailable -> "Обновите данные в приложении"
                        else -> "Время на свежем воздухе"
                    })
                    views.setViewVisibility(R.id.widget_steps, if (timerVisible && large) View.VISIBLE else View.GONE)
                    views.setTextColor(R.id.widget_steps, secondary)
                    views.setTextViewText(R.id.widget_steps, if (steps == null) "Шаги —"
                        else "$steps шагов" + if (partialSteps) " · частично" else "")
                    views.setViewVisibility(R.id.widget_summary, if (large) View.VISIBLE else View.GONE)
                    views.setViewVisibility(R.id.widget_shortcuts, View.VISIBLE)
                    for (view in listOf(R.id.widget_statistics, R.id.widget_route, R.id.widget_achievements, R.id.widget_places)) {
                        views.setInt(view, "setBackgroundResource", if (dark) R.drawable.widget_shortcut_dark else R.drawable.widget_shortcut_light)
                    }
                    for (view in listOf(R.id.widget_statistics_label, R.id.widget_route_label, R.id.widget_achievements_label, R.id.widget_places_label)) {
                        views.setTextColor(view, primary)
                    }
                    for ((view, resource) in listOf(
                        R.id.widget_statistics_icon to R.drawable.ic_widget_statistics,
                        R.id.widget_route_icon to R.drawable.ic_widget_route,
                        R.id.widget_achievements_icon to R.drawable.ic_widget_achievements,
                        R.id.widget_places_icon to R.drawable.ic_widget_places
                    )) {
                        views.setImageViewIcon(view, android.graphics.drawable.Icon.createWithResource(context, resource).setTint(primary))
                    }
                    views.setOnClickPendingIntent(R.id.widget_statistics, open(context, id, "stats", "statistics"))
                    views.setOnClickPendingIntent(R.id.widget_route, open(context, id, "route", "route"))
                    views.setOnClickPendingIntent(R.id.widget_achievements, open(context, id, "badges", "achievements"))
                    views.setOnClickPendingIntent(R.id.widget_places, open(context, id, "places", "places"))
                    if (large) {
                        val summary = today
                        views.setTextColor(R.id.widget_today_heading, secondary)
                        views.setTextColor(R.id.widget_today, primary)
                        views.setTextViewText(R.id.widget_today_heading,
                            summary?.steps?.let { "Сегодня · $it шагов" } ?: "Сегодня")
                        views.setTextViewText(R.id.widget_today, if (summary == null) "Откройте итоги"
                            else "Прогулок: ${summary.walks} · ${shortDuration(summary.minutes)}")
                        val dashboard = expanded && summary != null
                        views.setViewVisibility(R.id.widget_today, if (dashboard) View.GONE else View.VISIBLE)
                        views.setViewVisibility(R.id.widget_dashboard, if (dashboard) View.VISIBLE else View.GONE)
                        if (dashboard && summary != null) {
                            views.setTextViewText(R.id.widget_today_count, summary.walks.toString())
                            views.setTextViewText(R.id.widget_today_time, shortDuration(summary.minutes))
                            views.setTextViewText(R.id.widget_last_walk, summary.lastWalk ?: "Ещё нет записей")
                            for (view in listOf(R.id.widget_today_count, R.id.widget_today_time, R.id.widget_last_walk)) {
                                views.setTextColor(view, primary)
                            }
                            for (view in listOf(R.id.widget_today_count_label, R.id.widget_today_time_label, R.id.widget_last_heading)) {
                                views.setTextColor(view, secondary)
                            }
                        }
                        views.setOnClickPendingIntent(R.id.widget_statistics, open(context, id, "stats", "statistics"))
                        views.setOnClickPendingIntent(R.id.widget_achievements, open(context, id, "badges", "achievements"))
                    }
                }
                val (action, label) = when {
                    state.unavailable -> "home" to "Открыть"
                    state.active -> "finish" to "Завершить"
                    state.draft -> "resume" to if (large) "Продолжить" else "Дальше"
                    else -> "start" to if (compact) "Начать" else "Начать прогулку"
                }
                views.setTextViewText(R.id.widget_action, label)
                views.setInt(R.id.widget_action, "setBackgroundResource", if (dark) R.drawable.widget_button_dark else R.drawable.widget_button)
                views.setTextColor(R.id.widget_action, Color.parseColor(if (dark) "#1B2C19" else "#FFFFFF"))
                views.setOnClickPendingIntent(R.id.widget_action, open(context, id, "main", action))
                views.setViewVisibility(R.id.widget_save, if (state.draft) View.VISIBLE else View.GONE)
                views.setTextColor(R.id.widget_save, primary)
                views.setOnClickPendingIntent(R.id.widget_save, open(context, id, "save", "finish"))
                views.setOnClickPendingIntent(R.id.widget_root, open(context, id, "root", "home"))
                return views
            }

            val options = manager.getAppWidgetOptions(id)
            val views = if (Build.VERSION.SDK_INT >= 31 && hasResponsiveSizes(options)) {
                RemoteViews(WidgetSize.entries.associate { size ->
                    SizeF(size.width.toFloat(), size.height.toFloat()) to render(size)
                })
            } else {
                val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 132)
                val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 154)
                val maxWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, minWidth)
                val maxHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, minHeight)
                val portrait = sizeFor(minWidth, maxHeight)
                val landscape = sizeFor(maxWidth, minHeight)
                if (portrait == landscape) render(portrait) else RemoteViews(render(landscape), render(portrait))
            }
            manager.updateAppWidget(id, views)
        }
    }

    @Suppress("DEPRECATION")
    private fun hasResponsiveSizes(options: Bundle): Boolean =
        !options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES).isNullOrEmpty()

    private fun sizeFor(width: Int, height: Int): WidgetSize =
        WidgetSize.entries.lastOrNull { width >= it.width && height >= it.height } ?: WidgetSize.COMPACT

    private fun shortDuration(minutes: Long): String =
        if (minutes < 60) "$minutes мин" else "${minutes / 60} ч ${minutes % 60} мин"

    private fun renderProgress(views: RemoteViews, state: WidgetState, compact: Boolean, primary: Int, secondary: Int, accent: Int) {
        val seconds = (state.elapsed / 1000).coerceAtLeast(0)
        val minimum = state.minimumMinutes * 60
        val normal = WalkMilestones.NORMAL_MINUTES * 60
        val minimumReached = seconds >= minimum
        val normalReached = seconds >= normal
        views.setProgressBar(R.id.widget_progress_first, minimum, seconds.coerceAtMost(minimum.toLong()).toInt(), false)
        views.setProgressBar(R.id.widget_progress_second, normal - minimum,
            (seconds - minimum).coerceIn(0, (normal - minimum).toLong()).toInt(), false)
        views.setTextViewText(R.id.widget_progress_minutes, "${seconds / 60} мин")
        views.setViewVisibility(R.id.widget_progress_minutes, View.GONE)
        views.setViewVisibility(R.id.widget_goal, View.GONE)
        views.setTextViewText(R.id.widget_goal, when {
            normalReached -> if (compact) "Норма ✓" else "Норма достигнута"
            minimumReached -> if (compact) "Минимум ✓" else "Минимум достигнут"
            else -> ""
        })
        val minimumLabel = "${state.minimumMinutes} мин"
        views.setTextViewText(R.id.widget_goal_minimum, if (compact) minimumLabel else "$minimumLabel\nМинимум")
        views.setTextViewText(R.id.widget_goal_normal, if (compact) "30 мин" else "30 мин\nНорма")
        views.setTextColor(R.id.widget_progress_minutes, primary)
        views.setTextColor(R.id.widget_goal, accent)
        views.setTextColor(R.id.widget_goal_zero, secondary)
        views.setTextColor(R.id.widget_goal_minimum, if (minimumReached) accent else secondary)
        views.setTextColor(R.id.widget_goal_normal, if (normalReached) accent else secondary)
    }

    private fun open(context: Context, widgetId: Int, slot: String, action: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction("${context.packageName}.widget.$slot")
            .putExtra("dogwalk_action", action)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(context, widgetId, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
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
        if(method=="steps")return StepJournal.snapshot(ctx).apply { RouteRecorder.addStatus(this) }
        check(method=="update")
        val state=WidgetRenderer.read(ctx)
        WidgetRenderer.update(ctx,state)
        return Bundle().apply { putBoolean("trackingStarted",WalkTrackingService.sync(ctx,state,extras?.getBoolean("visible") == true)) }
    }
    override fun query(uri:Uri,p:Array<out String>?,s:String?,a:Array<out String>?,o:String?):Cursor?=null
    override fun getType(uri:Uri):String?=null
    override fun insert(uri:Uri,values:ContentValues?):Uri?=null
    override fun delete(uri:Uri,where:String?,args:Array<out String>?):Int=0
    override fun update(uri:Uri,values:ContentValues?,where:String?,args:Array<out String>?):Int=0
}
