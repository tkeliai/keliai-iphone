import KeliaiKit
import SwiftUI

private struct LapasNearItem: Identifiable {
    let id: String
    let at: Double
    let location: DriverLocation?
    let place: DriverNearPlace?
}

private struct LapasTodayPlace: Identifiable {
    let id: String
    let place: DriverPlace
}

/// Vietos pasirinkimas (`PlaceList`): arti jūsų, šiandien lankytos, paskirtos, paieška, vieta tekstu, kitas darbas.
struct LapasPlaceList: View {
    let day: DriverDay
    let near: DriverNear?
    var sitesOnly = false
    let locating: Bool
    let onPick: (DriverPlace) -> Void
    @State private var search = ""
    @State private var custom = ""
    @State private var locationsOpen = false
    @State private var activitiesOpen = false
    @State private var customId: String?
    @State private var detail = ""

    private func free(_ text: String) { onPick(DriverPlace.free(text)) }

    private var locations: [DriverLocation] { sitesOnly ? [] : (day.locations ?? []) }
    private var nearLocations: [DriverLocation] { sitesOnly ? [] : (near?.locations ?? []) }

    private var nearItems: [LapasNearItem] {
        var items: [LapasNearItem] = nearLocations.map { l in
            LapasNearItem(id: "l" + l.id, at: l.here == true ? -1 : (l.meters ?? 0), location: l, place: nil)
        }
        for p in near?.places ?? [] {
            items.append(LapasNearItem(id: "p" + p.id, at: p.meters, location: nil, place: p))
        }
        return items.sorted { $0.at < $1.at }
    }

    /// Šiandien jau lankytos vietos — pasikartojantiems reisams vienu paspaudimu.
    private var todays: [LapasTodayPlace] {
        let active = Set(day.sites.map(\.id))
        var seen = Set<String>()
        var out: [LapasTodayPlace] = []
        for t in day.trips where (t.activityId ?? "").isEmpty {
            if let site = t.site {
                if !active.contains(site.id) { continue }
            } else if sitesOnly {
                continue
            }
            let key = t.site?.id ?? t.text
            if seen.insert(key).inserted { out.append(LapasTodayPlace(id: key, place: DriverPlace.saved(t))) }
        }
        return out
    }

    private func siteRow(_ s: DriverSiteRef, hint: String? = nil) -> some View {
        LapasRow(action: { onPick(DriverPlace.site(s)) }) {
            Text(s.code).font(.subheadline.weight(.bold)).foregroundStyle(Theme.primary)
            Text(s.short).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if let hint { Text(hint).font(.caption).foregroundStyle(Theme.muted) }
        }
    }

    private func locationRow(_ l: DriverLocation, hint: String) -> some View {
        LapasRow(action: { free(l.name) }) {
            Text(l.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(hint).font(.caption).foregroundStyle(Theme.muted)
        }
    }

    private func summary(_ names: [String]) -> String {
        names.prefix(2).joined(separator: ", ") + (names.count > 2 ? "…" : "")
    }

    var body: some View {
        let s = search.trimmingCharacters(in: .whitespaces).lowercased()
        let todays = self.todays
        let nearIds = Set((near?.places ?? []).map(\.id))
        let suggested = day.suggested.filter { x in
            !nearIds.contains(x.id) && !todays.contains { $0.place.siteId == x.id }
        }
        let recent = day.recent.filter { t in
            !todays.contains { $0.place.siteId == nil && $0.place.text == t }
        }
        VStack(alignment: .leading, spacing: 10) {
            if locating {
                Label("Nustatoma vieta…", systemImage: "location.circle")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            if !nearItems.isEmpty {
                LapasLabel(nearLocations.isEmpty ? "Artimiausi objektai" : "Arti jūsų: vietos ir objektai")
                LapasList {
                    // Vieta, kurioje esate („čia"), — pirmiausia; kitos — nuo artimiausios.
                    ForEach(nearItems) { item in
                        if let l = item.location {
                            locationRow(l, hint: DriverRules.placeKind(l.kind) + " · "
                                + (l.here == true ? "čia" : DriverRules.metersText(l.meters ?? 0)))
                        } else if let p = item.place {
                            siteRow(p.site, hint: p.meters <= DriverRules.atSiteMeters ? "čia"
                                : DriverRules.metersText(p.meters))
                        }
                    }
                }
            }
            if !todays.isEmpty {
                LapasLabel(day.date == day.today ? "Šiandien jau buvote" : "Tą dieną jau buvote")
                LapasList {
                    ForEach(todays) { item in
                        LapasRow(action: { onPick(item.place) }) {
                            Text(item.place.label).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            if !suggested.isEmpty {
                LapasLabel("Paskirta ar neseniai dirbta")
                LapasList { ForEach(suggested) { siteRow($0) } }
            }
            LapasLabel("Objektas")
            LapasSearch(placeholder: locations.isEmpty ? "Ieškoti objekto: kodas arba pavadinimas"
                : "Ieškoti: objekto kodas, pavadinimas ar vieta", text: $search)
            if !s.isEmpty { found(s) }
            if !sitesOnly {
                LapasLabel("Kita vieta ar maršrutas")
                if !recent.isEmpty {
                    LapasFlow {
                        ForEach(recent, id: \.self) { t in
                            LapasChip(title: t) { free(t) }
                        }
                    }
                }
                inline(placeholder: "pvz. Telšiai–Pikeliai–Telšiai, karjeras, bazė", text: $custom,
                       limit: DriverRules.tripTextMax) {
                    free(custom.trimmingCharacters(in: .whitespaces))
                }
                if !locations.isEmpty {
                    LapasFold(title: "Vietos", summary: summary(locations.map(\.name)), open: locationsOpen) {
                        locationsOpen.toggle()
                    }
                    if locationsOpen {
                        LapasList {
                            ForEach(locations) { l in
                                locationRow(l, hint: DriverRules.placeKind(l.kind))
                            }
                        }
                    }
                }
                // Pačioje apačioje ir sutraukta (v70): renkamasi rečiau nei objektas ar maršrutas.
                if let activities = day.activities, !activities.isEmpty { activityChoices(activities) }
            }
        }
    }

    @ViewBuilder private func found(_ s: String) -> some View {
        // Ieškoma ir trumpame, ir pilname pavadinime (v70).
        let sites = Array(day.sites.filter { x in
            "\(x.code) \(x.shortName ?? "") \(x.name)".lowercased().contains(s)
        }.prefix(30))
        let places = locations.filter { l in
            "\(l.name) \(l.address ?? "") \(DriverRules.placeKind(l.kind))".lowercased().contains(s)
        }
        if sites.isEmpty, places.isEmpty {
            LapasHint(locations.isEmpty ? "Objekto nerasta." : "Nieko nerasta.")
        } else {
            LapasList {
                ForEach(places) { l in
                    locationRow(l, hint: DriverRules.placeKind(l.kind))
                }
                ForEach(sites) { siteRow($0) }
            }
        }
    }

    private func inline(placeholder: String, text: Binding<String>, limit: Int, done: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: text)
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
                .onChange(of: text.wrappedValue) { _, value in
                    if value.count > limit { text.wrappedValue = String(value.prefix(limit)) }
                }
            Button("Gerai", action: done)
                .buttonStyle(PillButtonStyle(filled: true))
                .disabled(text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    @ViewBuilder private func activityChoices(_ activities: [DriverActivity]) -> some View {
        // Sutraukta (v70): dažniausiai renkamasi objektas, o darbų sąrašas tik užima vietą.
        LapasFold(title: "Kitas darbas", summary: summary(activities.map(\.name)), open: activitiesOpen) {
            activitiesOpen.toggle()
        }
        if activitiesOpen {
            LapasFlow {
                ForEach(activities) { a in
                    LapasChip(title: a.name, on: customId == a.id) {
                        if a.requiresText {
                            customId = a.id
                        } else {
                            onPick(DriverPlace.activity(a))
                        }
                    }
                }
            }
            if let other = activities.first(where: { $0.id == customId }) {
                inline(placeholder: "Aprašykite darbą", text: $detail,
                       limit: max(1, DriverRules.tripTextMax - other.name.count - 2)) {
                    onPick(DriverPlace.activity(other, detail: detail.trimmingCharacters(in: .whitespaces)))
                }
            }
        }
    }
}

/// Vietos pasirinkimas su telefono vieta (šiandienos lapui) arba be jos (kitos dienos lapui).
struct LapasNearPlaces: View {
    let session: LapasSession
    let day: DriverDay
    var sitesOnly = false
    let onPick: (DriverPlace) -> Void
    @State private var position = LapasPositionModel()

    var body: some View {
        LapasPlaceList(day: day, near: position.near, sitesOnly: sitesOnly, locating: position.locating, onPick: onPick)
            .task { position.start(api: session.api, machineId: day.machine.id) }
    }
}
