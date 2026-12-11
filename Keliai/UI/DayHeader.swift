import KeliaiKit
import SwiftUI

/// Dienos antraštė (docs/04): kairėje „Pradžia", centre ‹ diena ›, dešinėje objektas.
/// Savaitės vaizde žingsnis — 7 dienos, rodomas laikotarpis.
struct DayHeader: View {
    @Environment(AppModel.self) private var app
    var weekly = false
    @State private var picking = false

    private var today: LocalDate { LocalDate.today() }

    private var isCurrent: Bool {
        weekly ? app.date.weekStart == today.weekStart : app.date == today
    }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                app.showHome = true
            } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel("Pradžia")

            Spacer(minLength: 0)
            Button { move(-1) } label: {
                Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).frame(width: 36, height: 40)
            }
            .accessibilityLabel(weekly ? "Ankstesnė savaitė" : "Ankstesnė diena")

            Button {
                if !isCurrent { app.date = today }
            } label: {
                VStack(spacing: 0) {
                    Text(title).font(.headline).monospacedDigit()
                    if !isCurrent {
                        Text(weekly ? "į šią savaitę" : "į šiandien").font(.caption2)
                    } else if app.date.year != today.year || weekly {
                        Text(String(app.date.year)).font(.caption2)
                    }
                }
                .frame(minWidth: 96)
            }
            .accessibilityLabel(isCurrent ? title : "\(title) · grįžti \(weekly ? "į šią savaitę" : "į šiandien")")

            Button { move(1) } label: {
                Image(systemName: "chevron.right").font(.system(size: 20, weight: .semibold)).frame(width: 36, height: 40)
            }
            .accessibilityLabel(weekly ? "Kita savaitė" : "Kita diena")
            Spacer(minLength: 0)

            Button {
                picking = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "mappin.and.ellipse").font(.caption)
                    Text(app.site.map { "\($0.code) \($0.short)" } ?? "Objektas…")
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: 120, minHeight: 32)
                .background(.white.opacity(0.16), in: Capsule())
            }
            .accessibilityLabel("Objektas")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.header)
        .sheet(isPresented: $picking) { SitePicker() }
    }

    private var title: String {
        if weekly {
            let from = app.date.weekStart
            return LocalDate.range(from, from.adding(days: 6))
        }
        return app.date.headerTitle
    }

    private func move(_ direction: Int) {
        app.date = app.date.adding(days: direction * (weekly ? 7 : 1))
    }
}

/// Bendras ekrano karkasas su dienos antrašte ir įrankių juosta.
struct DayScreen<Toolbar: View, Content: View>: View {
    @Environment(AppModel.self) private var app
    var weekly = false
    @ViewBuilder var toolbar: Toolbar
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            DayHeader(weekly: weekly)
            VStack(spacing: 8) { toolbar }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.background)
            if let error = app.sitesError, app.sites.isEmpty {
                ErrorBanner(message: error) { Task { await app.loadSites() } }.padding(12)
                Spacer()
            } else if !app.sitesLoaded && app.sitesError == nil {
                ProgressView().frame(maxWidth: .infinity).padding(24)
                Spacer()
            } else if app.siteId == nil && !app.sites.isEmpty {
                Spacer()
            } else if app.sites.isEmpty && app.sitesError == nil && app.siteId == nil {
                Text("Objektų nėra. Kreipkitės į vadovą.")
                    .foregroundStyle(Theme.muted)
                    .padding(24)
                Spacer()
            } else {
                content
            }
        }
        .background(Theme.background)
    }
}
