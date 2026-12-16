package io.github.inanx12.patika

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.google.android.gms.location.ActivityTransition
import com.google.android.gms.location.ActivityTransitionResult
import com.google.android.gms.location.DetectedActivity

/**
 * - Activity Recognition geçişlerini alır (yürümeye başladı / bıraktı).
 * - Telefon yeniden başlayınca veya uygulama güncellenince kaydı yeniler
 *   (Google bu kayıtları yeniden başlatmada siler).
 * - "Şimdi değil" bildirim butonunu işler.
 */
class TransitionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_SNOOZE = "io.github.inanx12.patika.SNOOZE"
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                if (WalkDetection.isEnabled(ctx)) WalkDetection.register(ctx)
                StreakReminder.schedule(ctx)
            }

            ACTION_SNOOZE -> WalkDetection.snooze(ctx)

            WalkDetection.ACTION_TRANSITION -> {
                if (!ActivityTransitionResult.hasResult(intent)) return
                val result = ActivityTransitionResult.extractResult(intent) ?: return
                // En son olay belirleyicidir.
                val e = result.transitionEvents.maxByOrNull { it.elapsedRealTimeNanos } ?: return
                val moving = e.activityType == DetectedActivity.WALKING ||
                    e.activityType == DetectedActivity.RUNNING
                if (moving && e.transitionType == ActivityTransition.ACTIVITY_TRANSITION_ENTER) {
                    // Adım sayacını okumak asenkron: alıcıyı canlı tut.
                    val pending = goAsync()
                    WalkDetection.onWalkingStarted(ctx, e.elapsedRealTimeNanos) { pending.finish() }
                } else {
                    // Yürümeyi bıraktı, durdu ya da araca/bisiklete bindi.
                    WalkDetection.onWalkingStopped(ctx)
                }
            }
        }
    }
}
