package io.github.omertemo.gitstreak

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class GitHubClientTest {
    private val today = LocalDate.of(2026, 12, 30)
    private val queries = mutableListOf<String>()

    /** Answers like GitHub for an account with contributions in 2024–2026. */
    private val client = GitHubClient { query, _ ->
        queries += query
        val root = if ("viewer" in query) "viewer" else "user"
        if ("contributionYears" in query) {
            """{"data":{"$root":{"login":"octocat","contributionsCollection":{"contributionYears":[2026,2025,2024]}}}}"""
        } else {
            val years = Regex("y(\\d{4}):").findAll(query).joinToString(",") {
                val y = it.groupValues[1]
                """"y$y":{"contributionCalendar":{"weeks":[{"contributionDays":[
                    {"date":"$y-12-30","contributionCount":3,"contributionLevel":"SECOND_QUARTILE"},
                    {"date":"$y-12-31","contributionCount":0,"contributionLevel":"NONE"}]}]}}"""
            }
            """{"data":{"$root":{$years}}}"""
        }
    }

    private fun fetch(client: GitHubClient, user: String? = null, login: String? = null, years: Set<Int> = emptySet(), cachedAt: LocalDate? = today) =
        runBlocking { client.fetch("token", user, login, years, cachedAt, today) }

    @Test fun yearsCachedBeforeTheyEndedAreFetchedAgain() {
        val cached = setOf(2024, 2025, 2026)
        assertEquals(setOf(2025, 2026), fetch(client, login = "octocat", years = cached).years)
        val midYear = LocalDate.of(2024, 6, 15)
        assertEquals(cached, fetch(client, login = "octocat", years = cached, cachedAt = midYear).years)
    }

    @Test fun firstFetchLoadsEveryYear() {
        val r = fetch(client)
        assertEquals("octocat", r.login)
        assertEquals(setOf(2024, 2025, 2026), r.years)
        assertTrue(r.replaceAll)
        assertEquals(ContributionDay(3, 2), r.days[today])
        assertFalse("future days are dropped", today.plusDays(1) in r.days)
    }

    @Test fun olderCachedYearsAreSkipped() {
        val r = fetch(client, login = "octocat", years = setOf(2024, 2025, 2026))
        assertEquals(setOf(2025, 2026), r.years)
        assertFalse(r.replaceAll)
    }

    @Test fun anotherAccountReplacesTheCache() {
        val r = fetch(client, user = "octocat", login = "someone", years = setOf(2024, 2025, 2026))
        assertEquals(setOf(2024, 2025, 2026), r.years)
        assertTrue(r.replaceAll)
        assertTrue("user(login: \"octocat\")" in queries.first())
    }

    @Test fun invalidUsernamesNeverReachGitHub() {
        assertThrows(GitHubException.InvalidUsername::class.java) { fetch(client, user = "x\") { id } #") }
        assertTrue(queries.isEmpty())
    }

    @Test fun errors() {
        val missing = GitHubClient { _, _ -> """{"data":{"user":null},"errors":[{"message":"Could not resolve to a User with the login of 'x'."}]}""" }
        assertThrows(GitHubException.UserNotFound::class.java) { fetch(missing, user = "x") }
        val limited = GitHubClient { _, _ -> """{"errors":[{"message":"API rate limit exceeded"}]}""" }
        assertThrows(GitHubException.GraphQL::class.java) { fetch(limited) }
        val broken = GitHubClient { _, _ -> "<html>" }
        assertThrows(GitHubException.Decoding::class.java) { fetch(broken) }
    }
}
