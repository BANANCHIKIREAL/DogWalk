package dev.dogwalk.dogwalk

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.SystemClock

/** The foreground service and this alarm receiver both run in :widget_reader. */
object WalkMilestones {
    const val ACTIVE_CHANNEL = "walk_status"
    const val NORMAL_MINUTES = 30
    private const val MINIMUM_CHANNEL = "walk_minimum"
    private const val NORMAL_CHANNEL = "walk_normal"
    private data class Scheduled(val walkId: String, val at: Long, val exact: Boolean)
    private var scheduled: Scheduled? = null

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val audio = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build()
        val status = NotificationChannel(ACTIVE_CHANNEL, "Прогулка на экране блокировки", NotificationManager.IMPORTANCE_DEFAULT).apply {
            setSound(null, null)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        val minimum = NotificationChannel(MINIMUM_CHANNEL, "Достигнут минимум", NotificationManager.IMPORTANCE_HIGH).apply {
            setSound(sound(context, false), audio)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        val normal = NotificationChannel(NORMAL_CHANNEL, "Достигнута норма", NotificationManager.IMPORTANCE_HIGH).apply {
            setSound(sound(context, true), audio)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannels(listOf(status, minimum, normal))
    }

    private fun sound(context: Context, normal: Boolean): Uri {
        val resource = if (normal) "walk_normal" else "walk_minimum"
        return Uri.parse("android.resource://${context.packageName}/raw/$resource")
    }

    private fun alarmIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context, 40010, Intent(context, WalkMilestoneReceiver::class.java), PendingIntent.FLAG_IMMUTABLE
    )

    @Synchronized fun update(context: Context, state: WidgetState) {
        if (state.unavailable) return
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = alarmIntent(context)
        if (!state.active) {
            alarms.cancel(intent)
            scheduled = null
            return
        }

        val flags = context.getSharedPreferences("walk_milestones", Context.MODE_PRIVATE)
        var minimumSent = flags.getString("minimum_walk", null) == state.id
        val normalSent = flags.getString("normal_walk", null) == state.id
        val minimumMs = state.minimumMinutes * 60000L
        val normalMs = NORMAL_MINUTES * 60000L
        if (normalSent || state.elapsed >= normalMs) {
            if (!normalSent) {
                post(context, state, normal = true)
                flags.edit().putString("minimum_walk", state.id).putString("normal_walk", state.id).commit()
            }
            alarms.cancel(intent)
            scheduled = null
            return
        }
        if (!minimumSent && state.elapsed >= minimumMs) {
            post(context, state, normal = false)
            flags.edit().putString("minimum_walk", state.id).commit()
            minimumSent = true
        }

        val due = if (minimumSent) normalMs else minimumMs
        val at = SystemClock.elapsedRealtime() + due - state.elapsed
        val exact = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
        val existing = scheduled
        if (existing != null && existing.walkId == state.id && existing.exact == exact &&
            kotlin.math.abs(existing.at - at) < 500) return
        try {
            if (exact) alarms.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
            else alarms.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
            scheduled = Scheduled(state.id, at, exact)
        } catch (_: SecurityException) {
            // The user can revoke special access while the walk is running.
            alarms.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
            scheduled = Scheduled(state.id, at, false)
        }
    }

    @Synchronized fun onAlarm(context: Context) {
        scheduled = null
        update(context, WidgetRenderer.read(context))
    }

    private fun post(context: Context, state: WidgetState, normal: Boolean) {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        ensureChannels(context)
        val channel = if (normal) NORMAL_CHANNEL else MINIMUM_CHANNEL
        val open = PendingIntent.getActivity(context, 40011, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel)
            else Notification.Builder(context).setSound(sound(context, normal)).setPriority(Notification.PRIORITY_HIGH)
        if (Build.VERSION.SDK_INT >= 36) {
            // Android 16 can silence an alert it adds to an automatic group at posting time.
            builder.setGroup("walk_goal_alerts")
        }
        val title = if (normal) "Норма прогулки достигнута" else "Минимум прогулки достигнут"
        val minutes = if (normal) NORMAL_MINUTES else state.minimumMinutes
        val notification = builder.setSmallIcon(R.drawable.ic_walk_notification)
            .setContentTitle(title).setContentText("$minutes мин прогулки")
            .setCategory(Notification.CATEGORY_REMINDER).setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open).setAutoCancel(true).setOnlyAlertOnce(true).build()
        try {
            manager.notify(state.id, if (normal) 46 else 45, notification)
        } catch (_: SecurityException) {
            // Android may revoke notification permission between the check and delivery.
        }
    }
}

class WalkMilestoneReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = WalkMilestones.onAlarm(context)
}
