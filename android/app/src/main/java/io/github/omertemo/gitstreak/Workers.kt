package io.github.omertemo.gitstreak

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.time.Duration
import java.time.ZonedDateTime
import java.util.concurrent.TimeUnit

/** Refreshes the data and the widget, both periodically and from the widget's refresh button. */
class SyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {

    override suspend fun doWork(): Result {
        val store = applicationContext.app.store
        store.refresh()
        val reminderDone = store.checkReminder()
        // Rescheduling on every run also corrects for clock and time zone changes.
        Reminder.schedule(applicationContext, store.state.value.reminderHour, overdue = !reminderDone)
        return Result.success()
    }

    companion object {
        /** No network constraint: offline runs still move the widget to the new day after midnight. */
        fun schedulePeriodic(context: Context) {
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                "sync", ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<SyncWorker>(30, TimeUnit.MINUTES).build(),
            )
        }

        fun syncNow(context: Context) {
            val request = OneTimeWorkRequestBuilder<SyncWorker>()
            // Before Android 12, expedited work would need a foreground service notification.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                request.setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
            }
            WorkManager.getInstance(context)
                .enqueueUniqueWork("sync-now", ExistingWorkPolicy.KEEP, request.build())
        }
    }
}

/** Runs once at the reminder hour; [SyncWorker] schedules the next one. */
class ReminderWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        if (applicationContext.app.store.checkReminder()) return Result.success()
        // A few quick retries for a flaky connection; after that, SyncWorker takes over.
        return if (runAttemptCount < 3) Result.retry() else Result.success()
    }
}

object Reminder {
    private const val CHANNEL = "streak-reminder"
    private const val WORK = "reminder"
    private const val STREAK_NOTICE = 1
    const val TOKEN_NOTICE = 2

    fun createChannel(context: Context, t: Strings) {
        val channel = NotificationChannel(CHANNEL, t.streakReminder, NotificationManager.IMPORTANCE_DEFAULT)
        NotificationManagerCompat.from(context).createNotificationChannel(channel)
    }

    /** [hour] 0 turns the reminder off. An [overdue] reminder runs as soon as there is a connection. */
    fun schedule(context: Context, hour: Int, overdue: Boolean = false) {
        val workManager = WorkManager.getInstance(context)
        if (hour == 0) {
            workManager.cancelUniqueWork(WORK)
            return
        }
        val request = OneTimeWorkRequestBuilder<ReminderWorker>()
            .setInitialDelay(if (overdue) Duration.ZERO else delayUntil(hour, ZonedDateTime.now()))
            .setConstraints(Constraints(requiredNetworkType = NetworkType.CONNECTED))
            .build()
        workManager.enqueueUniqueWork(WORK, ExistingWorkPolicy.REPLACE, request)
    }

    fun delayUntil(hour: Int, now: ZonedDateTime): Duration {
        val todayAt = now.toLocalDate().atTime(hour, 0).atZone(now.zone)
        val next = if (todayAt > now) todayAt else now.toLocalDate().plusDays(1).atTime(hour, 0).atZone(now.zone)
        return Duration.between(now, next)
    }

    fun canNotify(context: Context) = NotificationManagerCompat.from(context).areNotificationsEnabled()

    fun needsPermission(context: Context) = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
        PackageManager.PERMISSION_GRANTED

    @SuppressLint("MissingPermission") // canNotify covers the runtime permission.
    fun notify(context: Context, title: String, body: String, id: Int = STREAK_NOTICE) {
        if (!canNotify(context)) return
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_flame_mono)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        NotificationManagerCompat.from(context).notify(id, notification)
    }

    fun cancelTokenNotice(context: Context) = NotificationManagerCompat.from(context).cancel(TOKEN_NOTICE)
}
