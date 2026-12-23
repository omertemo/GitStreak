import SwiftUI

/// Widget'a tıklanınca açılan pencere: kullanıcı adı, tüm istatistikler ve ayarlar.
struct DetailsView: View {
    @EnvironmentObject var store: Store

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
        .padding(.top, 34) // şeffaf başlık çubuğunun altı
        .padding(.bottom, 20)
        .frame(width: 460)
    }

    // MARK: Üst bölüm

    private var hero: some View {
        let s = store.stats
        return HStack(alignment: .center, spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.system(size: 34))
                .foregroundStyle(Theme.flameStyle(active: s.current > 0))
            VStack(alignment: .leading, spacing: 2) {
                Text(store.hasData ? "\(s.current) günlük seri" : "Veri bekleniyor")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                Text(statusText)
                    .font(.callout)
                    .foregroundStyle(s.todayPending ? Theme.warning : .secondary)
            }
            Spacer()
            if let login = store.login {
                if RenderMode.isSnapshot {
                    Text("@\(login)").foregroundStyle(Color.accentColor)
                } else {
                    Button("@\(login)") { store.openProfile() }
                        .buttonStyle(.link)
                }
            }
        }
    }

    private var statusText: String {
        let s = store.stats
        if !store.hasData { return store.errorMessage ?? "Katkılar yükleniyor…" }
        if s.todayCount > 0 { return "Bugün \(s.todayCount) katkı yapıldı" }
        if s.todayPending { return "Bugün henüz katkı yok: seriyi korumak için gün bitmeden bir katkı yap" }
        return "Bugün henüz katkı yok"
    }

    // MARK: Kullanıcı adı

    private var usernameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("GitHub kullanıcı adı")
            HStack(spacing: 8) {
                if RenderMode.isSnapshot {
                    snapshotField
                } else {
                    TextField(placeholder, text: $store.usernameDraft)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { Task { await store.applyUsername() } }
                }
                Button("Uygula") { Task { await store.applyUsername() } }
                    .disabled(!store.usernameDraftChanged || store.isLoading)
                    .keyboardShortcut(.defaultAction)
            }
            if let err = store.usernameError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                Text("Boş bırakırsan gh oturumundaki hesap izlenir. Başka bir kullanıcıda yalnızca profilinde görünen katkılar sayılır.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// ImageRenderer AppKit kontrollerini çizemediği için önizlemede metin alanının benzeri.
    private var snapshotField: some View {
        Text(store.usernameDraft.isEmpty ? placeholder : store.usernameDraft)
            .foregroundStyle(store.usernameDraft.isEmpty ? .tertiary : .primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.15)))
    }

    private var placeholder: String {
        store.viewerLogin.map { "Oturum açık hesap (@\($0))" } ?? "Oturum açık hesap"
    }

    // MARK: İstatistikler

    private var statsSection: some View {
        let s = store.stats
        let fmt = { (n: Int) in n.formatted(.number.locale(Locale(identifier: "tr_TR"))) }
        let best: String = {
            guard let k = s.bestDay, let d = Day.date(k) else { return "–" }
            let f = DateFormatter()
            f.locale = Locale(identifier: "tr_TR")
            f.dateFormat = "d MMM yyyy"
            return "\(s.bestDayCount) · \(f.string(from: d))"
        }()
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
        return VStack(alignment: .leading, spacing: 8) {
            sectionTitle("İstatistikler")
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                card("Mevcut seri", "\(s.current) gün")
                card("En uzun seri", "\(s.longest) gün")
                card("En aktif gün", s.mostActiveWeekday.map(Day.weekdayName) ?? "–")
                card("Bu hafta", fmt(s.thisWeek))
                card("Bu ay", fmt(s.thisMonth))
                card("Bu yıl", fmt(s.thisYear))
                card("Son \(WidgetView.weeksShown) hafta", fmt(store.total(lastWeeks: WidgetView.weeksShown)))
                card("Tüm zamanlar", fmt(s.total))
                card("En iyi gün", best)
            }
        }
    }

    private func card(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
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

    // MARK: Ayarlar

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Ayarlar")
            Picker("Seri hatırlatması", selection: $store.reminderHour) {
                ReminderOptions()
            }
            .pickerStyle(.menu)
            .fixedSize()
            Toggle("Her zaman üstte göster", isOn: $store.alwaysOnTop)
            if AppBundle.isBundled {
                Toggle("Girişte otomatik başlat", isOn: $store.launchAtLogin)
            }
        }
    }

    // MARK: Alt bilgi

    private var footer: some View {
        HStack(spacing: 8) {
            if let err = store.errorMessage, store.hasData {
                Label(err, systemImage: "exclamationmark.icloud.fill")
                    .foregroundStyle(Theme.warning)
                    .lineLimit(1)
            } else if let t = store.lastUpdatedText {
                Text("Son güncelleme: \(t)").foregroundStyle(.secondary)
            }
            Spacer()
            if store.isLoading { ProgressView().controlSize(.small) }
            Button("Yenile") { Task { await store.refresh() } }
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
