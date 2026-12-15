package io.github.inanx12.patika

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** Uygulama bir bildirimle açıldıysa, Flutter alana kadar burada bekler. */
    private var launchAction: Map<String, Any>? = null

    /** Açılış eylemi hâlâ hazırlanıyor (adım sayacı okunuyor). */
    private var launchPreparing = false

    /** Flutter eylemi istedi ama henüz hazır değildi. */
    private var waitingResult: MethodChannel.Result? = null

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

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent, fromLaunch = false)
    }

    private fun handleIntent(intent: Intent?, fromLaunch: Boolean) {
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
}
