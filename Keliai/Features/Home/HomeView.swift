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
    /// Atidarytas modulio ekranas (įrašai, užsakymai, medžiagos ir kt.).
    @State private var screen: ModuleScreen?
    /// Plytelių užuominos (neprivalomos): mano valandos, priminimai, nauji važtaraščiai, laukiantys lapai.
    @State private var myDay: MyDay?
    @State private var reminders = 0
    @State private var ivazNew = 0
    @State private var waybillsPending = 0

    private static let weekdays = ["Pirmadienis", "Antradienis", "Trečiadienis", "Ketvirtadienis",
                                   "Penktadienis", "Šeštadienis", "Sekmadienis"]

    private var isToday: Bool { app.date == LocalDate.today() }

    private var loadKey: String { "\(app.siteId ?? "")|\(app.date.description)|\(app.revision)" }

    private var hintsKey: String { "\(app.date.description)|\(app.revision)|\(screen == nil)" }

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
        .fullScreenCover(item: $screen) { ModuleHost(screen: $0) }
        .task(id: loadKey) { await load() }
        .task(id: hintsKey) { await loadHints() }
        .task(id: app.pendingScreen) { openPending() }
    }

    /// Ekranas iš paliesto pranešimo (`AppModel.open`).
    private func openPending() {
        guard let next = app.pendingScreen else { return }
        app.pendingScreen = nil
        let feature: String
        switch next {
        case .waybills: feature = "waybills"
        case .orders: feature = "machinery"
        default: feature = "reminders"
        }
        guard app.has(feature) else {
            app.pendingMachineId = nil
            return
        }
        // Tas pats ekranas jau atidarytas — neliečiamas (atidaryta forma neuždaroma).
        if screen != next { screen = next }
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
        if app.has("reminders") && reminders > 0 {
            list.append(HomeTile(
                id: "priminimai", title: "Priminimai", hint: "Reikia padaryti: \(reminders)", symbol: "bell.fill",
                colors: [Color(hex: 0xF43F5E), Color(hex: 0xBE123C)],
                action: { screen = .reminders }))
        }
        list.append(HomeTile(
            id: "zmones", title: app.has("machinery") ? "Žmonės ir technika" : "Žmonės", hint: peopleHint,
            symbol: "person.2.fill",
            colors: [Color(hex: 0x60A5FA), Color(hex: 0x2563EB)],
            action: {
                Prefs.set("field.view", "day")
                go(.people)
            }))
        if let own = currentMyDay, own.employee != nil {
            list.append(HomeTile(
                id: "mano-valandos", title: "Mano valandos",
                hint: own.total > 0 ? "\(Format.hours(own.total)) val. \(when)" : "Savo valandos \(when)",
                symbol: "clock.fill",
                colors: [Color(hex: 0x2DD4BF), Color(hex: 0x0D9488)],
                action: { screen = .myHours }))
        }
        list.append(HomeTile(
            id: "darbai", title: "Darbai", hint: worksHint, symbol: "hammer.fill",
            colors: [Color(hex: 0xFBBF24), Color(hex: 0xD97706)],
            action: { go(.works) }))
        if app.has("posts") {
            list.append(HomeTile(
                id: "zurnalas", title: "Įrašai", hint: "Pastabos, trūkumai, nuotraukos",
                symbol: "square.and.pencil",
                colors: [Color(hex: 0xFB7185), Color(hex: 0xE11D48)],
                action: { screen = .journal }))
        }
        if app.has("machinery") {
            list.append(HomeTile(
                id: "technika", title: "Užsakymai", hint: "Technika ir žmonės: užsakyti, kas atvyks",
                symbol: "truck.box.fill",
                colors: [Color(hex: 0x34D399), Color(hex: 0x059669)],
                action: { screen = .orders }))
        }
        if app.has("waybills") {
            list.append(HomeTile(
                id: "keliones-lapai", title: "Kelionės lapai",
                hint: waybillsPending > 0 ? "Laukia patvirtinimo: \(waybillsPending)" : "Rodmenys, kuras, tepalai",
                symbol: "fuelpump.fill",
                colors: [Color(hex: 0x94A3B8), Color(hex: 0x475569)],
                action: { screen = .waybills }))
        }
        if app.has("materials") {
            list.append(HomeTile(
                id: "medziagos", title: "Medžiagos", hint: "Gauta, sunaudota, poreikis",
                symbol: "shippingbox.fill",
                colors: [Color(hex: 0xFB923C), Color(hex: 0xEA580C)],
                action: { screen = .materials }))
        }
        list.append(HomeTile(
            id: "objektas", title: "Mano objektai",
            hint: mine > 0 ? "\(mine) objekt." : "Pasirinkti objektą", symbol: "mappin.and.ellipse",
            colors: [Color(hex: 0xA78BFA), Color(hex: 0x7C3AED)],
            action: { picking = true }))
        if app.has("ivaz") {
            list.append(HomeTile(
                id: "vaztarasciai", title: "Važtaraščiai",
                hint: ivazNew > 0 ? "Nauji: \(ivazNew)" : "i.VAZ ir vietiniai", symbol: "doc.text.fill",
                colors: [Color(hex: 0x22D3EE), Color(hex: 0x0891B2)],
                action: { screen = .ivaz }))
        }
        // Kitos programėlės dalys (veb „Daugiau" → kitos programėlės).
        if app.has("drivers") {
            list.append(HomeTile(
                id: "lapas", title: "Kelionės lapas", hint: "Mechanizatoriams ir vairuotojams",
                symbol: "steeringwheel",
                colors: [Color(hex: 0x818CF8), Color(hex: 0x4338CA)],
                action: { app.space = .lapas }))
        }
        if app.has("selfservice") {
            list.append(HomeTile(
                id: "mano", title: "Mano savitarna", hint: "Valandos, atostogos, dokumentai",
                symbol: "person.crop.circle.fill",
                colors: [Color(hex: 0x38BDF8), Color(hex: 0x0369A1)],
                action: { app.space = .mano }))
        }

        // Pagal pareigas svarbiausia plytelė — pirma.
        var lead = ""
        if app.me?.position == Position.td { lead = "technika" }
        if app.me?.position == Position.pv { lead = "darbai" }
        // Priminimai — visada pirmi, po jų — pareigų plytelė.
        let first = ["priminimai", lead].filter { !$0.isEmpty }
        var sorted: [HomeTile] = []
        for id in first { sorted += list.filter { $0.id == id } }
        return sorted + list.filter { !first.contains($0.id) }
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

    /// „Mano valandos" duomenys, jei jie — pasirinktos dienos.
    private var currentMyDay: MyDay? {
        guard let myDay, String(myDay.date.prefix(10)) == app.date.description else { return nil }
        return myDay
    }

    /// Plytelių užuominos: klaidos nerodomos (modulis gali būti išjungtas ar neprieinamas).
    private func loadHints() async {
        let api = app.api
        let date = app.date.description
        if let d = try? await api.get("/api/field/my-day", query: ["date": date], as: MyDay.self) { myDay = d }
        if app.has("reminders"), let r = try? await api.get("/api/reminders", as: Reminders.self) {
            reminders = r.items.count
        }
        if app.has("ivaz"), let s = try? await api.get("/api/ivaz/status", as: IvazStatus.self) {
            ivazNew = s.counts.new
        }
        // „Kelionės lapo" API reikalauja `X-Keliai-Lapas` (kitaip 401); čia — personalo sesija.
        let lapas = api.adding(headers: ["X-Keliai-Lapas": DriverRules.lapasVersion, "X-Keliai-Staff": "1",
                                         "X-Keliai-Lapas-Screen": "system"])
        if app.has("waybills") && app.has("drivers"),
           let me = try? await lapas.get("/api/driver/me", as: StaffWaybillMe.self) {
            waybillsPending = me.pending ?? 0
        }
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
