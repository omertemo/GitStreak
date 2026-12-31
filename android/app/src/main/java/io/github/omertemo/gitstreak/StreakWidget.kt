package io.github.omertemo.gitstreak

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.view.View
import androidx.annotation.VisibleForTesting
import android.widget.RemoteViews
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.ceil

/**
 * The two-row home screen widget. It only draws what [Store] already has; [SyncWorker] fetches.
 * Don't enqueue work from onUpdate: WorkManager itself can trigger onUpdate, which would loop.
 */
open class StreakWidget : AppWidgetProvider() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_REFRESH) SyncWorker.syncNow(context) else super.onReceive(context, intent)
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = update(context, manager, ids)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        update(context, manager, intArrayOf(id))

    companion object {
        private const val ACTION_REFRESH = "io.github.omertemo.gitstreak.REFRESH"

        /** The height can't be changed, so there is a separate widget for one and for two rows. */
        fun component(context: Context, rows: Int) =
            ComponentName(context, if (rows == 1) ShortStreakWidget::class.java else StreakWidget::class.java)

        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            for (rows in 1..2) update(context, manager, manager.getAppWidgetIds(component(context, rows)))
        }

        private fun update(context: Context, manager: AppWidgetManager, ids: IntArray) {
            if (ids.isEmpty()) return
            val store = context.app.store
            store.recompute()
            val state = store.state.value
            for (id in ids) {
                val oneRow = manager.getAppWidgetInfo(id)?.provider == component(context, rows = 1)
                val options = manager.getAppWidgetOptions(id)
                fun size(key: String, default: Int) = options.getInt(key).takeIf { it > 0 } ?: default
                val portrait = render(
                    context, state,
                    size(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 320),
                    size(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, if (oneRow) 80 else 160),
                    oneRow,
                )
                val landscape = render(
                    context, state,
                    size(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 320),
                    size(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, if (oneRow) 60 else 110),
                    oneRow,
                )
                manager.updateAppWidget(id, RemoteViews(landscape, portrait))
            }
        }

        @VisibleForTesting
        fun render(context: Context, state: AppState, widthDp: Int, heightDp: Int, oneRow: Boolean = false): RemoteViews {
            val t = state.strings
            val narrow = widthDp < 250
            val short = oneRow || heightDp < 110 // Two rows can be that low too, e.g. in landscape.
            // Without a working sync, missing days don't mean a broken streak: keep the last known one.
            val outdatedSince = state.outdatedSince(Instant.now())
            val stats = outdatedSince
                ?.let { StreakStats.compute(state.days, it.atZone(ZoneId.systemDefault()).toLocalDate()) }
                ?: state.stats
            val views = RemoteViews(context.packageName, if (short) R.layout.widget_short else R.layout.widget)

            views.setImageViewResource(
                R.id.flame, if (stats.current > 0) R.drawable.ic_flame else R.drawable.ic_flame_inactive,
            )
            views.setTextViewText(R.id.streak, if (state.hasData) stats.current.toString() else "–")
            if (!short) {
                views.setTextViewText(R.id.streak_label, t.dayStreak)
                views.setViewVisibility(R.id.streak_label, if (narrow) View.GONE else View.VISIBLE)
            }

            val (status, color) = when {
                !state.hasToken -> t.addToken to R.color.status_warning
                outdatedSince != null || (!state.hasData && state.error != null && !state.isLoading) ->
                    t.syncProblem(state.error) to R.color.status_warning
                !state.hasData -> t.loading to R.color.text_secondary
                stats.todayCount > 0 -> t.todayCount(stats.todayCount) to R.color.status_ok
                stats.todayPending -> t.keepStreak to R.color.status_warning
                else -> t.noneToday to R.color.text_secondary
            }
            views.setTextViewText(R.id.status, status)
            setTextColor(context, views, R.id.status, color)

            // Widget size minus everything around the grid in the layout.
            if (!short) {
                setGrid(context, views, state, widthDp - 28f, heightDp - 64f)
            } else if (narrow) {
                views.setViewVisibility(R.id.grid, View.GONE)
            } else {
                setGrid(context, views, state, widthDp - 136f, heightDp - 16f)
            }

            if (!short) setRefreshButton(context, views, state)
            views.setOnClickPendingIntent(
                android.R.id.background,
                PendingIntent.getActivity(
                    context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            return views
        }

        private fun setRefreshButton(context: Context, views: RemoteViews, state: AppState) {
            views.setViewVisibility(R.id.refresh, if (state.isLoading) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.progress, if (state.isLoading) View.VISIBLE else View.GONE)
            views.setContentDescription(R.id.refresh_button, state.strings.refresh)
            val refresh = Intent(context, StreakWidget::class.java).setAction(ACTION_REFRESH)
            // Clickable while loading too: if the process is killed during a sync, the spinner stays on screen.
            views.setOnClickPendingIntent(
                R.id.refresh_button, PendingIntent.getBroadcast(context, 0, refresh, PendingIntent.FLAG_IMMUTABLE),
            )
        }

        // From Android 12 on, the launcher can switch between light and dark by itself.
        // Older versions get the theme that is active now.

        private fun setTextColor(context: Context, views: RemoteViews, id: Int, color: Int) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setColor(id, "setTextColor", color)
            } else {
                views.setTextColor(id, context.getColor(color))
            }
        }

        private fun setGrid(context: Context, views: RemoteViews, state: AppState, widthDp: Float, heightDp: Float) {
            val density = context.resources.displayMetrics.density
            val geometry = GridGeometry.fit(widthDp * density, heightDp * density, density)
            val formats = Formats(state.language)
            fun bitmap(dark: Boolean): Bitmap {
                val bitmap = Bitmap.createBitmap(
                    ceil(geometry.width).toInt(), ceil(geometry.height).toInt(), Bitmap.Config.ARGB_8888,
                )
                GridPainter(geometry, density, dark).draw(Canvas(bitmap), state.days, LocalDate.now(), formats)
                return bitmap
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setIcon(
                    R.id.grid, "setImageIcon",
                    Icon.createWithBitmap(bitmap(dark = false)), Icon.createWithBitmap(bitmap(dark = true)),
                )
            } else {
                val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
                views.setImageViewBitmap(R.id.grid, bitmap(dark = night == Configuration.UI_MODE_NIGHT_YES))
            }
        }
    }
}

/** The one-row widget: the same data in a flatter layout. */
class ShortStreakWidget : StreakWidget()
