package io.github.inanx12.patika

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.Log
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.records.DistanceRecord
import androidx.health.connect.client.records.ElevationGainedRecord
import androidx.health.connect.client.records.ExerciseRoute
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.TotalCaloriesBurnedRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.AggregateGroupByDurationRequest
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.health.connect.client.units.Energy
import androidx.health.connect.client.units.Length
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.Period
import java.time.ZoneId
import java.time.ZoneOffset
import kotlin.reflect.KClass

/**
 * Health Connect köprüsü.
 *
 * - Bitirilen yürüyüşleri egzersiz oturumu (rota dahil), mesafe, kalori ve
 *   tırmanış olarak yazar. Samsung Health, Google Fit vb. buradan okur.
 * - Bugünkü toplam adımı okur (telefon/saat/Samsung Health ne yazdıysa).
 *
 * Adım YAZMIYORUZ: telefonun kendi sayacı zaten yazıyor; bizimki adım
 * uzunluğundan tahmin, yazarsak çift sayım ve yanlış veri riski var.
 */
object HealthConnectBridge {
    private const val TAG = "PatikaHC"
    const val REQUEST_CODE = 4711
    private const val PROVIDER = "com.google.android.apps.healthdata"

    private val writeTypes: List<KClass<out Record>> = listOf(
        ExerciseSessionRecord::class,
        DistanceRecord::class,
        ActiveCaloriesBurnedRecord::class,
        TotalCaloriesBurnedRecord::class,
        ElevationGainedRecord::class,
    )

    val WRITE_PERMISSIONS: Set<String> =
        writeTypes.map { HealthPermission.getWritePermission(it) }.toSet()
    val ROUTE_PERMISSION: String = HealthPermission.PERMISSION_WRITE_EXERCISE_ROUTE
    val STEPS_PERMISSION: String = HealthPermission.getReadPermission(StepsRecord::class)
    val ALL_PERMISSIONS: Set<String> = WRITE_PERMISSIONS + ROUTE_PERMISSION + STEPS_PERMISSION

    /** "available" | "needsUpdate" | "unavailable" */
    fun status(ctx: Context): String = when (HealthConnectClient.getSdkStatus(ctx, PROVIDER)) {
        HealthConnectClient.SDK_AVAILABLE -> "available"
        HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "needsUpdate"
        else -> "unavailable"
    }

    private fun client(ctx: Context): HealthConnectClient? =
        if (status(ctx) == "available") HealthConnectClient.getOrCreate(ctx) else null

    /** Verilmiş izinleri Flutter'ın anlayacağı üç bayrağa çevirir. */
    fun describe(granted: Set<String>): Map<String, Boolean> = mapOf(
        "write" to granted.containsAll(WRITE_PERMISSIONS),
        "route" to granted.contains(ROUTE_PERMISSION),
        "steps" to granted.contains(STEPS_PERMISSION),
    )

    suspend fun granted(ctx: Context): Set<String> =
        client(ctx)?.permissionController?.getGrantedPermissions() ?: emptySet()

    fun permissionIntent(activity: Activity): Intent =
        PermissionController.createRequestPermissionResultContract(PROVIDER)
            .createIntent(activity, ALL_PERMISSIONS)

    suspend fun revokeAll(ctx: Context) {
        client(ctx)?.permissionController?.revokeAllPermissions()
    }

    private fun offset(i: Instant): ZoneOffset = ZoneId.systemDefault().rules.getOffset(i)

    private fun cid(walkId: String, kind: String) = "patika-$walkId-$kind"

    private val device = Device(Device.TYPE_PHONE, Build.MANUFACTURER, Build.MODEL)

    private fun meta(walkId: String, kind: String, version: Long) =
        Metadata.activelyRecorded(device, cid(walkId, kind), version)

    /**
     * Bir yürüyüşü yazar. Aynı yürüyüş tekrar yazılırsa (clientRecordId aynı
     * olduğu için) kopya oluşmaz, kayıt güncellenir.
     */
    suspend fun writeWalk(ctx: Context, w: Map<String, Any?>): Boolean {
        val c = client(ctx) ?: return false
        val granted = c.permissionController.getGrantedPermissions()
        if (!granted.containsAll(WRITE_PERMISSIONS)) return false

        val id = w["id"] as String
        val start = Instant.ofEpochMilli((w["start"] as Number).toLong())
        var end = Instant.ofEpochMilli((w["end"] as Number).toLong())
        if (!end.isAfter(start)) end = start.plusSeconds(1)
        val so = offset(start)
        val eo = offset(end)
        val version = end.toEpochMilli()
        val distance = (w["distanceM"] as Number).toDouble()
        val kcal = (w["kcal"] as Number).toDouble()
        val activeKcal = (w["activeKcal"] as Number).toDouble()
        val gain = (w["elevationGainM"] as Number).toDouble()

        var route: ExerciseRoute? = null
        if (granted.contains(ROUTE_PERMISSION)) {
            @Suppress("UNCHECKED_CAST")
            val pts = (w["points"] as? List<List<Number>>).orEmpty()
            var last = Instant.MIN
            val locations = mutableListOf<ExerciseRoute.Location>()
            for (p in pts) {
                var t = Instant.ofEpochMilli(p[0].toLong())
                if (t.isBefore(start)) t = start
                if (t.isAfter(end)) t = end
                if (!t.isAfter(last)) continue // zaman sıralı ve tekil olmalı
                last = t
                locations += ExerciseRoute.Location(
                    time = t,
                    latitude = p[1].toDouble(),
                    longitude = p[2].toDouble(),
                    altitude = Length.meters(p[3].toDouble()),
                )
            }
            if (locations.size >= 2) route = ExerciseRoute(locations)
        }

        val records = mutableListOf<Record>(
            ExerciseSessionRecord(
                startTime = start, startZoneOffset = so,
                endTime = end, endZoneOffset = eo,
                metadata = meta(id, "session", version),
                exerciseType = ExerciseSessionRecord.EXERCISE_TYPE_WALKING,
                title = "Patika yürüyüşü",
                exerciseRoute = route,
            ),
        )
        if (distance > 0) records += DistanceRecord(
            start, so, end, eo, Length.meters(distance), meta(id, "distance", version),
        )
        if (activeKcal > 0) records += ActiveCaloriesBurnedRecord(
            start, so, end, eo, Energy.kilocalories(activeKcal), meta(id, "active", version),
        )
        if (kcal > 0) records += TotalCaloriesBurnedRecord(
            start, so, end, eo, Energy.kilocalories(kcal), meta(id, "total", version),
        )
        if (gain > 0) records += ElevationGainedRecord(
            start, so, end, eo, Length.meters(gain), meta(id, "elevation", version),
        )
        c.insertRecords(records)
        return true
    }

    /** Patika'nın bu yürüyüş için yazdığı kayıtları siler. */
    suspend fun deleteWalk(ctx: Context, walkId: String): Boolean {
        val c = client(ctx) ?: return false
        val granted = c.permissionController.getGrantedPermissions()
        if (!granted.containsAll(WRITE_PERMISSIONS)) return false
        val kinds = mapOf(
            ExerciseSessionRecord::class to "session",
            DistanceRecord::class to "distance",
            ActiveCaloriesBurnedRecord::class to "active",
            TotalCaloriesBurnedRecord::class to "total",
            ElevationGainedRecord::class to "elevation",
        )
        for ((type, kind) in kinds) {
            try {
                c.deleteRecords(type, emptyList(), listOf(cid(walkId, kind)))
            } catch (e: Exception) {
                Log.w(TAG, "silinemedi: $kind", e)
            }
        }
        return true
    }

    /** Bugün (yerel gece yarısından beri) atılan toplam adım; izin yoksa null. */
    suspend fun todaySteps(ctx: Context): Long? {
        val c = client(ctx) ?: return null
        if (!c.permissionController.getGrantedPermissions().contains(STEPS_PERMISSION)) return null
        val zone = ZoneId.systemDefault()
        val from = LocalDate.now(zone).atStartOfDay(zone).toInstant()
        val res = c.aggregate(
            AggregateRequest(
                metrics = setOf(StepsRecord.COUNT_TOTAL),
                timeRangeFilter = TimeRangeFilter.between(from, Instant.now()),
            ),
        )
        return res[StepsRecord.COUNT_TOTAL] ?: 0L
    }

    /**
     * [fromMs] gününden bugüne her günün toplam adımı: "yyyy-MM-dd" → adım.
     * Seri geçmişini kapatırken kullanılır. İzin yoksa boş döner.
     */
    suspend fun stepsByDay(ctx: Context, fromMs: Long): Map<String, Long> {
        val c = client(ctx) ?: return emptyMap()
        if (!c.permissionController.getGrantedPermissions().contains(STEPS_PERMISSION)) return emptyMap()
        val zone = ZoneId.systemDefault()
        val from = Instant.ofEpochMilli(fromMs).atZone(zone).toLocalDate().atStartOfDay()
        val to = LocalDate.now(zone).plusDays(1).atStartOfDay()
        val groups = c.aggregateGroupByPeriod(
            AggregateGroupByPeriodRequest(
                metrics = setOf(StepsRecord.COUNT_TOTAL),
                timeRangeFilter = TimeRangeFilter.between(from, to),
                timeRangeSlicer = Period.ofDays(1),
            ),
        )
        return groups.associate { g ->
            g.startTime.toLocalDate().toString() to (g.result[StepsRecord.COUNT_TOTAL] ?: 0L)
        }
    }

    /**
     * [fromMs]–[toMs] arasındaki adımlar, [minutes] dakikalık dilimlerle:
     * dilim başlangıcı (ms) → adım. Adımı olmayan dilimler gelmeyebilir.
     * Günlük aktivite grafiği için. İzin yoksa boş döner.
     */
    suspend fun stepsBuckets(ctx: Context, fromMs: Long, toMs: Long, minutes: Long): Map<Long, Long> {
        val c = client(ctx) ?: return emptyMap()
        if (!c.permissionController.getGrantedPermissions().contains(STEPS_PERMISSION)) return emptyMap()
        val to = minOf(toMs, System.currentTimeMillis())
        if (to <= fromMs) return emptyMap()
        val groups = c.aggregateGroupByDuration(
            AggregateGroupByDurationRequest(
                metrics = setOf(StepsRecord.COUNT_TOTAL),
                timeRangeFilter = TimeRangeFilter.between(Instant.ofEpochMilli(fromMs), Instant.ofEpochMilli(to)),
                timeRangeSlicer = Duration.ofMinutes(minutes),
            ),
        )
        return groups.associate { g ->
            g.startTime.toEpochMilli() to (g.result[StepsRecord.COUNT_TOTAL] ?: 0L)
        }
    }

    /**
     * Health Connect'te doğrudan Patika'nın izin sayfasını açar (Android 14+);
     * olmazsa genel Health Connect ayarlarına düşer.
     */
    fun openSettings(activity: Activity): Boolean {
        val candidates = buildList {
            if (Build.VERSION.SDK_INT >= 34) {
                add(Intent("android.health.connect.action.MANAGE_HEALTH_PERMISSIONS")
                    .putExtra(Intent.EXTRA_PACKAGE_NAME, activity.packageName))
                add(HealthConnectClient.getHealthConnectManageDataIntent(activity, PROVIDER))
            }
            add(Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS))
        }
        for (intent in candidates) {
            try {
                activity.startActivity(intent)
                return true
            } catch (e: Exception) {
                Log.w(TAG, "açılamadı: ${intent.action}", e)
            }
        }
        return false
    }

    /** Health Connect yüklü değilse / güncellenmesi gerekiyorsa Play Store'u açar. */
    fun openInstall(activity: Activity): Boolean {
        val uri = "market://details?id=$PROVIDER&url=healthconnect%3A%2F%2Fonboarding"
        return try {
            activity.startActivity(
                Intent(Intent.ACTION_VIEW, Uri.parse(uri)).setPackage("com.android.vending")
                    .putExtra("overlay", true)
                    .putExtra("callerId", activity.packageName),
            )
            true
        } catch (e: Exception) {
            try {
                activity.startActivity(
                    Intent(Intent.ACTION_VIEW,
                        Uri.parse("https://play.google.com/store/apps/details?id=$PROVIDER")),
                )
                true
            } catch (e2: Exception) {
                false
            }
        }
    }
}
