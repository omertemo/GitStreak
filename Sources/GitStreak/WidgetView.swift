import SwiftUI

enum Theme {
    static let accent = Color(red: 0.25, green: 0.82, blue: 0.49)
    static let flame = LinearGradient(
        colors: [Color(red: 1.0, green: 0.78, blue: 0.25), Color(red: 1.0, green: 0.42, blue: 0.16),
                 Color(red: 0.93, green: 0.22, blue: 0.20)],
        startPoint: .top, endPoint: .bottom)
    static let warning = Color(red: 1.0, green: 0.58, blue: 0.18)

    static func cell(level: Int) -> Color {
        switch level {
        case 0: return Color.primary.opacity(0.08)
        case 1: return accent.opacity(0.32)
        case 2: return accent.opacity(0.55)
        case 3: return accent.opacity(0.78)
        default: return accent
        }
    }

    static func flameStyle(active: Bool) -> AnyShapeStyle {
        active ? AnyShapeStyle(flame) : AnyShapeStyle(.tertiary)
    }
}

struct WidgetView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var panel: PanelController

    /// Same size as a medium macOS widget (e.g. Calendar).
    static let size = CGSize(width: 344, height: 163)
    static let cornerRadius: CGFloat = 24

    private static let cellSize: CGFloat = 11
    private static let cellGap: CGFloat = 3
    private static let labelWidth: CGFloat = 20
    private static let labelGap: CGFloat = 6
    private static let minPadding: CGFloat = 16
    private static let headerHeight: CGFloat = 28
    private static let headerGap: CGFloat = 10

    /// As many weeks as fit the width.
    static let weeksShown: Int = {
        let available = size.width - minPadding * 2 - labelWidth - labelGap
        return Int((available + cellGap) / (cellSize + cellGap))
    }()

    private static let gridWidth: CGFloat = {
        let n = CGFloat(weeksShown)
        return n * cellSize + (n - 1) * cellGap
    }()
    private static let gridHeight: CGFloat = 7 * cellSize + 6 * cellGap
    /// Leftover space is split evenly so the grid sits exactly centered.
    private static let hPadding = (size.width - labelWidth - labelGap - gridWidth) / 2
    private static let vPadding = (size.height - headerHeight - headerGap - gridHeight) / 2

    private var weeks: Int { Self.weeksShown }
    private var cell: CGFloat { Self.cellSize }
    private var gap: CGFloat { Self.cellGap }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.headerGap) {
            header.frame(height: Self.headerHeight)
            grid
        }
        .padding(.horizontal, Self.hPadding)
        .padding(.vertical, Self.vPadding)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { _ in panel.dragChanged() }
                .onEnded { _ in panel.dragEnded() }
        )
        .onTapGesture { panel.showDetails() }
        .contextMenu { menu }
        .animation(.snappy, value: store.stats)
    }

    // MARK: Header

    private var header: some View {
        let s = store.stats
        return HStack(alignment: .center, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.flameStyle(active: s.current > 0))
                    .symbolEffect(.pulse, isActive: s.todayPending)
                Text(store.hasData ? "\(s.current)" : "–")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .fixedSize()
                Text(store.s.dayStreak)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            Spacer(minLength: 6)
            statusPill
            refreshButton
        }
    }

    private var statusPill: some View {
        let s = store.stats
        let t = store.s
        let (icon, text, color): (String?, String, Color) = {
            if let h = store.hoveredDay {
                let n = store.days[Day.key(h)]?.count ?? 0
                return (nil, "\(Day.shortLabel(h)) · \(t.contributions(n))", .primary)
            } else if !store.hasData {
                if store.lastError != nil, !store.isLoading {
                    return ("exclamationmark.icloud.fill", t.connectionError, Theme.warning)
                }
                return (nil, t.loading, .secondary)
            } else if s.todayCount > 0 {
                return ("checkmark.circle.fill", t.todayCount(s.todayCount), Theme.accent)
            } else if s.todayPending {
                return ("exclamationmark.triangle.fill", t.keepStreak, Theme.warning)
            } else {
                return ("moon.zzz.fill", t.noneToday, .secondary)
            }
        }()
        return HStack(spacing: 4) {
            if let icon { Image(systemName: icon) }
            Text(text)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(store.hoveredDay == nil ? 0.15 : 0.08), in: Capsule())
        .help(store.errorMessage ?? "")
    }

    private var refreshButton: some View {
        Button {
            Task { await store.refresh() }
        } label: {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 10, weight: .bold))
                .symbolEffect(.rotate, options: .repeat(.continuous), isActive: store.isLoading)
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(Color.primary.opacity(0.08), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(store.isLoading)
        .help(store.lastUpdatedText.map(store.s.refreshHelp) ?? store.s.refresh)
    }

    // MARK: Grid

    private var gridStart: Date {
        Day.add(-(weeks - 1) * 7, to: Day.startOfWeek(Day.today))
    }

    private func date(col: Int, row: Int) -> Date? {
        let d = Day.add(col * 7 + row, to: gridStart)
        return d > Day.today ? nil : d
    }

    private var grid: some View {
        let todayKey = Day.key(Day.today)
        // Rows run Monday…Sunday; label Mon, Wed, Fri, Sun (Calendar weekdays 2, 4, 6, 1).
        let labeled: [Int: Int] = [0: 2, 2: 4, 4: 6, 6: 1]
        return HStack(alignment: .top, spacing: Self.labelGap) {
            VStack(alignment: .trailing, spacing: gap) {
                ForEach(0..<7, id: \.self) { r in
                    Text(labeled[r].map(Day.shortWeekdayName) ?? "")
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: Self.labelWidth, height: cell, alignment: .trailing)
                }
            }
            HStack(spacing: gap) {
                ForEach(0..<weeks, id: \.self) { c in
                    VStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { r in
                            cellView(date(col: c, row: r), todayKey: todayKey)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cellView(_ date: Date?, todayKey: String) -> some View {
        if let date {
            let key = Day.key(date)
            let shape = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
            shape
                .fill(Theme.cell(level: store.days[key]?.level ?? 0))
                .frame(width: cell, height: cell)
                .overlay {
                    if key == todayKey {
                        shape.strokeBorder(Color.primary.opacity(0.75), lineWidth: 1.5)
                    } else if store.hoveredDay == date {
                        shape.strokeBorder(Color.primary.opacity(0.45), lineWidth: 1)
                    }
                }
                .onHover { inside in
                    if inside { store.hoveredDay = date }
                    else if store.hoveredDay == date { store.hoveredDay = nil }
                }
        } else {
            Color.clear.frame(width: cell, height: cell)
        }
    }

    // MARK: Context menu

    @ViewBuilder
    private var menu: some View {
        let t = store.s
        Button(t.details) { panel.showDetails() }
        Button(t.refresh) { Task { await store.refresh() } }
        Button(t.openProfile) { store.openProfile() }
        Divider()
        Toggle(t.alwaysOnTop, isOn: $store.alwaysOnTop)
        Picker(t.streakReminder, selection: $store.reminderHour) {
            ReminderOptions(offLabel: t.off)
        }
        .pickerStyle(.menu)
        if AppBundle.isBundled {
            Toggle(t.launchAtLogin, isOn: $store.launchAtLogin)
        }
        Divider()
        Button(t.quit) { NSApp.terminate(nil) }
    }
}

/// Reminder hour options (shared by the context menu and the details window).
struct ReminderOptions: View {
    let offLabel: String

    var body: some View {
        Text(offLabel).tag(0)
        ForEach(17...23, id: \.self) { h in
            Text(String(format: "%02d:00", h)).tag(h)
        }
    }
}
