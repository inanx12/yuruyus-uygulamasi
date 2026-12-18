package io.github.inanx12.patika

import android.content.Intent
import android.util.Log
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** Uygulama bir bildirimle açıldıysa, Flutter alana kadar burada bekler. */
    private var launchAction: Map<String, Any>? = null

    /** Açılış eylemi hâlâ hazırlanıyor (adım sayacı okunuyor). */
    private var launchPreparing = false

    /** Flutter eylemi istedi ama henüz hazır değildi. */
    private var waitingResult: MethodChannel.Result? = null

    /** Health Connect izin ekranının sonucunu bekleyen çağrı. */
    private var permissionResult: MethodChannel.Result? = null

    /** Dosya seçiciden dönüş bekleyen yedek işlemi. */
    private var fileResult: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null

    private fun startForFile(result: MethodChannel.Result, intent: Intent, req: Int) {
        if (fileResult != null) {
            result.error("busy", "dosya seçici zaten açık", null)
            return
        }
        try {
            fileResult = result
            @Suppress("DEPRECATION")
            startActivityForResult(intent, req)
        } catch (e: Exception) {
            fileResult = null
            pendingBytes = null
            result.error("file", e.message, null)
        }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** Health Connect çağrılarını güvenle çalıştırır; hata olursa Flutter tarafı PlatformException alır. */
    private fun hc(result: MethodChannel.Result, block: suspend () -> Any?) {
        scope.launch {
            val value = try {
                block()
            } catch (e: Exception) {
                Log.w("PatikaHC", "Health Connect hatası", e)
                result.error("hc", e.message, null)
                return@launch
            }
            result.success(value)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "patika/native")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            val ctx = applicationContext
            when (call.method) {
                "enableDetection" -> WalkDetection.enable(ctx) { ok -> result.success(ok) }
                "disableDetection" -> { WalkDetection.disable(ctx); result.success(null) }
                "setTracking" -> {
                    WalkDetection.setTracking(ctx, call.argument<Boolean>("active") == true)
                    if (call.argument<Boolean>("active") != true) Notifications.cancelStopPrompt(ctx)
                    result.success(null)
                }
                "showStopPrompt" -> { Notifications.showStopPrompt(ctx); result.success(null) }
                "cancelStopPrompt" -> { Notifications.cancelStopPrompt(ctx); result.success(null) }
                "hcStatus" -> result.success(HealthConnectBridge.status(ctx))
                "hcPermissions" -> hc(result) {
                    HealthConnectBridge.describe(HealthConnectBridge.granted(ctx))
                }
                "hcRequestPermissions" -> {
                    if (permissionResult != null) {
                        result.error("busy", "izin ekranı zaten açık", null)
                    } else try {
                        permissionResult = result
                        requestHealthPermissions()
                    } catch (e: Exception) {
                        permissionResult = null
                        result.error("hc", e.message, null)
                    }
                }
                "hcRevoke" -> hc(result) { HealthConnectBridge.revokeAll(ctx); null }
                "hcWriteWalk" -> hc(result) {
                    @Suppress("UNCHECKED_CAST")
                    HealthConnectBridge.writeWalk(ctx, call.arguments as Map<String, Any?>)
                }
                "hcDeleteWalk" -> hc(result) {
                    HealthConnectBridge.deleteWalk(ctx, call.argument<String>("id")!!)
                }
                "hcTodaySteps" -> hc(result) { HealthConnectBridge.todaySteps(ctx) }
                "hcStepsBuckets" -> hc(result) {
                    HealthConnectBridge.stepsBuckets(
                        ctx,
                        call.argument<Number>("from")!!.toLong(),
                        call.argument<Number>("to")!!.toLong(),
                        call.argument<Number>("minutes")!!.toLong(),
                    )
                }
                "hcStepsByDay" -> hc(result) {
                    HealthConnectBridge.stepsByDay(ctx, call.argument<Number>("from")!!.toLong())
                }
                "syncReminders" -> {
                    @Suppress("UNCHECKED_CAST")
                    Reminders.sync(ctx, call.arguments as Map<String, Any?>)
                    result.success(null)
                }
                "cancelReminder" -> { Notifications.cancelReminder(ctx); result.success(null) }
                "testReminder" -> hc(result) { Reminders.test(ctx) }
                "hcOpenSettings" -> result.success(HealthConnectBridge.openSettings(this))
                "hcOpenInstall" -> result.success(HealthConnectBridge.openInstall(this))
                "backupSave" -> {
                    pendingBytes = call.argument<ByteArray>("bytes")
                    startForFile(result, BackupFiles.saveIntent(call.argument<String>("name")!!), BackupFiles.REQ_SAVE)
                }
                "backupOpen" -> startForFile(result, BackupFiles.openIntent(), BackupFiles.REQ_OPEN)
                "backupPickFolder" -> startForFile(result, BackupFiles.folderIntent(), BackupFiles.REQ_FOLDER)
                "backupWriteFolder" -> hc(result) {
                    withContext(Dispatchers.IO) {
                        BackupFiles.writeToFolder(
                            ctx,
                            call.argument<String>("uri")!!,
                            call.argument<String>("name")!!,
                            call.argument<ByteArray>("bytes")!!,
                        )
                    }
                    true
                }
                "backupReleaseFolder" -> {
                    BackupFiles.releaseFolder(ctx, call.argument<String>("uri")!!)
                    result.success(null)
                }
                "takeLaunchAction" -> {
                    if (launchPreparing) {
                        waitingResult = result
                    } else {
                        result.success(launchAction)
                        launchAction = null
                    }
                }
                else -> result.notImplemented()
            }
        }
        handleIntent(intent, fromLaunch = true)
    }

    /**
     * Android 14+ sürümlerinde Health Connect izinleri normal çalışma zamanı
     * izinleridir ve kütüphane, yalnızca ComponentActivity'nin yakalayıp
     * requestPermissions()'a çevirdiği "sahte" bir intent üretir.
     * FlutterActivity bunu yakalamadığı için o çeviriyi burada biz yapıyoruz;
     * Android 13 ve öncesinde ise intent gerçekten Health Connect uygulamasını açar.
     */
    private fun requestHealthPermissions() {
        val intent = HealthConnectBridge.permissionIntent(this)
        if (intent.action == ActivityResultContracts.RequestMultiplePermissions.ACTION_REQUEST_PERMISSIONS) {
            val perms = intent.getStringArrayExtra(
                ActivityResultContracts.RequestMultiplePermissions.EXTRA_PERMISSIONS,
            ) ?: HealthConnectBridge.ALL_PERMISSIONS.toTypedArray()
            requestPermissions(perms, HealthConnectBridge.REQUEST_CODE)
        } else {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, HealthConnectBridge.REQUEST_CODE)
        }
    }

    /** İzin ekranı kapandı: gerçek durumu Health Connect'ten okuyup Flutter'a ver. */
    private fun deliverHealthPermissions() {
        val pending = permissionResult ?: return
        permissionResult = null
        hc(pending) { HealthConnectBridge.describe(HealthConnectBridge.granted(applicationContext)) }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == HealthConnectBridge.REQUEST_CODE) deliverHealthPermissions()
    }

    @Deprecated("FlutterActivity hâlâ bu API'yi kullanıyor")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == HealthConnectBridge.REQUEST_CODE) deliverHealthPermissions()
        if (requestCode in BackupFiles.REQ_SAVE..BackupFiles.REQ_FOLDER) {
            onFileResult(requestCode, resultCode, data)
        }
    }

    private fun onFileResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val pending = fileResult ?: return
        fileResult = null
        val bytes = pendingBytes
        pendingBytes = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            pending.success(null) // kullanıcı vazgeçti
            return
        }
        hc(pending) {
            withContext(Dispatchers.IO) {
                when (requestCode) {
                    BackupFiles.REQ_SAVE -> {
                        BackupFiles.write(applicationContext, uri, bytes!!)
                        true
                    }
                    BackupFiles.REQ_OPEN -> BackupFiles.read(applicationContext, uri)
                    else -> BackupFiles.keepFolder(this@MainActivity, uri)
                }
            }
        }
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent, fromLaunch = false)
    }

    private fun handleIntent(intent: Intent?, fromLaunch: Boolean) {
        // Health Connect "Bu uygulama verilerimi nasıl kullanıyor?" bağlantısı
        // gizlilik ekranımızı açar (Health Connect bunu zorunlu tutuyor).
        if (intent?.action == ACTION_HC_RATIONALE || intent?.action == Intent.ACTION_VIEW_PERMISSION_USAGE) {
            intent.action = Intent.ACTION_MAIN
            val map = mapOf<String, Any>("type" to "privacy")
            if (fromLaunch) launchAction = map else channel?.invokeMethod("onAction", map)
            return
        }
        val type = intent?.getStringExtra(Notifications.EXTRA_TYPE) ?: return
        intent.removeExtra(Notifications.EXTRA_TYPE) // tekrar işlenmesin
        if (type == "open") return
        val detectedAt = intent.getLongExtra(Notifications.EXTRA_DETECTED_AT, 0)
        val startSteps = intent.getLongExtra(Notifications.EXTRA_START_STEPS, -1)
        Notifications.cancelDetected(applicationContext)
        if (type == "start") Notifications.cancelReminder(applicationContext)
        if (type == "finish" || type == "continue") Notifications.cancelStopPrompt(applicationContext)

        fun deliver(steps: Long) {
            val map = mapOf<String, Any>("type" to type, "detectedAt" to detectedAt, "steps" to steps)
            if (fromLaunch) {
                launchPreparing = false
                val waiting = waitingResult
                if (waiting != null) {
                    waitingResult = null
                    waiting.success(map)
                } else {
                    launchAction = map
                }
            } else {
                channel?.invokeMethod("onAction", map)
            }
        }
        if (type == "start" || type == "detected") {
            if (fromLaunch) launchPreparing = true
            WalkDetection.stepsSinceStart(applicationContext, startSteps) { steps -> deliver(steps) }
        } else {
            deliver(0)
        }
    }

    companion object {
        const val ACTION_HC_RATIONALE = "androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"
    }
}
