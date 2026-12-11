import KeliaiKit
import SwiftUI

/// „Mano veiksmai" (veb `/m/mano-veiksmai`): mano paties įrašai audito istorijoje.
struct MyActionsScreen: View {
    @Environment(AppModel.self) private var app

    @State private var items: [AuditEntry] = []
    @State private var cursor: String?
    @State private var loading = false
    @State private var loaded = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if let error { ErrorBanner(message: error) { Task { await load(reset: true) } } }
                if loaded && items.isEmpty && error == nil {
                    ModuleEmpty(title: "Istorija tuščia")
                }
                ForEach(items) { e in
                    row(e)
                }
                if loaded && !items.isEmpty {
                    Text(footerText)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                if cursor != nil {
                    Button(loading ? "Įkeliama…" : "Rodyti daugiau") { Task { await load(reset: false) } }
                        .buttonStyle(PillButtonStyle())
                        .disabled(loading)
                        .frame(maxWidth: .infinity)
                } else if loading && items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(24)
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Mano veiksmai")
        .task { await load(reset: true) }
    }

    private var footerText: String {
        let plus = cursor != nil ? "+" : ""
        return "Rodoma \(items.count)\(plus) įvykių. Audito istorijos keisti negalima."
    }

    private func row(_ e: AuditEntry) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top) {
                Text(AuditLabels.label(e.action)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                Text(IsoStamp.relative(e.createdAt)).font(.caption).foregroundStyle(Theme.muted)
            }
            Text((e.hidden ?? false) ? "Duomenys paslėpti" : (e.entity ?? "—"))
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            if let reason = e.reason, !reason.isEmpty {
                Text(reason).font(.footnote).foregroundStyle(Theme.text)
            }
            if let via = e.via, !via.isEmpty {
                Text(AuditLabels.viaText(via)).font(.caption).foregroundStyle(Theme.primary)
            }
        }
        .moduleCard()
    }

    private func load(reset: Bool) async {
        guard !loading else { return }
        loading = true
        var query = ["mine": "true"]
        if !reset, let cursor { query["cursor"] = cursor }
        do {
            let page: AuditEntriesPage = try await app.api.get("/api/audit/events", query: query)
            if reset {
                items = page.items
            } else {
                let known = Set(items.map(\.id))
                items += page.items.filter { !known.contains($0.id) }
            }
            cursor = page.nextCursor
            error = nil
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        loaded = true
        loading = false
    }
}
