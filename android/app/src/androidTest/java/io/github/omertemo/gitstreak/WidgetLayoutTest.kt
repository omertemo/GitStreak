package io.github.omertemo.gitstreak

import android.graphics.Rect
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.time.Instant
import java.time.LocalDate

@RunWith(AndroidJUnit4::class)
class WidgetLayoutTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val density = context.resources.displayMetrics.density

    /** Down to the smallest size, nothing is pushed out of the widget, whatever the language and status. */
    @Test fun everythingFitsAtEverySize() = instrumentation.runOnMainSync {
        val today = LocalDate.now()
        for (language in AppLanguage.entries) for (count in listOf(0, 12)) {
            val days = (0L..364L).associate { today.minusDays(it) to ContributionDay(if (it == 0L) count else 3, 2) }
            val state = AppState(
                hasToken = true, language = language, days = days,
                lastUpdated = Instant.now(), stats = StreakStats.compute(days, today),
            )
            for ((width, height) in listOf(180 to 60, 180 to 80, 180 to 110, 360 to 60, 360 to 80, 360 to 110, 360 to 213)) {
                val root = layout(state, width, height)
                val name = "$language-$count-${width}x$height"
                val button = root.findViewById<View>(R.id.refresh_button)
                assertEquals(name, height < 110, button == null)
                val views = listOf(R.id.flame, R.id.streak, R.id.status).map { root.findViewById<View>(it) }
                for (view in views + listOfNotNull(button)) {
                    val visible = Rect()
                    assertTrue(name, view.getLocalVisibleRect(visible))
                    assertEquals(name, Rect(0, 0, view.width, view.height), visible)
                }
            }
        }
    }

    private fun layout(state: AppState, widthDp: Int, heightDp: Int): ViewGroup {
        val width = (widthDp * density).toInt()
        val height = (heightDp * density).toInt()
        val root = FrameLayout(context)
        root.addView(StreakWidget.render(context, state, widthDp, heightDp).apply(context, root))
        root.measure(
            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY),
        )
        root.layout(0, 0, width, height)
        return root
    }
}
