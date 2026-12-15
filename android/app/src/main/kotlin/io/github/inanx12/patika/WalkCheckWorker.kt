package io.github.inanx12.patika

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/** Yürüme başladıktan birkaç dakika sonra çalışan doğrulama işi. */
class WalkCheckWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        val steps = suspendCancellableCoroutine { cont ->
            WalkDetection.readStepCounter(applicationContext) { v ->
                if (cont.isActive) cont.resume(v)
            }
        }
        WalkDetection.runCheck(applicationContext, steps)
        return Result.success()
    }
}
