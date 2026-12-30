package io.github.omertemo.gitstreak

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

/** [level] is GitHub's contributionLevel: 0 (none) … 4 (busiest quartile). */
data class ContributionDay(val count: Int, val level: Int)

/** Weeks start on Monday, like in the macOS app. */
fun LocalDate.startOfWeek(): LocalDate = with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

data class StreakStats(
    val current: Int = 0,
    val longest: Int = 0,
    val todayCount: Int = 0,
    /** No contribution today yet, but the streak from yesterday can still be saved. */
    val todayPending: Boolean = false,
    val thisYear: Int = 0,
    val thisMonth: Int = 0,
    val thisWeek: Int = 0,
    /** Sum over all cached years. */
    val total: Int = 0,
    val bestDay: LocalDate? = null,
    val bestDayCount: Int = 0,
    /** Weekday with the most contributions in the last 365 days. */
    val mostActiveWeekday: DayOfWeek? = null,
) {
    companion object {
        fun compute(days: Map<LocalDate, ContributionDay>, today: LocalDate): StreakStats {
            val active = days.filter { (date, day) -> day.count > 0 && date <= today }
                .mapValues { it.value.count }
                .toSortedMap()

            // If today has no contribution yet, the day isn't over, so count from yesterday.
            val todayCount = active[today] ?: 0
            var cursor = if (todayCount > 0) today else today.minusDays(1)
            var current = 0
            while (cursor in active) {
                current++
                cursor = cursor.minusDays(1)
            }

            var longest = 0
            var run = 0
            var previous: LocalDate? = null
            for (date in active.keys) {
                run = if (previous?.plusDays(1) == date) run + 1 else 1
                longest = maxOf(longest, run)
                previous = date
            }

            // The most recent day wins a tie.
            val best = active.entries.maxWithOrNull(compareBy({ it.value }, { it.key }))
            val yearAgo = today.minusDays(364)
            val weekdayTotals = active.entries.filter { it.key >= yearAgo }
                .groupingBy { it.key.dayOfWeek }
                .fold(0) { sum, entry -> sum + entry.value }

            fun sumSince(start: LocalDate) = active.tailMap(start).values.sum()
            return StreakStats(
                current = current,
                longest = longest,
                todayCount = todayCount,
                todayPending = todayCount == 0 && current > 0,
                thisYear = sumSince(today.withDayOfYear(1)),
                thisMonth = sumSince(today.withDayOfMonth(1)),
                thisWeek = sumSince(today.startOfWeek()),
                total = active.values.sum(),
                bestDay = best?.key,
                bestDayCount = best?.value ?: 0,
                mostActiveWeekday = weekdayTotals.maxByOrNull { it.value }?.key,
            )
        }
    }
}
