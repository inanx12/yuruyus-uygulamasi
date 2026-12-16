package io.github.inanx12.patika

import java.time.LocalDateTime

/** Bir hatırlatma saati. [days]: bit0 = Pazartesi … bit6 = Pazar. */
data class ReminderSlot(val hour: Int, val minute: Int, val days: Int = ALL_DAYS) {
    fun activeOn(dayOfWeek: Int): Boolean = days and (1 shl (dayOfWeek - 1)) != 0

    companion object {
        const val ALL_DAYS = 0x7F
    }
}

object ReminderSlots {
    /** [now]'dan sonraki ilk hatırlatma anı; hiç yoksa null. */
    fun next(slots: List<ReminderSlot>, now: LocalDateTime): LocalDateTime? {
        var best: LocalDateTime? = null
        for (s in slots) {
            if (s.days and ReminderSlot.ALL_DAYS == 0) continue
            for (d in 0..7) {
                val date = now.toLocalDate().plusDays(d.toLong())
                if (!s.activeOn(date.dayOfWeek.value)) continue
                val t = date.atTime(s.hour.coerceIn(0, 23), s.minute.coerceIn(0, 59))
                if (!t.isAfter(now)) continue
                if (best == null || t.isBefore(best)) best = t
                break
            }
        }
        return best
    }
}
