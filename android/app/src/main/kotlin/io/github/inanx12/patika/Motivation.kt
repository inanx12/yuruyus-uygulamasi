package io.github.inanx12.patika

import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt
import kotlin.random.Random

/**
 * Hatırlatma bildirimlerinin metnini, kullanıcının o anki durumuna göre
 * seçer. Android'e bağımlı değildir (JVM birim testleri: MotivationTest).
 *
 * Kurallar:
 *  - Hedef bugün tamamsa bildirim yok ([compose] null döner).
 *  - Önce en "kişisel" durum seçilir: hedefe az kaldı → seri tehlikede →
 *    seriyi sürdür → uzun ara → yeni seri → günün saatine göre genel.
 *  - Son kullanılan birkaç metin tekrar edilmez.
 */
object Motivation {

    data class Situation(
        /** Bildirimin saati (0-23); sabah/öğle/akşam tonunu belirler. */
        val hour: Int,
        val name: String = "",
        val streakOn: Boolean = true,
        /** Seri bilgisi güncel mi? (Uygulama günlerdir açılmadıysa değil.) */
        val streakKnown: Boolean = true,
        val streak: Int = 0,
        val shields: Int = 0,
        /** Sıradaki kalkana doğru biriken gün (0-6). */
        val towardShield: Int = 0,
        val maxShields: Int = 3,
        val doneToday: Boolean = false,
        val usesKm: Boolean = true,
        val goalKm: Double = 5.0,
        val todayKm: Double = 0.0,
        val usesSteps: Boolean = false,
        val goalSteps: Long = 0,
        /** Bugünkü adım; bilinmiyorsa null. */
        val todaySteps: Long? = null,
        /** Son yürüyüş/tamamlanan günden bu yana gün; hiç yoksa null. */
        val daysSinceActive: Int? = null,
        val weekKm: Double = 0.0,
        val avgKmh: Double = 4.8,
    ) {
        val remainingKm: Double get() = max(0.0, goalKm - todayKm)
        val remainingSteps: Long? get() = todaySteps?.let { max(0L, goalSteps - it) }

        val stepsKnown: Boolean get() = usesSteps && todaySteps != null

        /** 0..1, uygulanan hedeflerden en ileride olanı. */
        val progress: Double
            get() {
                var p = 0.0
                if (usesKm && goalKm > 0) p = max(p, todayKm / goalKm)
                if (stepsKnown && goalSteps > 0) p = max(p, todaySteps!!.toDouble() / goalSteps)
                return p.coerceIn(0.0, 1.0)
            }

        val goalMet: Boolean
            get() = doneToday || progress >= 1.0
    }

    data class Message(val id: String, val title: String, val body: String)

    enum class Kind { CLOSE, RISK, KEEP, COMEBACK, START, MORNING, MIDDAY, EVENING }

    private class Template(
        val id: String,
        val title: String,
        val body: String,
        val ok: (Situation) -> Boolean = { true },
    )

    private val templates: Map<Kind, List<Template>> = mapOf(
        Kind.CLOSE to listOf(
            Template("close1", "Az kaldı! 🏁", "Hedefe sadece {left} kaldı. {min} bir tur ve bugün tamam ✅"),
            Template("close2", "Bitiş çizgisi göründü 👀", "{left} daha yürürsen bugünkü hedef cepte. Bırakmak yok!"),
            Template("close3", "Son düzlük 💪", "Yolun çoğunu yürüdün, kalan {left}. Hadi yapalım şunu."),
            Template("close4", "{pct} tamam 🔥", "Kalan {left} için {min} bir yürüyüş yeter."),
        ),
        Kind.RISK to listOf(
            Template("risk1", "🔥 {streak} günlük serin seni bekliyor", "Bugün hedef henüz tamam değil. {min} bir tur zinciri korur, sonra keyfine bak 😌"),
            Template("risk2", "Seri alarmı 🚨", "{streak} gündür bırakmadın, bugün mü bırakacaksın? Hedefe {left} kaldı."),
            Template("risk3", "Bir tur atmak ister misin? 🌙", "{streak} günlük seri, {min} bir yürüyüşe bakıyor. Ayakkabılar kapıda 👟"),
            Template("risk4", "{streak} gün emek var bu seride 💪", "Bugünü de ekleyelim mi? Hedefe {left} kaldı."),
            Template("risk5", "Kalkanın var ama… 🛡️", "Kalkan seriyi kurtarır, ama asıl şampiyon seriyi yürüyerek korur 😉 Hedefe {left} kaldı.") { it.shields > 0 },
        ),
        Kind.KEEP to listOf(
            Template("keep1", "Seri {streak} gün, sırada {next}. gün 🔥", "Bugünün hedefi {left}. Erken halledersen akşam rahat 😎"),
            Template("keep2", "Zincir büyüyor ⛓️", "{streak} gün üst üste! Bugün de {min} bir yürüyüşle devam edelim mi?"),
            Template("keep3", "Bugün {next}. gün olsun mu? 🔥", "Hava almak, kafa dağıtmak, seriyi uzatmak: tek yürüyüşte üçü birden."),
            Template("keep4", "Kalkana {toShield} gün 🛡️", "7 gün üst üste = 1 kalkan. Bugün hedefi tamamla, kalkana yaklaş 👍") {
                it.shields < it.maxShields && it.towardShield >= 3
            },
        ),
        Kind.COMEBACK to listOf(
            Template("back1", "Seni özledik{name} 👋", "Son yürüyüşün {days} gün önceydi. Kısa bir turla yeniden başlamaya ne dersin?"),
            Template("back2", "Yeniden başlamak en zoru… 💚", "…ama sadece ilk 5 dakikası. Sonrası kendiliğinden geliyor, söz 🙂"),
            Template("back3", "Patika tozlandı 🧹", "{days} gündür yürüyüş yok. 15 dakikalık bir turla tozunu alalım mı?"),
            Template("back4", "Bugün iyi bir gün 🌤️", "Mükemmel bir başlangıca gerek yok, sadece bir başlangıç yeter. Kısa bir tur atmak ister misin?"),
        ),
        Kind.START to listOf(
            Template("start1", "Yeni seri, ilk gün 🔥", "Bugün hedefini tamamla, zincirin ilk halkası hazır. {left} yeter."),
            Template("start2", "1 günlük seri de seridir 😄", "Başlatalım mı? {min} bir yürüyüş yeter."),
            Template("start3", "Sıfırdan başlamak güzeldir 🌱", "Bugün {left} yürü, yarın 2. gün olsun. Gerisi gelir."),
        ),
        Kind.MORNING to listOf(
            Template("morn1", "Günaydın{name} ☀️", "Güne kısa bir yürüyüşle başlamak kahveden iyi uyandırır ☕ Bugünkü hedef: {left}."),
            Template("morn2", "Sabah turu? 🌅", "Sabah yürüyüşü güne enerjiyle başlatır. {min} bir tur yeter."),
            Template("morn3", "Bugünün planı hazır 📋", "Hedef {left}. Sabahtan biraz halledersen akşam sana kalır."),
        ),
        Kind.MIDDAY to listOf(
            Template("mid1", "Mola vakti 🚶", "Biraz kalk, bacakları aç. Kısa bir yürüyüş öğleden sonrayı kurtarır."),
            Template("mid2", "Ekrandan bir nefes 🌿", "Gözlerin de ayakların da mola istiyor. Kısa bir tur?"),
            Template("mid3", "Öğle yürüyüşü? 🥪", "Yemekten sonra 15 dakika yürümek sindirime de iyi gelir. Hedefe {left} kaldı."),
            Template("week1", "Bu hafta {week} 📈", "Son 7 günde {week} yürüdün. Bugün de ekleyelim mi?") { it.weekKm >= 1.0 },
        ),
        Kind.EVENING to listOf(
            Template("eve1", "Akşam turu? 🌆", "Günün stresini yürüyerek atmak gibisi yok. Hedefe {left} kaldı."),
            Template("eve2", "Gün bitmeden 👟", "{min} bir yürüyüş, ardından iyi bir uyku. Anlaştık mı? 🤝"),
            Template("eve3", "Bugünün hedefi hâlâ açık 🎯", "{left} kaldı. Kulaklığı tak, en sevdiğin listeyi aç, çık 🎧"),
            Template("week2", "Bu hafta {week} 📈", "Son 7 günde {week} yürüdün. Bugünü de listeye ekleyelim mi?") { it.weekKm >= 1.0 },
        ),
    )

    /** Hangi tür mesajın uygun olduğunu seçer (öncelik sırasıyla). */
    fun kind(s: Situation): Kind? {
        if (s.goalMet) return null
        if (s.progress >= 0.6) return Kind.CLOSE
        val streak = s.streakOn && s.streakKnown
        if (streak && s.streak > 0) return if (s.hour >= 18) Kind.RISK else Kind.KEEP
        val days = s.daysSinceActive
        if (days != null && days >= 3) return Kind.COMEBACK
        if (streak) return Kind.START
        return when {
            s.hour < 11 -> Kind.MORNING
            s.hour < 17 -> Kind.MIDDAY
            else -> Kind.EVENING
        }
    }

    /**
     * Bildirimi üretir; gösterilmemesi gerekiyorsa null.
     * [recent]: son gösterilen metinlerin kimlikleri (tekrarı önlemek için).
     */
    fun compose(s: Situation, recent: List<String> = emptyList(), rnd: Random = Random.Default): Message? {
        val k = kind(s) ?: return null
        val pool = templates.getValue(k).filter { it.ok(s) }
        val fresh = pool.filter { it.id !in recent }.ifEmpty { pool }
        val t = fresh[rnd.nextInt(fresh.size)]
        return Message(t.id, fill(t.title, s), fill(t.body, s))
    }

    /** Bütün şablon kimlikleri (test için). */
    fun allIds(): List<String> = templates.values.flatten().map { it.id }

    /** Bir türün bütün metinleri bu durumla doldurulmuş hâlde (test için). */
    fun renderAll(kind: Kind, s: Situation): List<Message> =
        templates.getValue(kind).filter { it.ok(s) }.map { Message(it.id, fill(it.title, s), fill(it.body, s)) }

    private val tr = Locale.forLanguageTag("tr-TR")
    private val km1 = DecimalFormat("0.0", DecimalFormatSymbols(tr))
    private val thousands = DecimalFormat("#,##0", DecimalFormatSymbols(tr))

    fun formatKm(km: Double): String = "${km1.format(km)} km"

    fun formatSteps(steps: Long): String = "${thousands.format(steps)} adım"

    /** "2,1 km", "1.760 adım" ya da "2,1 km ya da 1.760 adım". */
    fun leftText(s: Situation): String {
        val km = if (s.usesKm) formatKm(s.remainingKm) else null
        val steps = if (s.stepsKnown) formatSteps(s.remainingSteps!!) else null
        return when {
            km != null && steps != null -> "$km ya da ${steps}"
            steps != null -> steps
            km != null -> km
            s.usesSteps -> formatSteps(s.goalSteps) // adım bilinmiyor: tüm hedef
            else -> formatKm(s.goalKm)
        }
    }

    /** Kalan mesafeyi kişisel hızla yürümek kaç dakika sürer ("25 dakikalık"). */
    fun minutesText(s: Situation): String {
        val speed = s.avgKmh.coerceIn(3.0, 7.0)
        var km = if (s.usesKm) s.remainingKm else Double.MAX_VALUE
        if (s.stepsKnown) km = minOf(km, s.remainingSteps!! / 1350.0) // ~1350 adım/km
        if (km == Double.MAX_VALUE) km = s.goalSteps / 1350.0
        val raw = km / speed * 60
        val min = (ceil(raw / 5.0) * 5).roundToInt().coerceIn(10, 90)
        return "$min dakikalık"
    }

    private fun fill(text: String, s: Situation): String {
        if (!text.contains('{')) return text
        val toShield = 7 - s.towardShield
        return text
            .replace("{left}", leftText(s))
            .replace("{min}", minutesText(s))
            .replace("{pct}", "%${(s.progress * 100).toInt()}")
            .replace("{streak}", s.streak.toString())
            .replace("{next}", (s.streak + 1).toString())
            .replace("{toShield}", toShield.toString())
            .replace("{days}", (s.daysSinceActive ?: 0).toString())
            .replace("{week}", formatKm(s.weekKm))
            .replace("{name}", if (s.name.isBlank()) "" else " ${s.name.trim()}")
    }
}
