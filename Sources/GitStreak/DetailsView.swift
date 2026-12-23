import SwiftUI

/// Window opened by clicking the widget: username, all statistics and settings.
struct DetailsView: View {
    @EnvironmentObject var store: Store

    private var t: Strings { store.s }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            hero
            usernameSection
            statsSection
            settingsSection
            Divider()
            footer
        }
        .padding(.horizontal, 24)
        .padding(.top, 34) // below the transparent title bar
        .padding(.bottom, 20)
        .frame(width: 460)
    }

    // MARK: Hero

    private var hero: some View {
        let s = store.stats
        return HStack(alignment: .center, spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.system(size: 34))
                .foregroundStyle(Theme.flameStyle(active: s.current > 0))
            VStack(alignment: .leading, spacing: 2) {
                Text(store.hasData ? t.streakTitle(s.current) : t.waitingForData)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                Text(statusText)
                    .font(.callout)
                    .foregroundStyle(s.todayPending ? Theme.warning : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if let login = store.login {
                if RenderMode.isSnapshot {
                    Text(verbatim: "@\(login)").foregroundStyle(Color.accentColor)
                } else {
                    Button("@\(login)") { store.openProfile() }
                        .buttonStyle(.link)
                }
            }
        }
    }

    private var statusText: String {
        let s = store.stats
        if !store.hasData { return store.errorMessage ?? t.statusLoading }
        if s.todayCount > 0 { return t.statusToday(s.todayCount) }
        if s.todayPending { return t.statusPending }
        return t.statusNone
    }

    // MARK: Username

    private var usernameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(t.githubUsername)
            HStack(spacing: 8) {
                if RenderMode.isSnapshot {
                    snapshotField
                } else {
                    TextField(placeholder, text: $store.usernameDraft)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { Task { await store.applyUsername() } }
                }
                Button(t.apply) { Task { await store.applyUsername() } }
                    .disabled(!store.usernameDraftChanged || store.isLoading)
                    .keyboardShortcut(.defaultAction)
            }
            if let err = store.usernameError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                Text(t.usernameHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// ImageRenderer can't draw AppKit controls, so snapshots use a look-alike text field.
    private var snapshotField: some View {
        Text(store.usernameDraft.isEmpty ? placeholder : store.usernameDraft)
            .foregroundStyle(store.usernameDraft.isEmpty ? .tertiary : .primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.15)))
    }

    private var placeholder: String { t.signedInAccount(store.viewerLogin) }

    // MARK: Statistics

    private var statsSection: some View {
        let s = store.stats
        let best: String = {
            guard let k = s.bestDay, let d = Day.date(k) else { return "–" }
            return "\(Day.number(s.bestDayCount)) · \(Day.longLabel(d))"
        }()
        let weeks = WidgetView.weeksShown
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
        return VStack(alignment: .leading, spacing: 8) {
            sectionTitle(t.statistics)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                card(t.currentStreak, t.days(s.current))
                card(t.longestStreak, t.days(s.longest))
                card(t.mostActiveDay, s.mostActiveWeekday.map(Day.weekdayName) ?? "–")
                card(t.thisWeek, Day.number(s.thisWeek))
                card(t.thisMonth, Day.number(s.thisMonth))
                card(t.thisYear, Day.number(s.thisYear))
                card(t.lastWeeks(weeks), Day.number(store.total(lastWeeks: weeks)))
                card(t.allTime, Day.number(s.total))
                card(t.bestDay, best)
            }
        }
    }

    private func card(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(t.settings)
            Picker(t.language, selection: $store.language) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .pickerStyle(.menu)
            .fixedSize()
            Picker(t.streakReminder, selection: $store.reminderHour) {
                ReminderOptions(offLabel: t.off)
            }
            .pickerStyle(.menu)
            .fixedSize()
            Toggle(t.alwaysOnTopLong, isOn: $store.alwaysOnTop)
            if AppBundle.isBundled {
                Toggle(t.launchAtLoginLong, isOn: $store.launchAtLogin)
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            if let err = store.errorMessage, store.hasData {
                Label(err, systemImage: "exclamationmark.icloud.fill")
                    .foregroundStyle(Theme.warning)
                    .lineLimit(1)
            } else if let updated = store.lastUpdatedText {
                Text(t.lastUpdated(updated)).foregroundStyle(.secondary)
            }
            Spacer()
            if store.isLoading { ProgressView().controlSize(.small) }
            Button(t.refresh) { Task { await store.refresh() } }
                .keyboardShortcut("r")
                .disabled(store.isLoading)
        }
        .font(.callout)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.headline)
    }
}
