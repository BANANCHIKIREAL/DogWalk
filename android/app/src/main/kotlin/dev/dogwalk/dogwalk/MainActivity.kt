package dev.dogwalk.dogwalk

import android.Manifest
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorManager
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class MainActivity:FlutterActivity() {
    private lateinit var channel:MethodChannel
    private var pendingAction:String?=null
    private var fileResult:MethodChannel.Result?=null
    private var exportText:String?=null
    private var permissionResult:MethodChannel.Result?=null
    private var visible = false

    override fun onResume() {
        super.onResume()
        visible = true
    }

    override fun onPause() {
        visible = false
        super.onPause()
    }
    override fun configureFlutterEngine(engine:FlutterEngine) {
        super.configureFlutterEngine(engine)
        pendingAction=intent?.getStringExtra("dogwalk_action")
        channel=MethodChannel(engine.dartExecutor.binaryMessenger,"dogwalk/platform")
        channel.setMethodCallHandler { call,result ->
            try {
                when(call.method) {
                    "initialize" -> {
                        val path=getDatabasePath("dogwalk.sqlite").canonicalFile
                        path.parentFile!!.mkdirs()
                        result.success(mapOf("databasePath" to path.path,
                            "routeJournalPath" to RouteRecorder.directory(this).path,
                            "tileCachePath" to java.io.File(cacheDir, "street_tiles").path,
                            "version" to packageManager.getPackageInfo(packageName,0).versionName))
                    }
                    "clock" -> {
                        val wall=System.currentTimeMillis();val tz=TimeZone.getDefault()
                        val snapshot=contentResolver.call(Uri.parse("content://$packageName.widget"),"steps",null,null)
                        result.success(mapOf("stepWalkId" to snapshot?.getString("stepWalkId"),"stepToken" to snapshot?.getString("stepToken"),"steps" to if(snapshot?.containsKey("steps")==true)snapshot.getLong("steps") else null,"stepsPartial" to snapshot?.getBoolean("stepsPartial"),"stepStatus" to snapshot?.getString("stepStatus"),"wallMs" to wall,"monoMs" to SystemClock.elapsedRealtime(),"bootCount" to Settings.Global.getInt(contentResolver,Settings.Global.BOOT_COUNT,-1),"timezoneId" to tz.id,"offsetMinutes" to tz.getOffset(wall)/60000,
                            "routeWalkId" to snapshot?.getString("routeWalkId"),
                            "routeToken" to snapshot?.getString("routeToken"),
                            "routeStatus" to snapshot?.getString("routeStatus")))
                    }
                    "enableSteps" -> {
                        check(permissionResult==null) {"Запрос разрешения уже открыт"}
                        val sensor=getSystemService(SensorManager::class.java).getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
                        val permissions=mutableListOf<String>()
                        if(sensor!=null && Build.VERSION.SDK_INT>=29 && checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION)!=PackageManager.PERMISSION_GRANTED) permissions.add(Manifest.permission.ACTIVITY_RECOGNITION)
                        if(Build.VERSION.SDK_INT>=33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED) permissions.add(Manifest.permission.POST_NOTIFICATIONS)
                        if(permissions.isEmpty()) result.success(stepStatus())
                        else { permissionResult=result;requestPermissions(permissions.toTypedArray(),703) }
                    }
                    "refreshWidget" -> {
                        val extras = Bundle().apply { putBoolean("visible", visible) }
                        val status=contentResolver.call(Uri.parse("content://$packageName.widget"),"update",null,extras)
                        if(status?.getBoolean("trackingStarted")==false) result.error("TRACKING","Android не разрешил фоновое сопровождение прогулки",null) else result.success(null)
                    }
                    "enableRoute" -> {
                        when (val status = routePermissionStatus()) {
                            "permission" -> {
                                check(permissionResult == null) { "Запрос разрешения уже открыт" }
                                permissionResult = result
                                requestPermissions(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION,
                                    Manifest.permission.ACCESS_FINE_LOCATION), 705)
                            }
                            else -> result.success(status)
                        }
                    }
                    "isGpsEnabled" -> result.success(gpsEnabled())
                    "openLocationSettings" -> {
                        startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                        result.success(null)
                    }
                    "openWalkNotificationSettings" -> {
                        WalkMilestones.ensureChannels(this)
                        val settings = if (Build.VERSION.SDK_INT >= 26) {
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        } else {
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                        }
                        startActivity(settings)
                        result.success(null)
                    }
                    "openExactAlarmSettings" -> {
                        val needsAccess = Build.VERSION.SDK_INT >= 31 &&
                            !getSystemService(android.app.AlarmManager::class.java).canScheduleExactAlarms()
                        if (needsAccess) startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                        result.success(needsAccess)
                    }
                    "openMapAttribution" -> {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://www.openstreetmap.org/copyright")))
                        result.success(null)
                    }
                    "openReleases" -> {
                        startActivity(Intent(Intent.ACTION_VIEW,Uri.parse("https://github.com/BANANCHIKIREAL/DogWalk/releases")))
                        result.success(null)
                    }
                    "notifyAchievement" -> result.success(AchievementNotifications.post(
                        this, requireNotNull(call.argument<String>("id")),
                        requireNotNull(call.argument<String>("title")),
                        requireNotNull(call.argument<String>("description"))
                    ))
                    "configureAchievementNotifications" -> {
                        AchievementNotifications.manager(this)
                        val prefs = getPreferences(MODE_PRIVATE)
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
                            (!prefs.getBoolean("asked_achievements", false) || shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS))) {
                            check(permissionResult == null) { "Запрос разрешения уже открыт" }
                            prefs.edit().putBoolean("asked_achievements", true).apply()
                            permissionResult = result
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 704)
                        } else {
                            val settings = if (Build.VERSION.SDK_INT >= 26) {
                                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                    .putExtra(Settings.EXTRA_CHANNEL_ID, AchievementNotifications.CHANNEL)
                            } else {
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                            }
                            startActivity(settings)
                            result.success(null)
                        }
                    }
                    "pendingAction" -> {result.success(pendingAction);pendingAction=null}
                    "pinWidget" -> {
                        val manager=AppWidgetManager.getInstance(this)
                        val supported=android.os.Build.VERSION.SDK_INT>=26 && manager.isRequestPinAppWidgetSupported
                        if(supported) manager.requestPinAppWidget(ComponentName(this,DogWalkWidget::class.java),null,null)
                        result.success(supported)
                    }
                    "exportFile" -> {
                        check(fileResult==null) {"Другая операция с файлом ещё не завершена"}
                        fileResult=result;exportText=call.argument<String>("text")
                        startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE);type=call.argument<String>("mime")
                            putExtra(Intent.EXTRA_TITLE,call.argument<String>("name"))
                        },701)
                    }
                    "importFile" -> {
                        check(fileResult==null) {"Другая операция с файлом ещё не завершена"}
                        fileResult=result
                        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {addCategory(Intent.CATEGORY_OPENABLE);type="application/json"},702)
                    }
                    else -> result.notImplemented()
                }
            } catch(e:Exception) {result.error("PLATFORM",e.message,null)}
        }
    }
    private fun stepStatus():String {
        if(getSystemService(SensorManager::class.java).getDefaultSensor(Sensor.TYPE_STEP_COUNTER)==null)return "no_sensor"
        if(Build.VERSION.SDK_INT>=29 && checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION)!=PackageManager.PERMISSION_GRANTED)return "permission"
        return "enabled"
    }
    private fun gpsEnabled(): Boolean = getSystemService(LocationManager::class.java).isProviderEnabled(LocationManager.GPS_PROVIDER)

    private fun routePermissionStatus(): String = when {
        !gpsEnabled() -> "gps_off"
        checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED -> "permission"
        else -> "enabled"
    }
    override fun onRequestPermissionsResult(requestCode:Int,permissions:Array<out String>,grantResults:IntArray) {
        super.onRequestPermissionsResult(requestCode,permissions,grantResults)
        if (requestCode == 705) { permissionResult?.success(routePermissionStatus()); permissionResult = null }
        if (requestCode == 704) { permissionResult?.success(null); permissionResult = null }
        if(requestCode==703) { permissionResult?.success(stepStatus());permissionResult=null
            contentResolver.call(Uri.parse("content://$packageName.widget"),"update",null,null)
        }
    }
    override fun onNewIntent(intent:Intent) {
        super.onNewIntent(intent);setIntent(intent)
        intent.getStringExtra("dogwalk_action")?.let { action ->
            if(::channel.isInitialized) channel.invokeMethod("widgetAction",action) else pendingAction=action
        }
    }
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?) {
        super.onActivityResult(requestCode,resultCode,data)
        if(requestCode!=701 && requestCode!=702)return
        val result=fileResult ?: return
        fileResult=null
        try {
            val uri=data?.data
            if(resultCode!=Activity.RESULT_OK || uri==null) {result.success(if(requestCode==701)false else null);return}
            if(requestCode==701) {
                requireNotNull(contentResolver.openOutputStream(uri,"wt")).use { it.write(requireNotNull(exportText).toByteArray(Charsets.UTF_8)) }
                result.success(true)
            } else {
                val value=requireNotNull(contentResolver.openInputStream(uri)).bufferedReader(Charsets.UTF_8).use {it.readText()}
                result.success(value)
            }
        } catch(e:Exception) {result.error("FILE",e.message,null)} finally {exportText=null}
    }
}
