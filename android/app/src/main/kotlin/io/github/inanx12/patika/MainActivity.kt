package io.github.inanx12.patika

import android.content.Intent
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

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
                        @Suppress("DEPRECATION")
                        startActivityForResult(
                            HealthConnectBridge.permissionIntent(this),
                            HealthConnectBridge.REQUEST_CODE,
                        )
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
                "hcOpenSettings" -> result.success(HealthConnectBridge.openSettings(this))
                "hcOpenInstall" -> result.success(HealthConnectBridge.openInstall(this))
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

    @Deprecated("FlutterActivity hâlâ bu API'yi kullanıyor")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != HealthConnectBridge.REQUEST_CODE) return
        val pending = permissionResult ?: return
        permissionResult = null
        hc(pending) {
            // Sonuç yalnızca bu seferkileri içerir; önceden verilmişleri de katmak için
            // gerçek durumu Health Connect'ten tekrar soruyoruz.
            HealthConnectBridge.parsePermissionResult(resultCode, data)
            HealthConnectBridge.describe(HealthConnectBridge.granted(applicationContext))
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
