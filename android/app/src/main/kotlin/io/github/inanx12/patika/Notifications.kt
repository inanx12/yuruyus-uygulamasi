package io.github.inanx12.patika

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/** Patika'nın kendi bildirimleri (takip bildirimi hariç, o geolocator'da). */
object Notifications {
    private const val CH_DETECT = "walk_detection"
    private const val CH_STOP = "walk_stop"
    private const val CH_STREAK = "streak"
    private const val ID_STREAK = 4103
    private const val ID_DETECT = 4101
    private const val ID_STOP = 4102
    private const val BRAND = 0xFF22C55E.toInt()

    const val EXTRA_TYPE = "patika_action"
    const val EXTRA_DETECTED_AT = "patika_detected_at"
    const val EXTRA_START_STEPS = "patika_start_steps"

    private fun ensureChannels(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CH_DETECT, "Yürüyüş algılama", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Yürümeye başladığında kaydetmeyi önerir"
            },
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_STOP, "Yürüyüş bitirme", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Uzun süre durduğunda yürüyüşü bitirmeyi önerir"
            },
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_STREAK, "Seri hatırlatması", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Akşam, günlük hedefin tamamlanmadıysa hatırlatır"
            },
        )
    }

    private fun activityIntent(ctx: Context, type: String, req: Int, detectedAt: Long = 0, startSteps: Long = -1): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(EXTRA_TYPE, type)
            .putExtra(EXTRA_DETECTED_AT, detectedAt)
            .putExtra(EXTRA_START_STEPS, startSteps)
        return PendingIntent.getActivity(
            ctx, req, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun post(ctx: Context, id: Int, b: NotificationCompat.Builder) {
        try {
            NotificationManagerCompat.from(ctx).notify(id, b.build())
        } catch (_: SecurityException) {
            // Bildirim izni yok.
        }
    }

    fun showDetected(ctx: Context, startedAt: Long, steps: Long) {
        ensureChannels(ctx)
        val min = ((System.currentTimeMillis() - startedAt) / 60000).coerceAtLeast(1)
        val detail = if (steps > 0) "$min dakikadır yürüyorsun · $steps adım" else "$min dakikadır yürüyorsun"
        val startSteps = WalkDetection.startSteps(ctx)
        val snooze = PendingIntent.getBroadcast(
            ctx, 31,
            Intent(ctx, TransitionReceiver::class.java).setAction(TransitionReceiver.ACTION_SNOOZE),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = NotificationCompat.Builder(ctx, CH_DETECT)
            .setSmallIcon(R.drawable.ic_stat_walk)
            .setColor(BRAND)
            .setContentTitle("Yürüyüşe çıktın gibi görünüyor 🚶")
            .setContentText("$detail. Kaydetmeye başlayayım mı?")
            .setStyle(
                NotificationCompat.BigTextStyle().bigText(
                    "$detail. Kaydetmeye başlayayım mı? Şimdiye kadar yürüdüğün kısmı da eklerim.",
                ),
            )
            .setCategory(NotificationCompat.CATEGORY_RECOMMENDATION)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setWhen(startedAt)
            .setUsesChronometer(true)
            .setContentIntent(activityIntent(ctx, "detected", 21, startedAt, startSteps))
            .addAction(0, "▶ Başlat", activityIntent(ctx, "start", 22, startedAt, startSteps))
            .addAction(0, "Şimdi değil", snooze)
        post(ctx, ID_DETECT, b)
    }

    fun cancelDetected(ctx: Context) = NotificationManagerCompat.from(ctx).cancel(ID_DETECT)

    fun showStopPrompt(ctx: Context) {
        ensureChannels(ctx)
        val b = NotificationCompat.Builder(ctx, CH_STOP)
            .setSmallIcon(R.drawable.ic_stat_walk)
            .setColor(BRAND)
            .setContentTitle("Durdun gibi görünüyor ⏸")
            .setContentText("Yürüyüşü bitirip kaydedeyim mi?")
            .setStyle(
                NotificationCompat.BigTextStyle().bigText(
                    "3 dakikadır hareket etmiyorsun. Yürüyüşü bitirip kaydedeyim mi? " +
                        "Cevap vermezsen birkaç dakika içinde kendim kaydedeceğim.",
                ),
            )
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(activityIntent(ctx, "open", 41))
            .addAction(0, "■ Bitir", activityIntent(ctx, "finish", 42))
            .addAction(0, "Devam ediyorum", activityIntent(ctx, "continue", 43))
        post(ctx, ID_STOP, b)
    }

    fun showStreakReminder(ctx: Context, streak: Int, shields: Int, remaining: String?) {
        ensureChannels(ctx)
        val title = if (streak > 0) "🔥 $streak günlük serin tehlikede" else "Bugün yeni bir seri başlat 🔥"
        val left = if (remaining.isNullOrBlank()) "Bugünkü hedefin henüz tamamlanmadı." else "Hedefe $remaining kaldı."
        val tail = when {
            streak > 0 && shields > 0 -> " Kalkanın var ama boşa harcama 😉"
            streak > 0 -> " Kısa bir yürüyüş zinciri korur!"
            else -> " Kısa bir yürüyüş yeter!"
        }
        val b = NotificationCompat.Builder(ctx, CH_STREAK)
            .setSmallIcon(R.drawable.ic_stat_walk)
            .setColor(BRAND)
            .setContentTitle(title)
            .setContentText(left + tail)
            .setStyle(NotificationCompat.BigTextStyle().bigText(left + tail))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(activityIntent(ctx, "open", 51))
        post(ctx, ID_STREAK, b)
    }

    fun cancelStreakReminder(ctx: Context) = NotificationManagerCompat.from(ctx).cancel(ID_STREAK)

    fun cancelStopPrompt(ctx: Context) = NotificationManagerCompat.from(ctx).cancel(ID_STOP)
}
