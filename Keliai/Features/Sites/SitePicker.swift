import KeliaiKit
import SwiftUI

/// Objekto pasirinkimas (docs/04 „Objektas"): filtras „Mano / Vykdomi / Visi", sąrašas su šio
/// mėnesio įrašų skaičiumi. Pasirinkus — objektas įsimenamas ir lapas uždaromas.
struct SitePicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    /// Pasirinkta šiame lape; `nil` — iš nustatymų (`field.sites`) arba numatytasis.
    @State private var filterChoice: String?

    private var filter: String {
        if let v = filterChoice ?? Prefs.string("field.sites") {
            if v == "mano" || v == "vykdomi" || v == "visi" { return v }
        }
        return app.sites.contains { $0.mine } ? "mano" : "vykdomi"
    }

    private var filterBinding: Binding<String> {
        Binding(
            get: { filter },
            set: { value in
                filterChoice = value
                Prefs.set("field.sites", value)
            })
    }

    var body: some View {
        let list = Rules.filterSites(app.sites, filter: filter)
        NavigationStack {
            VStack(spacing: 0) {
                Segmented(options: [("mano", "Mano"), ("vykdomi", "Vykdomi"), ("visi", "Visi")],
                          selection: filterBinding)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                if let error = app.sitesError {
                    ErrorBanner(message: error) { Task { await app.loadSites() } }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                }
                List {
                    ForEach(list) { site in
                        row(site)
                    }
                }
                .listStyle(.plain)
            }
            .background(Theme.background)
            .navigationTitle("Objektas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } }
            }
        }
    }

    private func row(_ site: Site) -> some View {
        let current = site.id == app.siteId
        return Button {
            app.siteId = site.id
            dismiss()
        } label: {
            HStack(spacing: 10) {
                Text(site.code)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.primary)
                    .frame(minWidth: 48, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(site.short)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(site.entries > 0 ? "\(site.entries) įr. šį mėnesį" : "įrašų šį mėnesį nėra")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                if current {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.primary)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(current ? Theme.highlight : Color.white)
    }
}
