package io.github.inanx12.patika

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.ActivityTransition
import com.google.android.gms.location.ActivityTransitionRequest
import com.google.android.gms.location.DetectedActivity
import java.util.concurrent.TimeUnit

/**
 * Yürüyüş algılama.
 *
 * Akış (iki aşamalı onay, yanlış alarmı azaltmak için):
 *  1. Google Activity Recognition "yürümeye başladı" der → anı ve adım
 *     sayacını not et, [CHECK_DELAY_MIN] dk sonrasına kontrol planla.
 *  2. Kontrolde hâlâ yürüyorsa ve adımlar gerçekten arttıysa → bildirim.
 *  3. "Yürümeyi bıraktı / durdu / araca bindi" → planı ve bildirimi iptal et.
 *
 * Konum KULLANMAZ; yalnızca "Fiziksel aktivite" izni gerekir.
 */
object WalkDetection {
    private const val TAG = "PatikaDetect"
    private const val PREFS = "patika_detection"
    const val ACTION_TRANSITION = "io.github.inanx12.patika.TRANSITION"
    const val WORK_NAME = "patika-walk-check"

    /** Bildirim için en az bu kadar dakika yürümüş olmak gerekir. */
    const val CHECK_DELAY_MIN = 3L

    /** Bu sürede en az bu kadar adım atılmış olmalı (~85 adım/dk). */
    const val MIN_STEPS = 250L

    /** "Şimdi değil" denirse bu kadar süre tekrar sorulmaz. */
    const val SNOOZE_MS = 45 * 60 * 1000L

    /** Bu kadar süre geçtiyse algılama bayatlamıştır (yeniden başlar). */
    const val STALE_MS = 2 * 60 * 60 * 1000L

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isEnabled(ctx: Context) = prefs(ctx).getBoolean("enabled", false)

    fun hasPermission(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.ACTIVITY_RECOGNITION) ==
            PackageManager.PERMISSION_GRANTED

    private fun transitionIntent(ctx: Context): PendingIntent {
        val intent = Intent(ctx, TransitionReceiver::class.java).setAction(ACTION_TRANSITION)
        // Transition API sonucu intent'e eklediği için MUTABLE olmalı.
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
        return PendingIntent.getBroadcast(ctx, 7, intent, flags)
    }

    @SuppressLint("MissingPermission")
    fun register(ctx: Context, onDone: ((Boolean) -> Unit)? = null) {
        if (!hasPermission(ctx)) {
            onDone?.invoke(false)
            return
        }
        val transitions = mutableListOf<ActivityTransition>()
        fun add(type: Int, t: Int) = transitions.add(
            ActivityTransition.Builder().setActivityType(type).setActivityTransition(t).build(),
        )
        for (type in listOf(DetectedActivity.WALKING, DetectedActivity.RUNNING)) {
            add(type, ActivityTransition.ACTIVITY_TRANSITION_ENTER)
            add(type, ActivityTransition.ACTIVITY_TRANSITION_EXIT)
        }
        add(DetectedActivity.STILL, ActivityTransition.ACTIVITY_TRANSITION_ENTER)
        add(DetectedActivity.IN_VEHICLE, ActivityTransition.ACTIVITY_TRANSITION_ENTER)
        add(DetectedActivity.ON_BICYCLE, ActivityTransition.ACTIVITY_TRANSITION_ENTER)

        try {
            ActivityRecognition.getClient(ctx)
                .requestActivityTransitionUpdates(ActivityTransitionRequest(transitions), transitionIntent(ctx))
                .addOnSuccessListener { onDone?.invoke(true) }
                .addOnFailureListener {
                    Log.w(TAG, "register failed", it)
                    onDone?.invoke(false)
                }
        } catch (e: Exception) {
            Log.w(TAG, "register error", e)
            onDone?.invoke(false)
        }
    }

    fun enable(ctx: Context, onDone: (Boolean) -> Unit) {
        register(ctx) { ok ->
            prefs(ctx).edit().putBoolean("enabled", ok).apply()
            onDone(ok)
        }
    }

    @SuppressLint("MissingPermission")
    fun disable(ctx: Context) {
        prefs(ctx).edit().putBoolean("enabled", false).apply()
        try {
            if (hasPermission(ctx)) {
                ActivityRecognition.getClient(ctx).removeActivityTransitionUpdates(transitionIntent(ctx))
            }
        } catch (_: Exception) {
        }
        onWalkingStopped(ctx)
    }

    // ------------------------------------------------------------------
    // Takip durumu (uygulama zaten kayıt yapıyorsa sormayız)
    // ------------------------------------------------------------------

    fun setTracking(ctx: Context, active: Boolean) {
        prefs(ctx).edit().putBoolean("tracking", active).apply()
        if (active) onWalkingStopped(ctx)
    }

    private fun isTracking(ctx: Context) = prefs(ctx).getBoolean("tracking", false)

    fun snooze(ctx: Context) {
        prefs(ctx).edit().putLong("snoozeUntil", System.currentTimeMillis() + SNOOZE_MS).apply()
        onWalkingStopped(ctx)
    }

    // ------------------------------------------------------------------
    // Olaylar
    // ------------------------------------------------------------------

    /** [eventElapsedNanos]: olayın SystemClock.elapsedRealtimeNanos değeri. */
    fun onWalkingStarted(ctx: Context, eventElapsedNanos: Long, done: () -> Unit) {
        val p = prefs(ctx)
        val now = System.currentTimeMillis()
        if (!isEnabled(ctx) || isTracking(ctx) || now < p.getLong("snoozeUntil", 0)) {
            done(); return
        }
        val existing = p.getLong("walkStart", 0)
        if (existing > 0 && now - existing < STALE_MS) {
            done(); return // zaten takipteyiz
        }
        val agoMs = (SystemClock.elapsedRealtimeNanos() - eventElapsedNanos) / 1_000_000
        val start = now - agoMs.coerceIn(0, 10 * 60 * 1000)
        readStepCounter(ctx) { steps ->
            p.edit()
                .putLong("walkStart", start)
                .putLong("startSteps", steps)
                .putBoolean("notified", false)
                .apply()
            scheduleCheck(ctx, CHECK_DELAY_MIN)
            Log.i(TAG, "walking started at $start, steps=$steps")
            done()
        }
    }

    fun onWalkingStopped(ctx: Context) {
        prefs(ctx).edit().remove("walkStart").remove("startSteps").remove("notified").apply()
        WorkManager.getInstance(ctx).cancelUniqueWork(WORK_NAME)
        Notifications.cancelDetected(ctx)
    }

    fun scheduleCheck(ctx: Context, delayMin: Long) {
        val req = OneTimeWorkRequestBuilder<WalkCheckWorker>()
            .setInitialDelay(delayMin, TimeUnit.MINUTES)
            .build()
        WorkManager.getInstance(ctx).enqueueUniqueWork(WORK_NAME, ExistingWorkPolicy.REPLACE, req)
    }

    /**
     * Planlanan kontrol: hâlâ yürüyor mu, adımlar arttı mı?
     * Dönüş: true = bildirim gösterildi.
     */
    fun runCheck(ctx: Context, stepsNow: Long): Boolean {
        val p = prefs(ctx)
        val start = p.getLong("walkStart", 0)
        if (start == 0L || isTracking(ctx) || p.getBoolean("notified", false)) return false
        val now = System.currentTimeMillis()
        if (now - start > STALE_MS) {
            onWalkingStopped(ctx); return false
        }
        val startSteps = p.getLong("startSteps", -1)
        val delta = if (startSteps >= 0 && stepsNow >= 0) stepsNow - startSteps else -1
        val walkedMin = (now - start) / 60000.0
        val enough = delta < 0 /* adım sayacı yok: aktiviteye güven */ ||
            delta >= MIN_STEPS * (walkedMin / CHECK_DELAY_MIN).coerceAtMost(1.0)
        if (!enough) {
            // Belki yavaş başladı; 15 dakikaya kadar tekrar bak.
            if (walkedMin < 15) scheduleCheck(ctx, 2)
            return false
        }
        p.edit().putBoolean("notified", true).apply()
        Notifications.showDetected(ctx, start, if (delta < 0) 0 else delta)
        return true
    }

    /** Uygulama "Başlat" ile açılınca: algılamadan bu yana atılan adımlar. */
    fun stepsSinceStart(ctx: Context, startSteps: Long, cb: (Long) -> Unit) {
        if (startSteps < 0) { cb(0); return }
        readStepCounter(ctx) { now -> cb(if (now >= startSteps) now - startSteps else 0) }
    }

    fun startSteps(ctx: Context) = prefs(ctx).getLong("startSteps", -1)

    /**
     * Telefon açıldığından beri toplam adım (TYPE_STEP_COUNTER). Sensör yoksa
     * ya da 3 sn içinde cevap gelmezse -1.
     */
    fun readStepCounter(ctx: Context, cb: (Long) -> Unit) {
        if (!hasPermission(ctx)) { cb(-1); return }
        val sm = ctx.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        val sensor = sm?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        if (sm == null || sensor == null) { cb(-1); return }
        val handler = Handler(Looper.getMainLooper())
        var finished = false
        lateinit var listener: SensorEventListener
        fun finish(v: Long) {
            if (finished) return
            finished = true
            sm.unregisterListener(listener)
            cb(v)
        }
        listener = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) = finish(e.values[0].toLong())
            override fun onAccuracyChanged(s: Sensor?, a: Int) {}
        }
        sm.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_FASTEST, 0, handler)
        handler.postDelayed({ finish(-1) }, 3000)
    }
}
