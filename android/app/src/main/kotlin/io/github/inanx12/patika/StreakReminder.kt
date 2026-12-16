package io.github.inanx12.patika

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.time.Duration
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.concurrent.TimeUnit

/**
 * Akşam seri hatırlatması. Flutter her durum değişiminde (hedef tamamlandı,
 * ayar değişti...) son bilgiyi buraya yazar; işçi belirlenen saatte uyanır,
 * bugün tamamlanmadıysa bildirim gösterir ve ertesi günü planlar.
 */
object StreakReminder {
    private const val PREFS = "patika_streak"
    private const val WORK = "patika-streak-reminder"

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Flutter'dan gelen güncel durum. */
    fun sync(ctx: Context, args: Map<String, Any?>) {
        val enabled = args["enabled"] == true
        prefs(ctx).edit()
            .putBoolean("enabled", enabled)
            .putInt("hour", (args["hour"] as? Number)?.toInt() ?: 20)
            .putInt("minute", (args["minute"] as? Number)?.toInt() ?: 0)
            .putString("doneDate", args["doneDate"] as? String)
            .putInt("streak", (args["streak"] as? Number)?.toInt() ?: 0)
            .putInt("shields", (args["shields"] as? Number)?.toInt() ?: 0)
            .putString("remaining", args["remaining"] as? String)
            .putBoolean("usesSteps", args["usesSteps"] == true)
            .putLong("goalSteps", (args["goalSteps"] as? Number)?.toLong() ?: 0)
            .apply()
        if (enabled) schedule(ctx) else WorkManager.getInstance(ctx).cancelUniqueWork(WORK)
    }

    /** Bir sonraki hatırlatma saatine kadar bekleyen işi kurar. */
    fun schedule(ctx: Context) {
        val p = prefs(ctx)
        if (!p.getBoolean("enabled", false)) return
        val zone = ZoneId.systemDefault()
        val now = LocalDateTime.now(zone)
        var next = now.toLocalDate().atTime(p.getInt("hour", 20), p.getInt("minute", 0))
        if (!next.isAfter(now)) next = next.plusDays(1)
        val delay = Duration.between(now, next).toMillis().coerceAtLeast(0)
        val req = OneTimeWorkRequestBuilder<StreakReminderWorker>()
            .setInitialDelay(delay, TimeUnit.MILLISECONDS)
            .build()
        WorkManager.getInstance(ctx).enqueueUniqueWork(WORK, ExistingWorkPolicy.REPLACE, req)
    }

    /** Hatırlatma zamanı geldi: gerekiyorsa bildirimi gösterir. */
    suspend fun run(ctx: Context) {
        val p = prefs(ctx)
        if (!p.getBoolean("enabled", false)) return
        val today = LocalDate.now().toString() // yyyy-MM-dd
        if (p.getString("doneDate", null) == today) return
        if (WalkDetection.isTracking(ctx)) return // zaten yürüyor
        // Adım hedefi varsa ve Health Connect arka planda okumaya izin
        // veriyorsa, uygulama açılmadan tamamlanmış olabilir: kontrol et.
        if (p.getBoolean("usesSteps", false)) {
            val steps = try {
                HealthConnectBridge.todaySteps(ctx)
            } catch (_: Exception) {
                null // arka planda okuma izni yok; son bilgiyle devam
            }
            if (steps != null && steps >= p.getLong("goalSteps", Long.MAX_VALUE)) return
        }
        Notifications.showStreakReminder(
            ctx,
            streak = p.getInt("streak", 0),
            shields = p.getInt("shields", 0),
            remaining = p.getString("remaining", null),
        )
    }
}

class StreakReminderWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        try {
            StreakReminder.run(applicationContext)
        } finally {
            StreakReminder.schedule(applicationContext) // yarın tekrar
        }
        return Result.success()
    }
}
