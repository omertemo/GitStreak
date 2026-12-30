package io.github.omertemo.gitstreak

import android.text.format.DateFormat
import java.text.NumberFormat
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

/** Dates and numbers in the app language, which can differ from the system language. */
class Formats(language: AppLanguage) {
    private val locale: Locale = language.locale
    private val shortDate = formatter("MMMd")
    private val longDate = formatter("yMMMd")
    private val time = formatter("jmm")
    private val dateTime = formatter("MMMdjmm")
    private val numbers = NumberFormat.getIntegerInstance(locale)

    private fun formatter(skeleton: String) =
        DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, skeleton), locale)

    fun number(n: Int): String = numbers.format(n)

    /** E.g. "Dec 9", "9 Ara", "12月9日" */
    fun shortDate(date: LocalDate): String = shortDate.format(date)

    /** E.g. "Dec 7, 2026" */
    fun longDate(date: LocalDate): String = longDate.format(date)

    /** Time only for today, otherwise date and time. */
    fun updated(instant: Instant): String {
        val local = instant.atZone(ZoneId.systemDefault())
        return (if (local.toLocalDate() == LocalDate.now()) time else dateTime).format(local)
    }

    fun weekday(day: DayOfWeek): String = name(day, TextStyle.FULL_STANDALONE)
    fun shortWeekday(day: DayOfWeek): String = name(day, TextStyle.SHORT_STANDALONE)

    private fun name(day: DayOfWeek, style: TextStyle) =
        day.getDisplayName(style, locale).replaceFirstChar { it.titlecase(locale) }
}
