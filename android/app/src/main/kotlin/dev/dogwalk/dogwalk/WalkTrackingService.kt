package dev.dogwalk.dogwalk

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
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
    private var listening = false
    private var segment = ""
    private var segmentMono = 0L
    private var waitingForBaseline = true
    private val tick = object : Runnable {
        override fun run() {
            val state = WidgetRenderer.read(this@WalkTrackingService)
            // A transient read failure must not discard sensor observations or stop tracking.
            if (state.unavailable) { handler.postDelayed(this, 15000); return }
            if (!state.active) { stopSelf(); return }
            attach(state)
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
        if (Build.VERSION.SDK_INT >= 26) getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel("walk", "Активная прогулка", NotificationManager.IMPORTANCE_LOW))
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(screen, IntentFilter(Intent.ACTION_SCREEN_ON), RECEIVER_NOT_EXPORTED)
        else registerReceiver(screen, IntentFilter(Intent.ACTION_SCREEN_ON))
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val state = WidgetRenderer.read(this)
        val notice = notification(state)
        if (Build.VERSION.SDK_INT >= 34) startForeground(41, notice, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        else startForeground(41, notice)
        handler.removeCallbacks(tick); handler.post(tick)
        return START_STICKY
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
        unregisterReceiver(screen)
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }
    override fun onBind(intent: Intent?): IBinder? = null
    private fun notification(state: WidgetState): Notification {
        val open = PendingIntent.getActivity(this, 40001, Intent(this, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getActivity(this, 40002, Intent(this, MainActivity::class.java).putExtra("dogwalk_action", "finish"), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "walk") else Notification.Builder(this)
        return builder.setSmallIcon(R.drawable.ic_walk_notification).setContentTitle("Гуляем · ${state.place}")
            .setContentText("${state.elapsed / 60000} мин · 20 минимум / 30 норма")
            .setWhen(System.currentTimeMillis() - state.elapsed).setUsesChronometer(true)
            .setOngoing(true).setOnlyAlertOnce(true).setContentIntent(open)
            .addAction(Notification.Action.Builder(null, "Остановить", stop).build()).build()
    }
    companion object {
        fun sync(context: Context, state: WidgetState): Boolean {
            if (state.unavailable) return false
            val intent = Intent(context, WalkTrackingService::class.java)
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
