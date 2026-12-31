package io.github.omertemo.gitstreak

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException
import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

class StreakStatsTest {
    private val today = LocalDate.of(2026, 12, 30) // a Wednesday

    private fun stats(vararg counts: Pair<String, Int>) = StreakStats.compute(
        counts.associate { (date, n) -> LocalDate.parse(date) to ContributionDay(n, minOf(n, 4)) }, today,
    )

    @Test fun emptyData() = assertEquals(StreakStats(), stats())

    @Test fun todayCountsTowardsTheStreak() {
        val s = stats("2026-12-28" to 1, "2026-12-29" to 2, "2026-12-30" to 3)
        assertEquals(3, s.current)
        assertEquals(3, s.todayCount)
        assertFalse(s.todayPending)
    }

    @Test fun streakSurvivesUntilTodayIsOver() {
        val s = stats("2026-12-28" to 1, "2026-12-29" to 2, "2026-12-30" to 0)
        assertEquals(2, s.current)
        assertTrue(s.todayPending)
    }

    @Test fun missingYesterdayBreaksTheStreak() {
        val s = stats("2026-12-26" to 1, "2026-12-27" to 1, "2026-12-28" to 1, "2026-12-29" to 0)
        assertEquals(0, s.current)
        assertEquals(3, s.longest)
        assertFalse(s.todayPending)
    }

    @Test fun streaksCrossYears() =
        assertEquals(3, stats("2025-12-31" to 1, "2026-01-01" to 1, "2026-01-02" to 1).longest)

    @Test fun periodTotals() {
        // The week starts on Monday, December 28.
        val s = stats("2025-06-01" to 100, "2026-01-01" to 1, "2026-12-01" to 10, "2026-12-27" to 20, "2026-12-28" to 5)
        assertEquals(5, s.thisWeek)
        assertEquals(35, s.thisMonth)
        assertEquals(36, s.thisYear)
        assertEquals(136, s.total)
    }

    @Test fun bestDayPrefersTheMostRecent() {
        val s = stats("2026-12-01" to 7, "2026-12-10" to 7, "2026-12-20" to 3)
        assertEquals(LocalDate.of(2026, 12, 10), s.bestDay)
        assertEquals(7, s.bestDayCount)
    }

    @Test fun mostActiveWeekdayIgnoresOlderYears() {
        assertEquals(DayOfWeek.MONDAY, stats("2024-12-31" to 99, "2026-12-28" to 5, "2026-12-29" to 1).mostActiveWeekday)
        assertNull(stats("2024-12-31" to 99).mostActiveWeekday)
    }

    @Test fun gridEndsToday() {
        val g = GridGeometry(cell = 11f, gap = 3f, labels = 20f, weeks = 20)
        assertEquals(today, g.date(19, 2, today))
        assertNull(g.date(19, 3, today))
        assertEquals(today, g.dateAt(g.left(19) + 1, g.top(2) + 1, today))
        assertNull(g.dateAt(5f, 5f, today))
    }

    @Test fun reminderDelay() {
        val zone = ZoneId.of("Europe/Istanbul")
        fun at(hour: Int) = ZonedDateTime.of(2026, 12, 30, hour, 0, 0, 0, zone)
        assertEquals(Duration.ofHours(2), Reminder.delayUntil(20, at(18)))
        assertEquals(Duration.ofHours(24), Reminder.delayUntil(20, at(20)))
        assertEquals(Duration.ofHours(21), Reminder.delayUntil(20, at(23)))
    }

    @Test fun dataIsOutdatedOnlyWhenSyncingKeepsFailing() {
        val synced = Instant.parse("2026-12-30T10:00:00Z")
        val failing = AppState(lastUpdated = synced, error = IOException())
        assertNull(failing.outdatedSince(synced.plus(Duration.ofHours(1))))
        assertEquals(synced, failing.outdatedSince(synced.plus(Duration.ofHours(3))))
        assertNull(failing.copy(error = null).outdatedSince(synced.plus(Duration.ofHours(3))))
        assertNull(AppState(error = IOException()).outdatedSince(synced))
    }

    @Test fun onlyARejectedTokenNeedsReplacing() {
        val state = AppState(hasToken = true)
        assertTrue(state.copy(error = GitHubException.Http(401)).tokenRejected)
        assertTrue(state.copy(error = GitHubException.NoToken()).tokenRejected)
        assertFalse(state.copy(error = GitHubException.Http(502)).tokenRejected)
        assertFalse(state.copy(error = IOException()).tokenRejected)
        assertFalse(state.tokenRejected)
        assertFalse(AppState(error = GitHubException.NoToken()).tokenRejected)
    }

    @Test fun widgetNamesTheSyncProblem() {
        val t = AppLanguage.EN.strings
        assertEquals("Change token", t.syncProblem(GitHubException.Http(401)))
        assertEquals("Connection error", t.syncProblem(GitHubException.Http(502)))
        assertEquals("Connection error", t.syncProblem(IOException()))
    }

    @Test fun usernames() {
        for (input in listOf("octocat", " @octocat ", "https://github.com/octocat/", "github.com/octocat")) {
            assertEquals("octocat", Store.normalizeUsername(input))
        }
    }
}
