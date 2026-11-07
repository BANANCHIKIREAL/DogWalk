package dev.dogwalk.dogwalk

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Looper
import android.os.SystemClock
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.UUID
import org.json.JSONArray

/** GPS points are staged in an app-private journal. Drift saves the final route. */
class RouteRecorder(private val context: Context) : LocationListener {
    private val locations = context.getSystemService(LocationManager::class.java)
    private var state: WidgetState? = null
    private var last: Location? = null
    private var session = ""
    private var listening = false

    fun available(): Boolean = context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
        PackageManager.PERMISSION_GRANTED && locations.isProviderEnabled(LocationManager.GPS_PROVIDER)

    fun update(walk: WidgetState, locationForeground: Boolean) {
        if (!walk.active || !walk.recordRoute) { stop(); return }
        if (!locationForeground || !available()) {
            stop()
            status = Status(walk.id, walk.token, "waiting")
            return
        }
        if (listening && state?.id == walk.id && state?.token == walk.token) return
        stop()
        state = walk
        session = UUID.randomUUID().toString()
        try {
            locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, 4000L, 4f, this, Looper.getMainLooper())
            listening = true
            status = Status(walk.id, walk.token, "searching")
        } catch (_: SecurityException) {
            status = Status(walk.id, walk.token, "waiting")
        }
    }

    override fun onLocationChanged(location: Location) {
        val walk = state ?: return
        val time = location.elapsedRealtimeNanos / 1000000
        if (time < walk.segmentMono || SystemClock.elapsedRealtime() - time > 15000 ||
            !location.hasAccuracy() || !location.accuracy.isFinite() || location.accuracy > 35f ||
            !location.latitude.isFinite() || !location.longitude.isFinite() ||
            location.latitude !in -90.0..90.0 || location.longitude !in -180.0..180.0) return
        last?.let { previous ->
            val delta = time - previous.elapsedRealtimeNanos / 1000000
            val distance = location.distanceTo(previous)
            if (delta < 2000 || distance < 4 || (delta <= 120000 && distance / (delta / 1000.0) > 11)) return
        }
        val current = WidgetRenderer.read(context)
        if (!current.active || !current.recordRoute || current.id != walk.id || current.token != walk.token) return
        if (!walk.id.matches(Regex("[a-f0-9-]{36}"))) return
        try {
            val folder = directory(context)
            folder.mkdirs()
            val file = File(folder, "${walk.id}.ndjson")
            if (file.length() >= 4 * 1024 * 1024) {
                status = Status(walk.id, walk.token, "full")
                return
            }
            val row = JSONArray().put(location.latitude).put(location.longitude).put(time).put(session)
            FileOutputStream(file, true).use { output ->
                output.write("\n$row\n".toByteArray(Charsets.UTF_8))
                output.fd.sync()
            }
            last = Location(location)
            status = Status(walk.id, walk.token, "recording")
        } catch (_: IOException) {
            status = Status(walk.id, walk.token, "storage")
        }
    }

    override fun onProviderDisabled(provider: String) {
        state?.let { status = Status(it.id, it.token, "waiting") }
    }
    override fun onProviderEnabled(provider: String) = Unit
    @Deprecated("Required by the LocationListener interface on older Android versions")
    override fun onStatusChanged(provider: String?, value: Int, extras: Bundle?) = Unit

    fun stop() {
        if (listening) locations.removeUpdates(this)
        listening = false
        state = null
        last = null
        status = Status(null, null, "off")
    }

    private data class Status(val id: String?, val token: String?, val value: String)

    companion object {
        @Volatile private var status = Status(null, null, "off")

        fun directory(context: Context) = File(context.noBackupFilesDir, "route_journal")

        fun addStatus(bundle: Bundle) {
            val current = status
            bundle.putString("routeWalkId", current.id)
            bundle.putString("routeToken", current.token)
            bundle.putString("routeStatus", current.value)
        }
    }
}
