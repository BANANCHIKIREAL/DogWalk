package dev.dogwalk.dogwalk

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
                        result.success(mapOf("databasePath" to path.path,"version" to packageManager.getPackageInfo(packageName,0).versionName))
                    }
                    "clock" -> {
                        val wall=System.currentTimeMillis();val tz=TimeZone.getDefault()
                        result.success(mapOf("wallMs" to wall,"monoMs" to SystemClock.elapsedRealtime(),"bootCount" to Settings.Global.getInt(contentResolver,Settings.Global.BOOT_COUNT,-1),"timezoneId" to tz.id,"offsetMinutes" to tz.getOffset(wall)/60000))
                    }
                    "refreshWidget" -> {
                        contentResolver.call(Uri.parse("content://$packageName.widget"),"update",null,null)
                        result.success(null)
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
