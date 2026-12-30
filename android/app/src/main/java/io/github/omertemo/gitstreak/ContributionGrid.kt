package io.github.omertemo.gitstreak

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import java.time.DayOfWeek
import java.time.LocalDate

/** Weeks covered by the in-app grid and its "last weeks" total. */
const val WEEKS_SHOWN = 20

/** Pixel geometry of the grid: weekday labels, then one column per week and one row per weekday. */
class GridGeometry(val cell: Float, val gap: Float, val labels: Float, val weeks: Int) {
    val width get() = labels + weeks * cell + (weeks - 1) * gap
    val height get() = 7 * cell + 6 * gap

    fun left(col: Int) = labels + col * (cell + gap)
    fun top(row: Int) = row * (cell + gap)

    private fun start(today: LocalDate) = today.startOfWeek().minusWeeks(weeks - 1L)

    /** Null for the days of this week that are still to come. */
    fun date(col: Int, row: Int, today: LocalDate): LocalDate? =
        start(today).plusDays(col * 7L + row).takeIf { it <= today }

    /** The day at a touch position; gaps belong to the cell before them. */
    fun dateAt(x: Float, y: Float, today: LocalDate): LocalDate? {
        if (x < labels || y < 0) return null
        val col = ((x - labels) / (cell + gap)).toInt()
        val row = (y / (cell + gap)).toInt()
        return if (col < weeks && row < 7) date(col, row, today) else null
    }

    companion object {
        /** Cell to gap ratio of the macOS widget (11 pt and 3 pt). */
        private const val GAP = 3f / 11f
        private const val LABELS_DP = 28f
        private const val MAX_CELL_DP = 20f

        /** Fills the height, then shows as many weeks as fit the width (up to a year). */
        fun fit(width: Float, height: Float, density: Float): GridGeometry {
            val cell = (height / (7 + 6 * GAP)).coerceIn(4 * density, MAX_CELL_DP * density)
            val labels = LABELS_DP * density
            val weeks = ((width - labels + cell * GAP) / (cell * (1 + GAP))).toInt()
            return GridGeometry(cell, cell * GAP, labels, weeks.coerceIn(1, 53))
        }

        fun forWeeks(width: Float, weeks: Int, density: Float): GridGeometry {
            val labels = LABELS_DP * density
            val cell = (width - labels) / (weeks + (weeks - 1) * GAP)
            return GridGeometry(cell, cell * GAP, labels, weeks)
        }
    }
}

/** Draws the grid for both the widget's bitmap and the app. */
class GridPainter(private val geometry: GridGeometry, private val density: Float, private val dark: Boolean) {
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val label = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.RIGHT
        typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        color = onSurface(0.55f)
        textSize = minOf(geometry.cell * 0.85f, 11 * density)
    }

    private fun onSurface(alpha: Float): Int =
        ((alpha * 255).toInt() shl 24) or (if (dark) 0xFFFFFF else 0x000000)

    private fun cellColor(level: Int): Int {
        if (level <= 0) return onSurface(0.08f)
        val alpha = floatArrayOf(0.32f, 0.55f, 0.78f, 1f)[minOf(level, 4) - 1]
        return ((alpha * 255).toInt() shl 24) or (if (dark) 0x40D17D else 0x1FA855)
    }

    fun draw(
        canvas: Canvas,
        days: Map<LocalDate, ContributionDay>,
        today: LocalDate,
        formats: Formats,
        selected: LocalDate? = null,
    ) {
        val g = geometry
        val radius = g.cell * 0.23f
        val baseline = (g.cell - label.ascent() - label.descent()) / 2
        for (row in 0..6 step 2) {
            canvas.drawText(formats.shortWeekday(DayOfWeek.of(row + 1)), g.labels - 6 * density, g.top(row) + baseline, label)
        }
        for (col in 0 until g.weeks) for (row in 0..6) {
            val date = g.date(col, row, today) ?: continue
            val x = g.left(col)
            val y = g.top(row)
            fill.color = cellColor(days[date]?.level ?: 0)
            canvas.drawRoundRect(x, y, x + g.cell, y + g.cell, radius, radius, fill)
            if (date == today || date == selected) {
                stroke.color = onSurface(if (date == selected) 0.9f else 0.65f)
                stroke.strokeWidth = 1.5f * density
                val inset = stroke.strokeWidth / 2
                canvas.drawRoundRect(
                    x + inset, y + inset, x + g.cell - inset, y + g.cell - inset, radius, radius, stroke,
                )
            }
        }
    }
}
