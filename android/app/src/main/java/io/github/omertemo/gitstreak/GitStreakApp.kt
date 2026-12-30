package io.github.omertemo.gitstreak

import android.app.Application
import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class GitStreakApp : Application() {
    /** Outlives activities, so rotating the screen doesn't cancel a request. */
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    val store by lazy { Store(this) }

    override fun onCreate() {
        super.onCreate()
        Reminder.createChannel(this, store.state.value.strings)
        SyncWorker.schedulePeriodic(this)
    }
}

val Context.app: GitStreakApp get() = applicationContext as GitStreakApp
