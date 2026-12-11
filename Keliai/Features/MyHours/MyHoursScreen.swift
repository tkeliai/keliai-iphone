import KeliaiKit
import SwiftUI

private struct HoursTarget: Identifiable {
    let index: Int
    var id: Int { index }
}

/// „Mano valandos" (veb `/m/mano-valandos`): savo valandos per objektus, viena diena.
struct MyHoursScreen: View {
    @Environment(AppModel.self) private var app

    @State private var day: MyDay?
    @State private var loading = false
    @State private var saving = false
    @State private var error: String?
    @State private var editing: HoursTarget?
    @State private var spreading = false

    private var loadKey: String { "\(app.date.description)|\(app.revision)" }
    /// Tik pasirinktos dienos duomenys — pakeitus dieną senos rodyti ir į ją rašyti negalima.
    private var current: MyDay? {
        guard let day, String(day.date.prefix(10)) == app.date.description else { return nil }
        return day
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ModuleDayBar()
                if let error { ErrorBanner(message: error) { Task { await load() } } }
                if let day = current {
                    content(day)
                } else if loading || error == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(24)
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Mano valandos")
        .task(id: loadKey) { await load() }
        .sheet(item: $editing) { target in
            if let day = current, target.index < day.sites.count {
                let s = day.sites[target.index]
                HoursSheet(title: "\(s.siteCode) · \(app.date.short)", minutes: s.minutes,
                           elsewhereMinutes: day.total - s.minutes, disabled: saving) { minutes, _ in
                    set(target.index, minutes)
                }
            }
        }
        .onChange(of: app.date) { _, _ in
            editing = nil
            spreading = false
        }
        .sheet(isPresented: $spreading) {
            if let day = current {
                MyHoursSpreadSheet(day: day) { minutes in
                    Task { await save(minutes) }
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ day: MyDay) -> some View {
        if day.employee == nil {
            NoticeText(text: "Jūsų paskyra nesusieta su darbuotojo kortele — savo valandų čia įvesti negalima. "
                + "Kreipkitės į administratorių: darbuotojo kortelės el. paštas turi sutapti su prisijungimo.")
        } else {
            if day.locked { NoticeText(text: "Mėnuo užrakintas — keisti negalima.") }
            VStack(alignment: .leading, spacing: 2) {
                Text("Iš viso \(Format.hours(day.total)) val.").font(.title3.bold()).foregroundStyle(Theme.text)
                Text("\(day.sites.count) objekt. · riba \(Format.hours(Rules.maxDayMinutes)) val.")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            .moduleCard()
            if day.sites.isEmpty {
                ModuleEmpty(title: "Šiai dienai jūsų objektų nėra: nesate darbų ar projekto vadovas vykdomuose "
                    + "objektuose ir įrašų neturite.")
            } else {
                HStack(spacing: 8) {
                    Button("Kaip vakar") { Task { await save(MyHoursRules.copied(day)) } }
                        .disabled(saving || day.locked || day.previousTotal == 0)
                    Button("Paskirstyti") { spreading = true }
                        .disabled(saving || day.locked || !day.sites.contains { day.editable($0) })
                }
                .buttonStyle(PillButtonStyle())
                Text("Ankstesnė darbo diena (\(IsoStamp.md(day.previousDate))): "
                    + (day.previousTotal > 0 ? "\(Format.hours(day.previousTotal)) val." : "valandų nėra"))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                ForEach(Array(day.sites.enumerated()), id: \.element.siteId) { index, site in
                    siteRow(day, index, site)
                }
            }
        }
    }

    private func note(_ day: MyDay, _ s: MyDay.SiteHours) -> String {
        var parts: [String] = []
        if !s.statusNote.isEmpty { parts.append(s.statusNote) }
        if !s.mine { parts.append("ne jūsų objektas") }
        if s.previousMinutes > 0 { parts.append("vakar \(Format.hours(s.previousMinutes)) val.") }
        return parts.joined(separator: " · ")
    }

    private func siteRow(_ day: MyDay, _ index: Int, _ s: MyDay.SiteHours) -> some View {
        let editable = day.editable(s) && !saving
        let limit = Rules.maxDayMinutes - (day.total - s.minutes)
        let info = note(day, s)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(s.siteCode).font(.subheadline.bold()).foregroundStyle(Theme.primary)
                Text(s.siteName).font(.subheadline).foregroundStyle(Theme.text).lineLimit(2)
            }
            if !info.isEmpty {
                Text(info).font(.caption).foregroundStyle(Theme.muted)
            }
            HStack(spacing: 8) {
                Button {
                    set(index, max(0, s.minutes - 30))
                } label: {
                    Image(systemName: "minus").frame(width: 28)
                }
                .disabled(!editable || s.minutes <= 0)
                .accessibilityLabel("Mažiau")
                Button {
                    editing = HoursTarget(index: index)
                } label: {
                    Text(s.minutes > 0 ? "\(Format.hours(s.minutes)) val." : "—").frame(minWidth: 64)
                }
                .disabled(!editable)
                Button {
                    set(index, min(limit, s.minutes + 30))
                } label: {
                    Image(systemName: "plus").frame(width: 28)
                }
                .disabled(!editable || s.minutes + 30 > limit)
                .accessibilityLabel("Daugiau")
                Spacer(minLength: 0)
            }
            .buttonStyle(PillButtonStyle())
            HStack(spacing: 6) {
                ForEach(MyHoursRules.siteChips, id: \.self) { h in
                    Button("\(h)") { set(index, h * 60) }
                        .buttonStyle(PillButtonStyle(filled: s.minutes == h * 60))
                        .disabled(!editable || h * 60 > limit)
                }
            }
        }
        .moduleCard()
    }

    private func set(_ index: Int, _ minutes: Int) {
        guard let day = current, index < day.sites.count else { return }
        var next = day.sites.map(\.minutes)
        next[index] = minutes
        Task { await save(next) }
    }

    private func save(_ minutes: [Int]) async {
        guard let day = current, !saving else { return }
        error = nil
        switch MyHoursRules.input(day, minutes: minutes) {
        case let .failure(e):
            error = e.message
        case let .success(input):
            guard let input else { return }
            saving = true
            do {
                let saved: MyDay = try await app.api.send("PUT", "/api/field/my-day", body: input)
                if String(saved.date.prefix(10)) == app.date.description { self.day = saved }
                app.changed()
            } catch {
                app.handle(error)
                self.error = moduleMessage(error)
                await load()
            }
            saving = false
        }
    }

    private func load() async {
        let date = app.date.description
        loading = true
        do {
            let d: MyDay = try await app.api.get("/api/field/my-day", query: ["date": date])
            if date == app.date.description {
                day = d
                error = nil
            }
        } catch {
            app.handle(error)
            if date == app.date.description {
                day = nil
                self.error = moduleMessage(error)
            }
        }
        if date == app.date.description { loading = false }
    }
}

/// „Paskirstyti dieną": dienos suma po lygiai pažymėtiems objektams, 0,5 val. žingsniu.
private struct MyHoursSpreadSheet: View {
    let day: MyDay
    let onSave: ([Int]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var total = 480
    @State private var selected: Set<String> = []
    @State private var ready = false

    private var fixed: Int { day.sites.reduce(0) { $0 + (day.editable($1) ? 0 : $1.minutes) } }

    private var result: [Int]? {
        MyHoursRules.spread(total: total, sites: day.sites.map { s in
            (minutes: s.minutes, editable: day.editable(s), selected: selected.contains(s.siteId))
        })
    }

    private var problem: String? {
        if result != nil { return nil }
        if !day.sites.contains(where: { day.editable($0) && selected.contains($0.siteId) }) {
            return "Pažymėkite bent vieną objektą."
        }
        if total < fixed {
            return "Pateiktuose objektuose jau \(Format.hours(fixed)) val. — suma negali būti mažesnė."
        }
        return "Šios sumos nepavyksta padalyti po 0,5 val. — pakeiskite sumą."
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Visos dienos valandos visuose objektuose — po lygiai pažymėtiems, 0,5 val. žingsniu."
                        + (fixed > 0 ? " Pateikta tvirtinti \(Format.hours(fixed)) val. — nekeičiama, įskaičiuojama." : ""))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    HStack(spacing: 8) {
                        Text("Dienos suma").font(.subheadline)
                        Spacer(minLength: 0)
                        Button {
                            total = max(30, total - 30)
                        } label: {
                            Image(systemName: "minus")
                        }
                        .disabled(total <= 30)
                        Text("\(Format.hours(total)) val.").font(.headline).monospacedDigit().frame(minWidth: 70)
                        Button {
                            total = min(Rules.maxDayMinutes, total + 30)
                        } label: {
                            Image(systemName: "plus")
                        }
                        .disabled(total >= Rules.maxDayMinutes)
                    }
                    .buttonStyle(PillButtonStyle())
                    HStack(spacing: 6) {
                        ForEach(MyHoursRules.totalChips, id: \.self) { h in
                            Button("\(h)") { total = h * 60 }
                                .buttonStyle(PillButtonStyle(filled: total == h * 60))
                        }
                    }
                }
                Section {
                    ForEach(Array(day.sites.enumerated()), id: \.element.siteId) { index, s in
                        row(index, s)
                    }
                }
                if let problem {
                    Section { Text(problem).font(.footnote).foregroundStyle(Theme.error) }
                }
            }
            .navigationTitle("Paskirstyti dieną")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Paskirstyti ir įrašyti") {
                        if let result {
                            onSave(result)
                            dismiss()
                        }
                    }
                    .disabled(result == nil)
                }
            }
            .onAppear(perform: prepare)
        }
    }

    private func row(_ index: Int, _ s: MyDay.SiteHours) -> some View {
        let editable = day.editable(s)
        let on = selected.contains(s.siteId)
        let value = result.map { index < $0.count ? $0[index] : 0 } ?? s.minutes
        return Button {
            if on { selected.remove(s.siteId) } else { selected.insert(s.siteId) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: editable ? (on ? "checkmark.square.fill" : "square") : "lock")
                    .foregroundStyle(editable ? Theme.primary : Theme.muted)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(s.siteCode) \(s.siteName)").font(.subheadline).foregroundStyle(Theme.text).lineLimit(2)
                    Text(editable ? (s.minutes > 0 ? "dabar \(Format.hours(s.minutes)) val." : "") : s.statusNote)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Text(value > 0 ? "\(Format.hours(value)) val." : "—")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!editable)
    }

    /// Pradinis pažymėjimas: kur jau yra valandų, kitaip — mano objektai, kitaip — visi keičiami.
    private func prepare() {
        guard !ready else { return }
        ready = true
        let editable = day.sites.filter { day.editable($0) }
        var pick = editable.filter { $0.minutes > 0 }
        if pick.isEmpty { pick = editable.filter(\.mine) }
        if pick.isEmpty { pick = editable }
        selected = Set(pick.map(\.siteId))
    }
}
