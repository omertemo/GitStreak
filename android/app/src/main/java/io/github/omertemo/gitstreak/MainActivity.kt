package io.github.omertemo.gitstreak

import android.Manifest
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.colorResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import java.time.Duration
import java.time.Instant
import java.time.LocalDate

private const val CREATE_TOKEN_URL = "https://github.com/settings/tokens/new?scopes=read:user&description=GitStreak"

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            val dark = isSystemInDarkTheme()
            val background = colorResource(R.color.window_bg)
            val accent = colorResource(R.color.status_ok)
            val colors = if (dark) {
                darkColorScheme(primary = accent, onPrimary = Color(0xFF06371B), background = background, surface = background)
            } else {
                lightColorScheme(primary = accent, background = background, surface = background)
            }
            MaterialTheme(colors) {
                Surface(Modifier.fillMaxSize()) { DetailsScreen(app.store) }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        val store = app.store
        store.recompute()
        val state = store.state.value
        val stale = state.lastUpdated?.let { Duration.between(it, Instant.now()) > Duration.ofMinutes(5) } ?: true
        if (state.hasToken && stale && !state.isLoading) app.scope.launch { store.refresh() }
    }
}

private fun Context.open(url: Uri) {
    // Without a browser there is nothing to open.
    runCatching { startActivity(Intent(Intent.ACTION_VIEW, url)) }
}

@Composable
private fun DetailsScreen(store: Store) {
    val state by store.state.collectAsStateWithLifecycle()
    val formats = remember(state.language) { Formats(state.language) }

    Column(
        Modifier
            .fillMaxSize()
            .safeDrawingPadding()
            .verticalScroll(rememberScrollState()),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Column(
            Modifier.widthIn(max = 600.dp).padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(24.dp),
        ) {
            Hero(state)
            if (state.hasToken) {
                Grid(state, formats)
                Statistics(state, formats)
                Username(store, state)
            }
            Token(store, state)
            SettingsSection(store, state)
            if (state.hasToken) {
                HorizontalDivider()
                Footer(store, state, formats)
            }
        }
    }
}

@Composable
private fun Hero(state: AppState) {
    val t = state.strings
    val stats = state.stats
    val context = LocalContext.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Image(
            painterResource(if (stats.current > 0) R.drawable.ic_flame else R.drawable.ic_flame_inactive),
            contentDescription = null,
            Modifier.size(44.dp),
        )
        Column(Modifier.weight(1f)) {
            Text(
                when {
                    !state.hasToken -> "GitStreak"
                    state.hasData -> t.streakTitle(stats.current)
                    else -> t.waitingForData
                },
                style = MaterialTheme.typography.headlineSmall,
                fontWeight = FontWeight.Bold,
            )
            Text(
                when {
                    !state.hasToken -> t.errNoToken
                    !state.hasData -> state.error?.let(t::describe) ?: t.statusLoading
                    stats.todayCount > 0 -> t.statusToday(stats.todayCount)
                    stats.todayPending -> t.statusPending
                    else -> t.statusNone
                },
                style = MaterialTheme.typography.bodyMedium,
                color = if (stats.todayPending) colorResource(R.color.status_warning) else MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
    state.login?.let { login ->
        OutlinedButton(onClick = { context.open("https://github.com/$login".toUri()) }) {
            Text("${t.openProfile} · @$login")
        }
    }
}

/** Tapping a day shows its contributions, like hovering does on macOS. */
@Composable
private fun Grid(state: AppState, formats: Formats) {
    val t = state.strings
    val today = LocalDate.now()
    val dark = isSystemInDarkTheme()
    val density = LocalDensity.current.density
    var selected by remember { mutableStateOf<LocalDate?>(null) }
    val shown = selected ?: today
    val caption = "${formats.shortDate(shown)} · ${t.contributions(state.days[shown]?.count ?: 0)}"

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            val geometry = remember(constraints.maxWidth, density) {
                GridGeometry.forWeeks(constraints.maxWidth.toFloat(), WEEKS_SHOWN, density)
            }
            val painter = remember(geometry, dark) { GridPainter(geometry, density, dark) }
            Canvas(
                Modifier
                    .fillMaxWidth()
                    .height((geometry.height / density).dp)
                    .semantics { contentDescription = caption }
                    .pointerInput(geometry, today) {
                        detectTapGestures { tap ->
                            selected = geometry.dateAt(tap.x, tap.y, today).takeIf { it != selected }
                        }
                    },
            ) {
                drawIntoCanvas { painter.draw(it.nativeCanvas, state.days, today, formats, selected) }
            }
        }
        Text(caption, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun Statistics(state: AppState, formats: Formats) {
    val t = state.strings
    val s = state.stats
    val best = s.bestDay?.let { "${formats.number(s.bestDayCount)} · ${formats.longDate(it)}" } ?: "–"
    val cards = listOf(
        t.currentStreak to t.days(s.current),
        t.longestStreak to t.days(s.longest),
        t.thisWeek to formats.number(s.thisWeek),
        t.thisMonth to formats.number(s.thisMonth),
        t.thisYear to formats.number(s.thisYear),
        t.lastWeeks(WEEKS_SHOWN) to formats.number(state.total(WEEKS_SHOWN, LocalDate.now())),
        t.allTime to formats.number(s.total),
        t.mostActiveDay to (s.mostActiveWeekday?.let(formats::weekday) ?: "–"),
    )
    Section(t.statistics) {
        for (pair in cards.chunked(2)) {
            Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for ((title, value) in pair) StatCard(title, value)
            }
        }
        Row { StatCard(t.bestDay, best) }
    }
}

@Composable
private fun RowScope.StatCard(title: String, value: String) {
    Surface(
        Modifier.weight(1f).fillMaxHeight(),
        shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.05f),
    ) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(value, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun Username(store: Store, state: AppState) {
    val t = state.strings
    val scope = LocalContext.current.app.scope
    var draft by rememberSaveable(state.username) { mutableStateOf(state.username) }
    var error by remember { mutableStateOf<Exception?>(null) }
    val apply: () -> Unit = {
        error = null
        scope.launch { error = store.applyUsername(draft) }
    }
    Section(t.githubUsername) {
        OutlinedTextField(
            value = draft,
            onValueChange = { draft = it },
            modifier = Modifier.fillMaxWidth(),
            placeholder = { Text(t.signedInAccount(state.viewerLogin)) },
            supportingText = { Text(error?.let(t::describe) ?: t.usernameHint) },
            isError = error != null,
            singleLine = true,
            keyboardOptions = KeyboardOptions(
                capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false, imeAction = ImeAction.Done,
            ),
            keyboardActions = KeyboardActions { apply() },
        )
        if (Store.normalizeUsername(draft) != state.username) {
            Button(onClick = apply, enabled = !state.isLoading) { Text(t.apply) }
        }
    }
}

@Composable
private fun Token(store: Store, state: AppState) {
    val t = state.strings
    val context = LocalContext.current
    val scope = context.app.scope
    // Not saveable, so the token doesn't end up in the saved instance state.
    var draft by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<Exception?>(null) }
    var editing by rememberSaveable { mutableStateOf(false) }
    val save: () -> Unit = {
        if (draft.isNotBlank()) {
            error = null
            scope.launch {
                error = store.applyToken(draft)
                if (error == null) {
                    draft = ""
                    editing = false
                }
            }
        }
    }
    Section(t.githubToken) {
        if (state.hasToken && !editing) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = { editing = true }) { Text(t.changeToken) }
                TextButton(onClick = { scope.launch { store.removeToken() } }) { Text(t.removeToken) }
            }
            return@Section
        }
        OutlinedTextField(
            value = draft,
            onValueChange = { draft = it },
            modifier = Modifier.fillMaxWidth(),
            placeholder = { Text("ghp_…") },
            supportingText = { Text(error?.let(t::describe) ?: t.tokenHint) },
            isError = error != null,
            singleLine = true,
            visualTransformation = PasswordVisualTransformation(),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions { save() },
        )
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Button(onClick = save, enabled = draft.isNotBlank() && !state.isLoading) { Text(t.save) }
            TextButton(onClick = { context.open(CREATE_TOKEN_URL.toUri()) }) { Text(t.createToken) }
            if (state.hasToken) {
                TextButton(onClick = {
                    draft = ""
                    error = null
                    editing = false
                }) { Text(t.cancel) }
            }
            if (state.isLoading) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
        }
    }
}

@Composable
private fun SettingsSection(store: Store, state: AppState) {
    val t = state.strings
    val context = LocalContext.current
    var canNotify by remember { mutableStateOf(Reminder.canNotify(context)) }
    LifecycleResumeEffect(Unit) {
        canNotify = Reminder.canNotify(context)
        onPauseOrDispose { }
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { canNotify = it }
    LaunchedEffect(state.hasToken) {
        if (state.hasToken && state.reminderHour > 0 && Reminder.needsPermission(context) &&
            store.shouldAskForNotifications()
        ) {
            permission.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    Section(t.settings) {
        Choice(t.language, AppLanguage.entries, state.language, { it.nativeName }, store::setLanguage)
        Choice(
            t.streakReminder, listOf(0) + (17..23), state.reminderHour,
            { if (it == 0) t.off else "$it:00" }, store::setReminderHour,
        )
        if (state.reminderHour > 0 && state.hasToken && !canNotify) {
            Text(t.notificationsBlocked, style = MaterialTheme.typography.bodySmall, color = colorResource(R.color.status_warning))
            OutlinedButton(onClick = {
                context.startActivity(
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName),
                )
            }) { Text(t.openSettings) }
        }
        val widgets = remember { AppWidgetManager.getInstance(context) }
        if (widgets?.isRequestPinAppWidgetSupported == true) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(t.addWidget, Modifier.weight(1f))
                for (rows in 1..2) {
                    OutlinedButton(onClick = {
                        widgets.requestPinAppWidget(StreakWidget.component(context, rows), null, null)
                    }) { Text(t.rows(rows)) }
                }
            }
        }
    }
}

@Composable
private fun <T> Choice(title: String, options: List<T>, selected: T, label: (T) -> String, onSelect: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(title, Modifier.weight(1f))
        Box {
            OutlinedButton(onClick = { open = true }) { Text(label(selected)) }
            DropdownMenu(open, onDismissRequest = { open = false }) {
                for (option in options) {
                    DropdownMenuItem(text = { Text(label(option)) }, onClick = {
                        open = false
                        onSelect(option)
                    })
                }
            }
        }
    }
}

@Composable
private fun Footer(store: Store, state: AppState, formats: Formats) {
    val t = state.strings
    val scope = LocalContext.current.app.scope
    val error = state.error
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(
            when {
                error != null -> t.describe(error)
                else -> state.lastUpdated?.let { t.lastUpdated(formats.updated(it)) }.orEmpty()
            },
            Modifier.weight(1f),
            style = MaterialTheme.typography.bodySmall,
            color = if (error != null) colorResource(R.color.status_warning) else MaterialTheme.colorScheme.onSurfaceVariant,
        )
        if (state.isLoading) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
        Button(onClick = { scope.launch { store.refresh() } }, enabled = !state.isLoading) { Text(t.refresh) }
    }
}

@Composable
private fun Section(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(
            title, Modifier.semantics { heading() },
            style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold,
        )
        content()
    }
}
