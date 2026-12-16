package io.github.inanx12.patika

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import org.json.JSONArray
import java.time.Duration
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.concurrent.TimeUnit

/**
 * Yürüyüş hatırlatmaları. Flutter her durum değişiminde (yürüyüş eklendi,
 * hedef tamamlandı, ayar değişti...) son bilgiyi buraya yazar. İşçi seçilen
 * saatte uyanır; metni o anki duruma göre [Motivation] seçer.
 *
 * Akıllı susma: hedef tamamsa, şu an yürüyorsa, az önce yürüdüyse ya da son
 * bildirimden bu yana çok geçmediyse bildirim gösterilmez.
 */
object Reminders {
    // Eski sürümlerle (akşam seri hatırlatması) aynı dosya ve iş adı: güncelleme
    // sonrası eski iş yenisiyle değiştirilir.
    private const val PREFS = "patika_streak"
    private const val WORK = "patika-streak-reminder"

    private const val QUIET_AFTER_WALK_MS = 90 * 60_000L
    private const val MIN_GAP_MS = 90 * 60_000L
    private const val STALE_MS = 2 * 60 * 60_000L

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun num(v: Any?) = v as? Number

    /** Flutter'dan gelen güncel durum. */
    fun sync(ctx: Context, a: Map<String, Any?>) {
        val slots = JSONArray()
        (a["slots"] as? List<*>)?.forEach { s ->
            val m = s as? Map<*, *> ?: return@forEach
            slots.put(
                org.json.JSONObject()
                    .put("h", num(m["h"])?.toInt() ?: 19)
                    .put("m", num(m["m"])?.toInt() ?: 0)
                    .put("d", num(m["d"])?.toInt() ?: ReminderSlot.ALL_DAYS),
            )
        }
        prefs(ctx).edit()
            .putBoolean("enabled", a["enabled"] == true)
            .putString("slots", slots.toString())
            .putString("name", a["name"] as? String ?: "")
            .putBoolean("streakOn", a["streakOn"] != false)
            .putInt("streak", num(a["streak"])?.toInt() ?: 0)
            .putInt("shields", num(a["shields"])?.toInt() ?: 0)
            .putInt("towardShield", num(a["towardShield"])?.toInt() ?: 0)
            .putString("doneDate", a["doneDate"] as? String)
            .putString("dataDate", a["dataDate"] as? String)
            .putFloat("goalKm", num(a["goalKm"])?.toFloat() ?: 5f)
            .putFloat("todayKm", num(a["todayKm"])?.toFloat() ?: 0f)
            .putBoolean("usesKm", a["usesKm"] != false)
            .putBoolean("usesSteps", a["usesSteps"] == true)
            .putLong("goalSteps", num(a["goalSteps"])?.toLong() ?: 0)
            .putLong("todaySteps", num(a["todaySteps"])?.toLong() ?: -1)
            .putString("lastWalkDate", a["lastWalkDate"] as? String)
            .putLong("lastWalkEnd", num(a["lastWalkEnd"])?.toLong() ?: 0)
            .putFloat("weekKm", num(a["weekKm"])?.toFloat() ?: 0f)
            .putFloat("avgKmh", num(a["avgKmh"])?.toFloat() ?: 4.8f)
            .apply()
        schedule(ctx)
    }

    private fun slots(ctx: Context): List<ReminderSlot> {
        val p = prefs(ctx)
        val raw = p.getString("slots", null)
        if (raw == null) {
            // v1.0.7-1.0.8: tek akşam hatırlatması (uygulama henüz açılmadı).
            return listOf(ReminderSlot(p.getInt("hour", 20), p.getInt("minute", 0)))
        }
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map {
                val o = arr.getJSONObject(it)
                ReminderSlot(o.getInt("h"), o.getInt("m"), o.optInt("d", ReminderSlot.ALL_DAYS))
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    /** Bir sonraki hatırlatma anına kadar bekleyen işi kurar. */
    fun schedule(ctx: Context) {
        val wm = WorkManager.getInstance(ctx)
        val p = prefs(ctx)
        val zone = ZoneId.systemDefault()
        val now = LocalDateTime.now(zone)
        val next = if (p.getBoolean("enabled", false)) ReminderSlots.next(slots(ctx), now) else null
        if (next == null) {
            wm.cancelUniqueWork(WORK)
            p.edit().putLong("nextDue", 0).apply()
            return
        }
        val delay = Duration.between(now, next).toMillis().coerceAtLeast(0)
        p.edit().putLong("nextDue", next.atZone(zone).toInstant().toEpochMilli()).apply()
        val req = OneTimeWorkRequestBuilder<StreakReminderWorker>()
            .setInitialDelay(delay, TimeUnit.MILLISECONDS)
            .build()
        wm.enqueueUniqueWork(WORK, ExistingWorkPolicy.REPLACE, req)
    }

    /** Kayıtlı bilgiden (ve mümkünse canlı adım sayısından) durumu kurar. */
    private suspend fun situation(ctx: Context, now: LocalDateTime): Motivation.Situation {
        val p = prefs(ctx)
        val today = now.toLocalDate()
        val todayKey = today.toString()
        val fresh = p.getString("dataDate", null) == todayKey
        val doneDate = p.getString("doneDate", null)
        val usesSteps = p.getBoolean("usesSteps", false)
        var steps: Long? = null
        if (usesSteps) {
            // Health Connect arka planda okumaya izin vermiyorsa null döner/atar.
            steps = try {
                HealthConnectBridge.todaySteps(ctx)
            } catch (_: Exception) {
                null
            }
            if (steps == null && fresh) steps = p.getLong("todaySteps", -1).takeIf { it >= 0 }
        }
        fun parse(s: String?) = try {
            s?.let { LocalDate.parse(it) }
        } catch (_: Exception) {
            null
        }
        val active = listOfNotNull(parse(p.getString("lastWalkDate", null)), parse(doneDate)).maxOrNull()
        return Motivation.Situation(
            hour = now.hour,
            name = p.getString("name", "") ?: "",
            streakOn = p.getBoolean("streakOn", true),
            // Uygulama dünden beri açılmadıysa kaçırılan günler henüz
            // kapatılmadı: seri sayısı yanlış olabilir.
            streakKnown = fresh || doneDate == todayKey || doneDate == today.minusDays(1).toString(),
            streak = p.getInt("streak", 0),
            shields = p.getInt("shields", 0),
            towardShield = p.getInt("towardShield", 0),
            doneToday = doneDate == todayKey,
            usesKm = p.getBoolean("usesKm", true),
            goalKm = p.getFloat("goalKm", 5f).toDouble(),
            todayKm = if (fresh) p.getFloat("todayKm", 0f).toDouble() else 0.0,
            usesSteps = usesSteps,
            goalSteps = p.getLong("goalSteps", 0),
            todaySteps = steps,
            daysSinceActive = active?.let { ChronoUnit.DAYS.between(it, today).toInt() },
            weekKm = if (fresh) p.getFloat("weekKm", 0f).toDouble() else 0.0,
            avgKmh = p.getFloat("avgKmh", 4.8f).toDouble(),
        )
    }

    private fun recent(ctx: Context) =
        prefs(ctx).getString("recent", "")!!.split(',').filter { it.isNotBlank() }

    private fun show(ctx: Context, m: Motivation.Message) {
        Notifications.showReminder(ctx, m.title, m.body)
        val r = (listOf(m.id) + recent(ctx)).take(4).joinToString(",")
        prefs(ctx).edit()
            .putString("recent", r)
            .putLong("lastShown", System.currentTimeMillis())
            .apply()
    }

    /** Hatırlatma zamanı geldi: gerekiyorsa bildirimi gösterir. */
    suspend fun run(ctx: Context) {
        val p = prefs(ctx)
        if (!p.getBoolean("enabled", false)) return
        val nowMs = System.currentTimeMillis()
        val due = p.getLong("nextDue", 0)
        if (due > 0 && nowMs - due > STALE_MS) return // telefon kapalıydı vs.
        if (WalkDetection.isTracking(ctx)) return // zaten yürüyor
        if (nowMs - p.getLong("lastShown", 0) < MIN_GAP_MS) return
        if (nowMs - p.getLong("lastWalkEnd", 0) < QUIET_AFTER_WALK_MS) return
        val s = situation(ctx, LocalDateTime.now())
        val m = Motivation.compose(s, recent(ctx)) ?: return
        show(ctx, m)
    }

    /**
     * "Örnek bildirim gönder": susma kurallarını atlayıp şu anki duruma göre
     * bir bildirim gösterir. Hedef tamamsa bunu söyleyen bir bildirim çıkar.
     */
    suspend fun test(ctx: Context): String {
        val s = situation(ctx, LocalDateTime.now())
        val m = Motivation.compose(s, recent(ctx))
        if (m == null) {
            Notifications.showReminder(
                ctx,
                "Bugünkü hedefin zaten tamam ✅",
                "Gerçek hatırlatmalar hedefin tamamken susar, seni boşuna rahatsız etmem 🤫",
            )
            return "done"
        }
        show(ctx, m)
        return m.id
    }
}

/** Adı eski sürümlerden kalma: WorkManager'da sırada bekleyen iş bu sınıfı arar. */
class StreakReminderWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        try {
            Reminders.run(applicationContext)
        } finally {
            Reminders.schedule(applicationContext) // sıradaki saat
        }
        return Result.success()
    }
}
