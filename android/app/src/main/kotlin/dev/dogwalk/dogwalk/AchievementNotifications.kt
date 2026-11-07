package dev.dogwalk.dogwalk

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

object AchievementNotifications {
    const val CHANNEL = "achievements"

    fun manager(context: Context): NotificationManager =
        context.getSystemService(NotificationManager::class.java).also { manager ->
            if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(NotificationChannel(
                    CHANNEL, "Достижения", NotificationManager.IMPORTANCE_DEFAULT
                ))
            }
        }

    fun post(context: Context, id: String, title: String, description: String): Boolean {
        val manager = manager(context)
        if (!manager.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26 &&
            manager.getNotificationChannel(CHANNEL).importance == NotificationManager.IMPORTANCE_NONE) return false

        val open = Intent(context, MainActivity::class.java)
            .putExtra("dogwalk_action", "achievements")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val tap = PendingIntent.getActivity(context, 42001, open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
            else Notification.Builder(context).setDefaults(Notification.DEFAULT_SOUND)
        manager.notify(id, 42, builder.setSmallIcon(R.drawable.ic_dogwalk_foreground)
            .setContentTitle(title).setContentText(description)
            .setSubText("Новое достижение").setContentIntent(tap)
            .setAutoCancel(true).setOnlyAlertOnce(true).build())
        return true
    }
}
