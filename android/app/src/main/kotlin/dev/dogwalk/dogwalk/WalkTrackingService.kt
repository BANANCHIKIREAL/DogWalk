package dev.dogwalk.dogwalk

import android.Manifest
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log

/** Read-only SQLite reader; does not load Dart or keep the CPU awake. */
class WalkTrackingService : Service(), SensorEventListener {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var sensors: SensorManager
    private lateinit var routes: RouteRecorder
    private var locationForeground = false
    private var listening = false
    private var segment = ""
    private var segmentMono = 0L
    private var waitingForBaseline = true
    private val tick = object : Runnable {
        override fun run() {
            val state = WidgetRenderer.read(this@WalkTrackingService)
            // A transient read failure must not discard sensor observations or stop tracking.
            if (state.unavailable) { handler.postDelayed(this, 15000); return }
            WalkMilestones.update(this@WalkTrackingService, state)
            if (!state.active) { stopSelf(); return }
            attach(state)
            routes.update(state, locationForeground)
            WidgetRenderer.update(this@WalkTrackingService, state)
            getSystemService(NotificationManager::class.java).notify(41, notification(state))
            handler.postDelayed(this, 15000)
        }
    }
    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            handler.removeCallbacks(tick); handler.post(tick)
        }
    }
    override fun onCreate() {
        super.onCreate()
        sensors = getSystemService(SensorManager::class.java)
        routes = RouteRecorder(this)
        WalkMilestones.ensureChannels(this)
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(screen, IntentFilter(Intent.ACTION_SCREEN_ON), RECEIVER_NOT_EXPORTED)
        else registerReceiver(screen, IntentFilter(Intent.ACTION_SCREEN_ON))
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val state = WidgetRenderer.read(this)
        val notice = notification(state)
        val enableLocation = state.active && state.recordRoute && routes.available() &&
            (locationForeground || intent?.getBooleanExtra("visible", false) == true)
        locationForeground = try {
            showForeground(notice, enableLocation)
            enableLocation
        } catch (e: SecurityException) {
            if (!enableLocation) throw e
            showForeground(notice, false)
            false
        }
        handler.removeCallbacks(tick); handler.post(tick)
        return START_STICKY
    }
    private fun showForeground(notice: Notification, withLocation: Boolean) {
        if (Build.VERSION.SDK_INT >= 29) {
            val base = if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0
            val location = if (withLocation) ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION else 0
            startForeground(41, notice, base or location)
        } else startForeground(41, notice)
    }
    private fun attach(state: WidgetState) {
        val changed = segment != state.token
        if (changed && listening) { sensors.unregisterListener(this); listening = false }
        if (changed) waitingForBaseline = true
        StepJournal.attach(this, state)
        segment = state.token
        segmentMono = state.segmentMono
        val permitted = Build.VERSION.SDK_INT < 29 || checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        if (!permitted || sensor == null) {
            if (listening) sensors.unregisterListener(this)
            listening = false
            StepJournal.status(this, if (sensor == null) "no_sensor" else "permission")
        } else if (!listening) {
            listening = try { sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_NORMAL) }
                catch (_: SecurityException) { false }
            StepJournal.status(this, if (listening) "enabled" else "unavailable")
        }
    }
    override fun onSensorChanged(event: SensorEvent) {
        // Discard queued observations from before this segment, especially across a pause.
        if (event.timestamp / 1000000 < segmentMono) return
        if (event.values.isNotEmpty()) {
            if (waitingForBaseline && event.timestamp / 1000000 - segmentMono > 10000) StepJournal.markPartial(this)
            waitingForBaseline = false
            StepJournal.observe(this, event.values[0].toLong())
            WidgetRenderer.update(this)
        }
    }
    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        sensors.unregisterListener(this)
        routes.stop()
        unregisterReceiver(screen)
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }
    override fun onBind(intent: Intent?): IBinder? = null
    private fun notification(state: WidgetState): Notification {
        val open = PendingIntent.getActivity(this, 40001, Intent(this, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getActivity(this, 40002, Intent(this, MainActivity::class.java).putExtra("dogwalk_action", "finish"), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, WalkMilestones.ACTIVE_CHANNEL) else Notification.Builder(this)
        val seconds = (state.elapsed / 1000).coerceIn(0, WalkMilestones.NORMAL_MINUTES * 60L).toInt()
        return builder.setSmallIcon(R.drawable.ic_walk_notification).setContentTitle("Идёт прогулка")
            .setContentText("Минимум ${state.minimumMinutes} мин · норма ${WalkMilestones.NORMAL_MINUTES} мин")
            .setProgress(WalkMilestones.NORMAL_MINUTES * 60, seconds, false)
            .setWhen(System.currentTimeMillis() - state.elapsed).setUsesChronometer(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC).setCategory(Notification.CATEGORY_STATUS)
            .setGroup(WalkMilestones.NOTIFICATION_GROUP).setGroupSummary(true)
            .setOngoing(true).setOnlyAlertOnce(true).setContentIntent(open)
            .addAction(Notification.Action.Builder(null, "Остановить", stop).build()).build()
    }
    companion object {
        fun sync(context: Context, state: WidgetState, visible: Boolean = false): Boolean {
            if (state.unavailable) return false
            WalkMilestones.update(context, state)
            val intent = Intent(context, WalkTrackingService::class.java).putExtra("visible", visible)
            if (!state.active) { context.stopService(intent); return true }
            return try {
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
                true
            } catch (e: RuntimeException) {
                Log.w("DogWalk", "Tracking service was not allowed to start", e)
                false
            }
        }
    }
}
