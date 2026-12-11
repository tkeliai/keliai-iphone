import KeliaiKit
import SwiftUI

private struct HomeTile: Identifiable {
    let id: String
    let title: String
    let hint: String
    let symbol: String
    let colors: [Color]
    /// Ekranas dar ne programėlėje — atidaromas naršyklėje.
    var external = false
    let action: () -> Void
}

/// Pradžios ekranas — plytelės (docs/04 „Pradžia"). Apatinės juostos čia nėra.
struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL

    @State private var day: FieldDay?
    @State private var loading = false
    @State private var picking = false

    private static let weekdays = ["Pirmadienis", "Antradienis", "Trečiadienis", "Ketvirtadienis",
                                   "Penktadienis", "Šeštadienis", "Sekmadienis"]

    private var isToday: Bool { app.date == LocalDate.today() }

    private var loadKey: String { "\(app.siteId ?? "")|\(app.date.description)|\(app.revision)" }

    /// Dienos duomenys, jei jie — pasirinkto objekto ir dienos.
    private var currentDay: FieldDay? {
        guard let day, day.siteId == app.siteId, String(day.date.prefix(10)) == app.date.description
        else { return nil }
        return day
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let hello = Rules.greeting(hour: hour)
        guard let first = app.me?.name.split(separator: " ").first else { return hello }
        return "\(hello), \(first)"
    }

    private var dateTitle: String {
        let title = "\(Self.weekdays[app.date.weekdayIndex]), \(app.date.short)"
        return isToday ? title : title + " · ne šiandien"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                hero
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                          spacing: 12) {
                    ForEach(tiles) { tile in
                        tileView(tile)
                    }
                }
                footer
            }
            .padding(14)
        }
        .background(Theme.background)
        .sheet(isPresented: $picking) { SitePicker() }
        .task(id: loadKey) { await load() }
    }

    // MARK: - Antraštė

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(greeting)
                .font(.title2.bold())
            Text(dateTitle)
                .font(.subheadline)
                .opacity(0.9)
            if let who = app.me?.whoLabel, !who.isEmpty {
                Text(who)
                    .font(.footnote)
                    .opacity(0.8)
            }
            Button {
                picking = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse").font(.footnote)
                    Text(app.site.map { "\($0.code) · \($0.name)" } ?? "Pasirinkite objektą")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .foregroundStyle(Color.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.header, in: RoundedRectangle(cornerRadius: 22))
    }

    // MARK: - Plytelės

    private var tiles: [HomeTile] {
        let d = currentDay
        let when = isToday ? "šiandien" : "pasirinktą dieną"
        let people = d?.people.filter { $0.minutes > 0 } ?? []
        let minutes = people.reduce(0) { $0 + $1.minutes }
        let planned = d?.works.filter { $0.plannedQty > 0 }.count ?? 0
        let done = d?.works.filter { $0.doneQty > 0 }.count ?? 0
        let pending = loading && d == nil
        let mine = app.sites.filter { $0.mine }.count

        let peopleHint: String = pending
            ? "Kraunama…"
            : people.isEmpty ? "Valandos \(when)" : "\(people.count) žm. · \(Format.hours(minutes)) val. \(when)"
        let worksHint: String = pending
            ? "Kraunama…"
            : planned > 0
                ? "Planas: \(planned) · atlikta \(done)"
                : (isToday ? "Šios dienos planas" : "Pasirinktos dienos planas")

        var list: [HomeTile] = []
        list.append(HomeTile(
            id: "zmones", title: "Žmonės", hint: peopleHint, symbol: "person.2.fill",
            colors: [Color(hex: 0x60A5FA), Color(hex: 0x2563EB)],
            action: {
                Prefs.set("field.view", "day")
                go(.people)
            }))
        list.append(HomeTile(
            id: "darbai", title: "Darbai", hint: worksHint, symbol: "hammer.fill",
            colors: [Color(hex: 0xFBBF24), Color(hex: 0xD97706)],
            action: { go(.works) }))
        if app.has("posts") {
            list.append(HomeTile(
                id: "zurnalas", title: "Įrašai", hint: "Pastabos, trūkumai, nuotraukos",
                symbol: "square.and.pencil",
                colors: [Color(hex: 0xFB7185), Color(hex: 0xE11D48)], external: true,
                action: { openWeb("m/zurnalas") }))
        }
        if app.has("machinery") {
            list.append(HomeTile(
                id: "technika", title: "Užsakymai", hint: "Technika ir žmonės: užsakyti, kas atvyks",
                symbol: "truck.box.fill",
                colors: [Color(hex: 0x34D399), Color(hex: 0x059669)], external: true,
                action: { openWeb("m/technika") }))
        }
        if app.has("materials") {
            list.append(HomeTile(
                id: "medziagos", title: "Medžiagos", hint: "Gauta, sunaudota, poreikis",
                symbol: "shippingbox.fill",
                colors: [Color(hex: 0xFB923C), Color(hex: 0xEA580C)], external: true,
                action: { openWeb("m/medziagos") }))
        }
        list.append(HomeTile(
            id: "objektas", title: "Mano objektai",
            hint: mine > 0 ? "\(mine) objekt." : "Pasirinkti objektą", symbol: "mappin.and.ellipse",
            colors: [Color(hex: 0xA78BFA), Color(hex: 0x7C3AED)],
            action: { picking = true }))
        list.append(HomeTile(
            id: "savaite", title: "Savaitė", hint: "Valandų lentelė Pr–Sk", symbol: "calendar",
            colors: [Color(hex: 0x2DD4BF), Color(hex: 0x0D9488)],
            action: {
                Prefs.set("field.view", "week")
                go(.people)
            }))

        // Pagal pareigas svarbiausia plytelė — pirma.
        var lead = ""
        if app.me?.position == Position.td { lead = "technika" }
        if app.me?.position == Position.pv { lead = "darbai" }
        if lead.isEmpty { return list }
        return list.filter { $0.id == lead } + list.filter { $0.id != lead }
    }

    private func tileView(_ tile: HomeTile) -> some View {
        Button(action: tile.action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: tile.symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 48, height: 48)
                    .background(
                        LinearGradient(colors: tile.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 14))
                    .padding(.bottom, 4)
                Text(tile.title)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Text(tile.hint)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                if tile.external {
                    Label("naršyklėje", systemImage: "arrow.up.right")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 22))
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        HStack(spacing: 20) {
            Button {
                app.tab = .more
                app.showHome = false
            } label: {
                Label("Daugiau", systemImage: "line.3.horizontal")
            }
            Button {
                openURL(app.server.url)
            } label: {
                Label("Kompiuterio versija", systemImage: "desktopcomputer")
            }
        }
        .font(.footnote.weight(.semibold))
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    // MARK: - Veiksmai

    private func go(_ tab: AppTab) {
        Prefs.set("m.work", tab == .works ? "darbai" : "zmones")
        app.tab = tab
        app.showHome = false
    }

    private func openWeb(_ path: String) {
        openURL(app.server.url.appendingPathComponent(path))
    }

    private func load() async {
        guard let siteId = app.siteId else {
            day = nil
            return
        }
        let date = app.date.description
        loading = true
        do {
            let d: FieldDay = try await app.api.get("/api/field/day", query: ["siteId": siteId, "date": date])
            if siteId == app.siteId && date == app.date.description { day = d }
        } catch {
            // Užuominos neprivalomos — klaidos čia nerodomos, tik 401 atjungia.
            app.handle(error)
        }
        loading = false
    }
}
