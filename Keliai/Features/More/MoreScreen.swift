import KeliaiKit
import SwiftUI

/// „Daugiau" (docs/04): naudotojas, pranešimas apie klaidą, nuorodos į veb versiją, atsijungimas.
struct MoreScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    @State private var reporting = false
    /// Atidarytas modulio ekranas (veb „Daugiau" eilutės).
    @State private var screen: ModuleScreen?
    @State private var hasMyHours = false
    @State private var reminders = 0

    var body: some View {
        NavigationStack {
            List {
                Section {
                    userCard
                }
                Section {
                    if app.has("field") && hasMyHours {
                        row("Mano valandos", "clock") { screen = .myHours }
                    }
                    if app.has("audit") {
                        row("Mano veiksmai", "clock.arrow.circlepath") { screen = .myActions }
                    }
                    if app.has("reminders") {
                        row(reminders > 0 ? "Priminimai (\(reminders))" : "Priminimai", "bell") { screen = .reminders }
                    }
                    if app.has("tasks") {
                        row("Užduotys", "checklist") { screen = .tasks }
                    }
                    if app.has("waybills") {
                        row("Kelionės lapai", "fuelpump") { screen = .waybills }
                    }
                    if app.has("ivaz") {
                        row("Važtaraščiai (i.VAZ)", "doc.text") { screen = .ivaz }
                    }
                }
                Section {
                    if app.has("feedback") {
                        row("Pranešti apie klaidą ar pageidavimą", "plus.bubble") { reporting = true }
                    }
                    row("Pagalba", "lifepreserver", external: true) { openWeb("m/pagalba") }
                    if app.mode?.notice?.kind == "pilot" {
                        row("Piloto instrukcija", "book", external: true) { openWeb("m/pilotas") }
                    }
                    row("Kompiuterio versija", "desktopcomputer", external: true) { openURL(app.server.url) }
                }
                if app.has("selfservice") || app.has("drivers") {
                    Section {
                        if app.has("selfservice") {
                            row("Mano savitarna", "person.crop.circle") { app.space = .mano }
                        }
                        if app.has("drivers") {
                            row("Kelionės lapas (vairuotojams)", "steeringwheel") { app.space = .lapas }
                        }
                    }
                }
                Section {
                    row((app.mode?.demo ?? false) ? "Keisti demonstracinę rolę" : "Atsijungti",
                        "rectangle.portrait.and.arrow.right") {
                        Task { await app.logout() }
                    }
                } footer: {
                    VStack(spacing: 8) {
                        Text("Versija \(AppModel.appVersion) (\(AppModel.buildNumber))")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                        ServerSwitcher()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                }
            }
            .navigationTitle("Daugiau")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        app.showHome = true
                    } label: {
                        Image(systemName: "square.grid.2x2")
                    }
                    .accessibilityLabel("Pradžia")
                }
            }
        }
        .sheet(isPresented: $reporting) { FeedbackSheet() }
        .fullScreenCover(item: $screen) { ModuleHost(screen: $0) }
        .task(id: "\(app.revision)|\(screen == nil)") { await loadHints() }
        // Paskutinis darbo ekranas — apie jį pranešama iš „Daugiau" (veb `m.work`).
        .onChange(of: app.tab) { _, tab in
            if tab == .people { Prefs.set("m.work", "zmones") }
            if tab == .works { Prefs.set("m.work", "darbai") }
        }
    }

    private var userCard: some View {
        HStack(spacing: 12) {
            Avatar(name: app.me?.name ?? "", size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.me?.name ?? "")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text((app.me?.whoLabel ?? "") + ((app.mode?.demo ?? false) ? " · DEMO" : ""))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                if let email = app.me?.email, !email.isEmpty {
                    Text(email)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private func row(_ title: String, _ symbol: String, external: Bool = false,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .foregroundStyle(Theme.primary)
                    .frame(width: 26)
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                if external {
                    Image(systemName: "arrow.up.right")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func openWeb(_ path: String) {
        openURL(app.server.url.appendingPathComponent(path))
    }

    /// Eilutės „Mano valandos" ir priminimų skaičius — klaidos nerodomos.
    private func loadHints() async {
        let api = app.api
        let date = LocalDate.today().description
        // Tik su lauko moduliu ir susietam su darbuotojo kortele (kaip vebe).
        if app.has("field"),
           let d = try? await api.get("/api/field/my-day", query: ["date": date], as: MyDay.self) {
            hasMyHours = d.employee != nil
        } else if !app.has("field") {
            hasMyHours = false
        }
        if app.has("reminders"), let r = try? await api.get("/api/reminders", as: Reminders.self) {
            reminders = r.items.count
        }
    }
}

/// „Pranešti": klaida arba pageidavimas + kuriame ekrane buvo ir aplinka (`POST /api/feedback`).
private struct FeedbackSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var kind = "BUG"
    @State private var text = ""
    @State private var sending = false
    @State private var error: String?
    @State private var sentNo: Int?

    private static let textMax = 4000

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSend: Bool { !sending && trimmed.count >= 3 && trimmed.count <= Self.textMax }
    private var screen: String { Prefs.string("m.work") ?? "zmones" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let sentNo {
                        NoticeText(text: "Ačiū! Užregistruota #\(sentNo).")
                    } else {
                        form
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Pranešti")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(sentNo == nil ? "Atšaukti" : "Uždaryti") { dismiss() }
                        .disabled(sending)
                }
                if sentNo == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(sending ? "Siunčiama…" : "Siųsti") { Task { await send() } }
                            .disabled(!canSend)
                    }
                }
            }
        }
        .interactiveDismissDisabled(sending)
    }

    @ViewBuilder
    private var form: some View {
        Segmented(options: [("BUG", "Klaida"), ("IDEA", "Pageidavimas")], selection: $kind)
            .disabled(sending)
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 160)
                .disabled(sending)
            if text.isEmpty {
                Text(kind == "BUG" ? "Kas neveikia? Ką darėte, ko tikėjotės?" : "Ką norėtumėte?")
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 14)
                    .allowsHitTesting(false)
            }
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
        .onChange(of: text) { _, value in
            if value.count > Self.textMax { text = String(value.prefix(Self.textMax)) }
        }
        Text("Be ekrano vaizdo — išsaugomas adresas ir aplinka.")
            .font(.caption)
            .foregroundStyle(Theme.muted)
        if let error {
            ErrorBanner(message: error)
        }
    }

    private func send() async {
        guard canSend else { return }
        sending = true
        error = nil
        var context: [String: String] = [
            "shell": "ios",
            "screen": screen,
            "appVersion": "\(AppModel.appVersion) (\(AppModel.buildNumber))",
            "device": AppModel.deviceName,
            "server": app.server.host,
            "fieldView": Prefs.string("field.view") ?? "day",
        ]
        if let site = app.site { context["fieldSite"] = site.code }
        context = context.mapValues { String($0.prefix(400)) }
        let input = FeedbackInput(kind: kind, text: trimmed, url: "ios:/m/\(screen)", context: context)
        do {
            let created: Feedback = try await app.api.send("POST", "/api/feedback", body: input)
            sentNo = created.no
        } catch {
            app.handle(error)
            self.error = (error as? APIError)?.message ?? error.localizedDescription
        }
        sending = false
    }
}
