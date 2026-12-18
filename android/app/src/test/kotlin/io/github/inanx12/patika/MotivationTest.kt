package io.github.inanx12.patika

import io.github.inanx12.patika.Motivation.Kind
import io.github.inanx12.patika.Motivation.Situation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime
import kotlin.random.Random

class MotivationTest {
    private val base = Situation(hour = 19, name = "İnan", goalKm = 5.0)

    @Test
    fun hedefTamamsaSusar() {
        assertNull(Motivation.compose(base.copy(doneToday = true)))
        assertNull(Motivation.compose(base.copy(todayKm = 5.2)))
        assertNull(
            Motivation.compose(
                base.copy(usesSteps = true, goalSteps = 8000, todaySteps = 8100),
            ),
        )
    }

    @Test
    fun yalnizcaAdimHedefiVarkenKmSayilmaz() {
        val s = base.copy(usesKm = false, todayKm = 9.0, usesSteps = true, goalSteps = 8000, todaySteps = 1000)
        assertFalse(s.goalMet)
        assertEquals("7.000 adım", Motivation.leftText(s))
    }

    @Test
    fun oncelikSirasi() {
        // Hedefin %60'ı geçildiyse "az kaldı" her şeyden önce gelir.
        assertEquals(Kind.CLOSE, Motivation.kind(base.copy(todayKm = 3.5, streak = 9)))
        // Seri var: akşam tehlike, gündüz sürdür.
        assertEquals(Kind.RISK, Motivation.kind(base.copy(streak = 9)))
        assertEquals(Kind.KEEP, Motivation.kind(base.copy(hour = 9, streak = 9)))
        // Uzun ara.
        assertEquals(Kind.COMEBACK, Motivation.kind(base.copy(daysSinceActive = 4)))
        // Seri açık ama sıfır: yeni seri.
        assertEquals(Kind.START, Motivation.kind(base.copy(daysSinceActive = 1)))
        // Seri kapalı: günün saatine göre.
        val off = base.copy(streakOn = false, streak = 9)
        assertEquals(Kind.MORNING, Motivation.kind(off.copy(hour = 8)))
        assertEquals(Kind.MIDDAY, Motivation.kind(off.copy(hour = 13)))
        assertEquals(Kind.EVENING, Motivation.kind(off.copy(hour = 20)))
    }

    @Test
    fun guncelOlmayanSeriyeGuvenmez() {
        // Uygulama günlerdir açılmadı: "12 günlük serin" demek yanlış olabilir.
        val s = base.copy(streak = 12, streakKnown = false)
        assertEquals(Kind.EVENING, Motivation.kind(s))
        assertEquals(Kind.COMEBACK, Motivation.kind(s.copy(daysSinceActive = 5)))
    }

    @Test
    fun metinlerDolduruluyor() {
        val s = base.copy(
            streak = 12, shields = 1, towardShield = 5, todayKm = 2.9,
            usesSteps = true, goalSteps = 8000, todaySteps = 6240,
            daysSinceActive = 4, weekKm = 18.4, avgKmh = 5.0,
        )
        for (k in Kind.values()) {
            for (m in Motivation.renderAll(k, s)) {
                val text = m.title + " " + m.body
                assertFalse("${m.id}: $text", text.contains('{') || text.contains('}'))
                assertTrue("${m.id} çok uzun: ${m.body}", m.body.length <= 140)
                // Başlık tek satır: uzunsa telefonda "…" ile kesilir.
                assertTrue("${m.id} başlığı uzun: ${m.title}", m.title.length <= 34)
            }
        }
        assertEquals("2,1 km ya da 1.760 adım", Motivation.leftText(s))
        val keep = Motivation.renderAll(Kind.KEEP, s).first { it.id == "keep1" }
        assertEquals("Seri 12 gün, sırada 13. gün 🔥", keep.title)
        val back = Motivation.renderAll(Kind.COMEBACK, s).first { it.id == "back1" }
        assertEquals("Seni özledik İnan 👋", back.title)
        val noName = Motivation.renderAll(Kind.COMEBACK, s.copy(name = "")).first { it.id == "back1" }
        assertEquals("Seni özledik 👋", noName.title)
    }

    @Test
    fun sureKisiselHizaGore() {
        // 2,5 km kaldı, 5 km/sa → 30 dk.
        assertEquals("30 dakikalık", Motivation.minutesText(base.copy(todayKm = 2.5, avgKmh = 5.0)))
        // 5 dakikaya yuvarlanır, en az 10 dk.
        assertEquals("10 dakikalık", Motivation.minutesText(base.copy(todayKm = 4.9)))
        // Adım daha yakınsa ona göre: 1350 adım ≈ 1 km ≈ 12 dk → 15.
        val s = base.copy(usesSteps = true, goalSteps = 8000, todaySteps = 6650, avgKmh = 5.0)
        assertEquals("15 dakikalık", Motivation.minutesText(s))
    }

    @Test
    fun sonGosterilenlerTekrarlanmaz() {
        val s = base.copy(streak = 4)
        val all = Motivation.renderAll(Kind.RISK, s).map { it.id }
        val recent = all.dropLast(1)
        repeat(20) {
            assertEquals(all.last(), Motivation.compose(s, recent, Random(it))!!.id)
        }
        // Hepsi yakın zamanda gösterildiyse yine de bir şey seçilir.
        assertTrue(Motivation.compose(s, all)!!.id in all)
    }

    @Test
    fun kalkanMetniSadeceKalkanVarken() {
        val ids = Motivation.renderAll(Kind.RISK, base.copy(streak = 4, shields = 0)).map { it.id }
        assertFalse("risk5" in ids)
        val ids2 = Motivation.renderAll(Kind.KEEP, base.copy(streak = 4, shields = 3, towardShield = 5)).map { it.id }
        assertFalse("keep4" in ids2) // kalkanlar dolu
    }

    @Test
    fun kimliklerBenzersiz() {
        val ids = Motivation.allIds()
        assertEquals(ids.size, ids.toSet().size)
    }
}

class ReminderSlotsTest {
    // 2026-12-16 Çarşamba
    private val wed1800 = LocalDateTime.of(2026, 12, 16, 18, 0)

    @Test
    fun ayniGunSonrakiSaat() {
        val slots = listOf(ReminderSlot(9, 0), ReminderSlot(19, 30))
        assertEquals(LocalDateTime.of(2026, 12, 16, 19, 30), ReminderSlots.next(slots, wed1800))
    }

    @Test
    fun saatGectiyseYarin() {
        val slots = listOf(ReminderSlot(9, 0))
        assertEquals(LocalDateTime.of(2026, 12, 17, 9, 0), ReminderSlots.next(slots, wed1800))
        // Tam o an: bir sonrakine geç (aynı bildirimi iki kez gösterme).
        assertEquals(
            LocalDateTime.of(2026, 12, 17, 9, 0),
            ReminderSlots.next(slots, LocalDateTime.of(2026, 12, 16, 9, 0)),
        )
    }

    @Test
    fun gunSecimiGozetilir() {
        // Sadece hafta sonu (Cmt bit5, Paz bit6).
        val weekend = listOf(ReminderSlot(10, 0, (1 shl 5) or (1 shl 6)))
        assertEquals(LocalDateTime.of(2026, 12, 19, 10, 0), ReminderSlots.next(weekend, wed1800))
        // Sadece Çarşamba, saat geçti: bir hafta sonra.
        val wed = listOf(ReminderSlot(8, 0, 1 shl 2))
        assertEquals(LocalDateTime.of(2026, 12, 23, 8, 0), ReminderSlots.next(wed, wed1800))
    }

    @Test
    fun bosVeyaGunsuzSlotYok() {
        assertNull(ReminderSlots.next(emptyList(), wed1800))
        assertNull(ReminderSlots.next(listOf(ReminderSlot(9, 0, 0)), wed1800))
        assertNotEquals(null, ReminderSlots.next(listOf(ReminderSlot(23, 59)), wed1800))
    }
}
