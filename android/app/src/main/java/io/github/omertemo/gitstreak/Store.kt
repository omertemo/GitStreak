package io.github.omertemo.gitstreak

import android.content.Context
import android.util.Log
import androidx.core.content.edit
import android.util.AtomicFile
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

data class AppState(
    val hasToken: Boolean = false,
    /** Tracked user; empty means the token owner (viewer). */
    val username: String = "",
    val viewerLogin: String? = null,
    val language: AppLanguage = AppLanguage.EN,
    /** 0 = off, otherwise the reminder hour (local time). */
    val reminderHour: Int = 20,

    val login: String? = null,
    val fetchedYears: Set<Int> = emptySet(),
    val days: Map<LocalDate, ContributionDay> = emptyMap(),
    val lastUpdated: Instant? = null,

    val stats: StreakStats = StreakStats(),
    val isLoading: Boolean = false,
    val error: Exception? = null,
) {
    val hasData get() = days.isNotEmpty()

    /** The stored token is expired, revoked or unreadable, so syncing can't work until the user replaces it. */
    val tokenRejected: Boolean
        get() = hasToken && (error is GitHubException.NoToken || (error as? GitHubException.Http)?.code == 401)

    val strings get() = language.strings

    /** Total contributions in the last [weeks] weeks (including this week). */
    fun total(weeks: Int, today: LocalDate): Int {
        val start = today.startOfWeek().minusWeeks(weeks - 1L)
        return days.entries.sumOf { (date, day) -> if (date in start..today) day.count else 0 }
    }

    /**
     * The time of the last successful sync if syncing has been failing since, or null if the data is usable.
     * Short outages are tolerated, because the data is still close enough to the truth.
     */
    fun outdatedSince(now: Instant): Instant? =
        lastUpdated?.takeIf { error != null && Duration.between(it, now) > Duration.ofHours(2) }
}

/** Single source of truth, shared by the app, the widget and the background workers. */
class Store(private val context: Context) {
    private val prefs = context.getSharedPreferences("gitstreak", Context.MODE_PRIVATE)
    private val vault = TokenVault(prefs)
    private val client = GitHubClient()
    private val cacheFile = AtomicFile(File(context.filesDir, "cache.json"))
    private val syncMutex = Mutex()
    private val reminderMutex = Mutex()

    private val _state = MutableStateFlow(
        loadCache(
            AppState(
                hasToken = vault.hasToken,
                username = prefs.getString(USERNAME, null).orEmpty(),
                viewerLogin = prefs.getString(VIEWER_LOGIN, null),
                language = AppLanguage.of(prefs.getString(LANGUAGE, null)),
                reminderHour = prefs.getInt(REMINDER_HOUR, 20),
            ),
        ),
    )
    val state: StateFlow<AppState> = _state.asStateFlow()

    init {
        recompute()
    }

    /** Keeps the streak right across midnight. */
    fun recompute() = _state.update { it.copy(stats = StreakStats.compute(it.days, LocalDate.now())) }

    // region Sync

    /** Refreshes the current user. The error, if any, ends up in [AppState.error]. */
    suspend fun refresh() {
        sync()
    }

    /** Switches to another user; if that fails, the previous one is kept and the error returned. */
    suspend fun applyUsername(input: String): Exception? {
        val username = normalizeUsername(input)
        return if (username == state.value.username) null else sync(newUsername = username)
    }

    /** Stores the token only if GitHub accepts it; otherwise returns the error. */
    suspend fun applyToken(token: String): Exception? = sync(newToken = token.trim())

    /** Forgets the token and everything fetched with it. */
    suspend fun removeToken() {
        syncMutex.withLock {
            vault.clear()
            prefs.edit { remove(USERNAME).remove(VIEWER_LOGIN).remove(LAST_REMINDER_DAY).remove(TOKEN_NOTIFIED) }
            Reminder.cancelTokenNotice(context)
            withContext(Dispatchers.IO) { cacheFile.delete() }
            _state.update { AppState(language = it.language, reminderHour = it.reminderHour) }
        }
        StreakWidget.updateAll(context)
    }

    private suspend fun sync(newUsername: String? = null, newToken: String? = null): Exception? =
        syncMutex.withLock {
            val old = state.value
            val username = newUsername ?: old.username
            _state.update { it.copy(isLoading = true) }
            StreakWidget.updateAll(context)
            try {
                val token = newToken ?: vault.load() ?: throw GitHubException.NoToken()
                val result = client.fetch(
                    token = token,
                    user = username.ifEmpty { null },
                    // A new token may see more (private contributions), so it starts from scratch.
                    cachedLogin = if (newToken == null) old.login else null,
                    cachedYears = old.fetchedYears,
                    cachedAt = old.lastUpdated?.atZone(ZoneId.systemDefault())?.toLocalDate(),
                )
                if (newToken != null) vault.save(newToken)
                val viewerLogin = when {
                    username.isEmpty() -> result.login
                    newToken != null -> null // The new token may belong to another account.
                    else -> old.viewerLogin
                }
                prefs.edit {
                    putString(VIEWER_LOGIN, viewerLogin)
                    remove(TOKEN_NOTIFIED)
                    if (newUsername != null) putString(USERNAME, newUsername).remove(LAST_REMINDER_DAY)
                }
                _state.update {
                    val days = if (result.replaceAll) result.days else it.days + result.days
                    it.copy(
                        hasToken = true,
                        username = username,
                        viewerLogin = viewerLogin,
                        login = result.login,
                        fetchedYears = if (result.replaceAll) result.years else it.fetchedYears + result.years,
                        days = days,
                        lastUpdated = Instant.now(),
                        stats = StreakStats.compute(days, LocalDate.now()),
                        error = null,
                    )
                }
                Reminder.cancelTokenNotice(context)
                saveCache(state.value, replaceAll = result.replaceAll)
                null
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                // A rejected new user or token is reported next to its field instead.
                if (newUsername == null && newToken == null) _state.update { it.copy(error = e) }
                e
            } finally {
                _state.update { it.copy(isLoading = false) }
                StreakWidget.updateAll(context)
            }
        }

    // endregion
    // region Settings

    fun setLanguage(language: AppLanguage) {
        prefs.edit { putString(LANGUAGE, language.code) }
        _state.update { it.copy(language = language) }
        Reminder.createChannel(context, language.strings)
        StreakWidget.updateAll(context)
    }

    fun setReminderHour(hour: Int) {
        prefs.edit { putInt(REMINDER_HOUR, hour) }
        _state.update { it.copy(reminderHour = hour) }
        Reminder.schedule(context, hour)
    }

    /** True the first time only, so the permission dialog doesn't come back on every launch. */
    fun shouldAskForNotifications(): Boolean {
        if (prefs.getBoolean(ASKED_NOTIFICATIONS, false)) return false
        prefs.edit { putBoolean(ASKED_NOTIFICATIONS, true) }
        return true
    }

    // endregion
    // region Reminder

    /**
     * Sends at most one reminder a day, after the reminder hour and only based on fresh data.
     * If the token stopped working, says so once instead, because reminders can't work until it is replaced.
     * Returns false if today's reminder is due but couldn't be checked, so it has to be tried again.
     */
    suspend fun checkReminder(): Boolean = reminderMutex.withLock {
        val hour = state.value.reminderHour
        val today = LocalDate.now()
        if (hour == 0 || !state.value.hasToken || LocalTime.now().hour < hour) return@withLock true
        if (prefs.getString(LAST_REMINDER_DAY, null) == today.toString()) return@withLock true

        if (!isFresherThan(Duration.ofMinutes(5))) refresh()
        if (!isFresherThan(Duration.ofMinutes(30))) {
            if (state.value.tokenRejected) notifyTokenRejected()
            return@withLock state.value.tokenRejected // Trying again won't help.
        }

        prefs.edit { putString(LAST_REMINDER_DAY, today.toString()) }
        recompute()
        val s = state.value
        if (s.stats.todayCount > 0) return@withLock true
        val who = if (s.username.isEmpty()) "" else "@${s.login ?: s.username}: "
        val t = s.strings
        if (s.stats.current > 0) {
            Reminder.notify(context, t.notifAtRiskTitle(who, s.stats.current), t.notifAtRiskBody)
        } else {
            Reminder.notify(context, t.notifNoneTitle(who), t.notifNoneBody)
        }
        true
    }

    private fun notifyTokenRejected() {
        if (prefs.getBoolean(TOKEN_NOTIFIED, false) || !Reminder.canNotify(context)) return
        prefs.edit { putBoolean(TOKEN_NOTIFIED, true) }
        val t = state.value.strings
        Reminder.notify(context, t.notifTokenTitle, t.notifTokenBody, Reminder.TOKEN_NOTICE)
    }

    private fun isFresherThan(age: Duration): Boolean =
        state.value.lastUpdated?.let { Duration.between(it, Instant.now()) < age } ?: false

    // endregion
    // region Cache

    private fun loadCache(base: AppState): AppState = try {
        val json = JSONObject(cacheFile.readFully().decodeToString())
        val years = json.getJSONArray("years")
        val days = json.getJSONObject("days")
        base.copy(
            login = json.getString("login"),
            fetchedYears = (0 until years.length()).map(years::getInt).toSet(),
            days = days.keys().asSequence().associate { key ->
                val day = days.getJSONArray(key)
                LocalDate.parse(key) to ContributionDay(count = day.getInt(0), level = day.getInt(1))
            },
            lastUpdated = Instant.ofEpochMilli(json.getLong("updated")),
        )
    } catch (_: Exception) {
        base // No cache yet, or unreadable: the next refresh rebuilds it.
    }

    /** A failure is only logged: the cache is an optimization, and the fetched data is already in use. */
    private suspend fun saveCache(s: AppState, replaceAll: Boolean) = withContext(Dispatchers.IO) {
        // Data of the previous account or token must not come back if writing fails.
        if (replaceAll) cacheFile.delete()
        val days = JSONObject()
        s.days.forEach { (date, day) -> days.put(date.toString(), JSONArray(listOf(day.count, day.level))) }
        val json = JSONObject()
            .put("login", s.login)
            .put("years", JSONArray(s.fetchedYears))
            .put("days", days)
            .put("updated", s.lastUpdated?.toEpochMilli())
        try {
            val stream = cacheFile.startWrite()
            try {
                stream.write(json.toString().toByteArray())
                cacheFile.finishWrite(stream)
            } catch (e: IOException) {
                cacheFile.failWrite(stream)
                throw e
            }
        } catch (e: IOException) {
            Log.w("GitStreak", "Couldn't write the cache", e)
        }
    }

    // endregion

    companion object {
        private const val LANGUAGE = "language"
        private const val REMINDER_HOUR = "reminderHour"
        private const val LAST_REMINDER_DAY = "lastReminderDay"
        private const val TOKEN_NOTIFIED = "tokenNotified"
        private const val USERNAME = "username"
        private const val VIEWER_LOGIN = "viewerLogin"
        private const val ASKED_NOTIFICATIONS = "askedNotifications"

        /** Accepts "name", "@name" and profile links. */
        fun normalizeUsername(input: String): String =
            input.trim().removePrefix("@").substringAfter("github.com/").trim('/')
    }
}
