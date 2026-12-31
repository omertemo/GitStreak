package io.github.omertemo.gitstreak

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalDate

/** Shown to the user via [Strings.describe] in the selected language. */
sealed class GitHubException(message: String) : Exception(message) {
    class NoToken : GitHubException("no token")
    class Http(val code: Int) : GitHubException("HTTP $code")
    class GraphQL(val detail: String) : GitHubException(detail)
    class Decoding : GitHubException("unexpected response")
    class InvalidUsername : GitHubException("invalid username")
    class UserNotFound(val user: String) : GitHubException("user not found: $user")
}

data class FetchResult(
    val login: String,
    val years: Set<Int>,
    val days: Map<LocalDate, ContributionDay>,
    /** The account changed, so the cache must be replaced entirely. */
    val replaceAll: Boolean,
)

/** [post] sends a GraphQL query with a token and returns the response body; tests replace it. */
class GitHubClient(private val post: suspend (query: String, token: String) -> String = ::postGraphQL) {

    /**
     * Fetches the contribution calendar. The current and previous year are always refreshed.
     * Older years are skipped if they were already over for a year at the last sync ([cachedAt]);
     * otherwise the cache may hold only a part of them.
     * A null [user] fetches the token owner's (viewer's) calendar.
     */
    suspend fun fetch(
        token: String,
        user: String?,
        cachedLogin: String?,
        cachedYears: Set<Int>,
        cachedAt: LocalDate?,
        today: LocalDate = LocalDate.now(),
    ): FetchResult {
        if (user != null && !USERNAME.matches(user)) throw GitHubException.InvalidUsername()
        val rootKey = if (user == null) "viewer" else "user"
        val root = if (user == null) "viewer" else "user(login: \"$user\")"

        try {
            val meta = try {
                query("query { $root { login contributionsCollection { contributionYears } } }", token)
            } catch (e: GitHubException.GraphQL) {
                if (user != null && "Could not resolve to a User" in e.detail) {
                    throw GitHubException.UserNotFound(user)
                }
                throw e
            }.getJSONObject(rootKey)
            val login = meta.getString("login")
            val years = meta.getJSONObject("contributionsCollection").getJSONArray("contributionYears")

            val replaceAll = login != cachedLogin
            val needed = ((0 until years.length()).map(years::getInt) + today.year).toSortedSet()
            if (!replaceAll && cachedAt != null) {
                val firstOpenYear = minOf(cachedAt.year, today.year) - 1
                needed.removeAll { it in cachedYears && it < firstOpenYear }
            }

            // Always ask for whole years: "now" in UTC can still be yesterday in the user's time zone.
            val fields = needed.joinToString("\n") { y ->
                """
                y$y: contributionsCollection(from: "$y-01-01T00:00:00Z", to: "$y-12-31T23:59:59Z") {
                  contributionCalendar { weeks { contributionDays { date contributionCount contributionLevel } } }
                }
                """.trimIndent()
            }
            val data = query("query { $root { $fields } }", token).getJSONObject(rootKey)

            val days = HashMap<LocalDate, ContributionDay>()
            for (y in needed) {
                val weeks = data.getJSONObject("y$y").getJSONObject("contributionCalendar").getJSONArray("weeks")
                for (w in 0 until weeks.length()) {
                    val week = weeks.getJSONObject(w).getJSONArray("contributionDays")
                    for (d in 0 until week.length()) {
                        val day = week.getJSONObject(d)
                        val date = LocalDate.parse(day.getString("date"))
                        if (date > today) continue
                        val count = day.getInt("contributionCount")
                        val level = LEVELS.indexOf(day.optString("contributionLevel"))
                        days[date] = ContributionDay(count, if (count > 0) level.coerceAtLeast(1) else 0)
                    }
                }
            }
            return FetchResult(login, needed, days, replaceAll)
        } catch (_: JSONException) {
            throw GitHubException.Decoding()
        }
    }

    private suspend fun query(query: String, token: String): JSONObject {
        val json = JSONObject(post(query, token))
        json.optJSONArray("errors")?.optJSONObject(0)?.let {
            throw GitHubException.GraphQL(it.optString("message"))
        }
        return json.getJSONObject("data")
    }

    private companion object {
        val USERNAME = Regex("[A-Za-z0-9][A-Za-z0-9-]{0,38}")
        val LEVELS = listOf("NONE", "FIRST_QUARTILE", "SECOND_QUARTILE", "THIRD_QUARTILE", "FOURTH_QUARTILE")
    }
}

private suspend fun postGraphQL(query: String, token: String): String = withContext(Dispatchers.IO) {
    val connection = URL("https://api.github.com/graphql").openConnection() as HttpURLConnection
    try {
        connection.requestMethod = "POST"
        connection.connectTimeout = 15_000
        connection.readTimeout = 30_000
        connection.doOutput = true
        connection.setRequestProperty("Authorization", "bearer $token")
        connection.setRequestProperty("User-Agent", "GitStreak")
        connection.setRequestProperty("Content-Type", "application/json")
        connection.outputStream.use { it.write(JSONObject().put("query", query).toString().toByteArray()) }
        val status = connection.responseCode
        if (status != 200) throw GitHubException.Http(status)
        connection.inputStream.bufferedReader().use { it.readText() }
    } finally {
        connection.disconnect()
    }
}
