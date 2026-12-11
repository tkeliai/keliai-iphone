import KeliaiKit
import SwiftUI

// MARK: - Atostogos

/// Atostogų likutis, prašymai Vecticum ir nedarbingumas (`GET /api/self/leave`).
struct ManoLeaveView: View {
    var body: some View {
        ManoSection("/api/self/leave") { (l: ManoLeave) in
            VStack(alignment: .leading, spacing: 14) {
                if let balance = l.balance {
                    ManoPanel("Likutis") {
                        ManoNote(text: "Apskaičiuota pagal Vecticum įrašus \(l.asOf ?? "") — apytikslis; tikslų likutį "
                            + "žino personalas.")
                        ManoRows(count: balance.count) { i in
                            balanceRow(balance[i])
                        }
                    }
                }
                ManoPanel("Mano prašymai Vecticum") {
                    if l.requests.isEmpty {
                        ManoNote(text: "Prašymų nėra.")
                    } else {
                        ManoRows(count: l.requests.count) { i in
                            requestRow(l.requests[i])
                        }
                    }
                    ManoNote(text: "Naujus prašymus kol kas teikite kaip įprasta (Vecticum ar personalui).")
                }
                if let sick = l.sick {
                    ManoPanel("Nedarbingumas") {
                        if sick.isEmpty {
                            ManoNote(text: "Įrašų nėra.")
                        } else {
                            ForEach(sick.indices, id: \.self) { i in
                                Text(verbatim: ManoFormat.dayRange(sick[i].from, sick[i].to))
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.text)
                            }
                        }
                    }
                }
            }
        }
    }

    private func balanceRow(_ r: ManoLeave.Row) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: r.type)
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                Text(verbatim: ManoFormat.days(r.balance))
                    .font(.title3.bold())
                    .foregroundStyle(Theme.text)
                Text("d.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
            }
            ManoNote(text: "suplanuota \(ManoFormat.days(r.planned ?? 0)) d. · laukia patvirtinimo "
                + "\(ManoFormat.days(r.pending ?? 0)) d. · po suplanuotų \(ManoFormat.days(r.after ?? r.balance)) d.")
        }
    }

    private func requestRow(_ r: ManoLeave.Request) -> some View {
        var main = r.type
        if let from = r.from, let to = r.to { main += " · \(ManoFormat.dayRange(from, to))" }
        if let days = r.days { main += " · \(ManoFormat.days(days)) d." }
        var state = r.stateText
        if let regNo = r.regNo, !regNo.isEmpty { state += " · \(regNo)" }
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: main)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
            ManoNote(text: state)
        }
    }
}

// MARK: - Dokumentai

/// Dokumentai, pažymėjimai ir išsilavinimas (`GET /api/self/documents`).
struct ManoDocumentsView: View {
    var body: some View {
        ManoSection("/api/self/documents") { (d: ManoDocuments) in
            VStack(alignment: .leading, spacing: 14) {
                ManoPanel("Dokumentai ir pažymėjimai") {
                    if d.documents.isEmpty {
                        ManoNote(text: "Dokumentų nėra.")
                    } else {
                        ManoRows(count: d.documents.count) { i in
                            documentRow(d.documents[i])
                        }
                    }
                    ManoNote(text: "Numeriai ir failų kopijos čia nerodomi. Naują pažymėjimą atneškite personalui.")
                }
                if !d.education.isEmpty {
                    ManoPanel("Išsilavinimas") {
                        ForEach(d.education.indices, id: \.self) { i in
                            Text(verbatim: d.education[i].text)
                                .font(.subheadline)
                                .foregroundStyle(Theme.text)
                        }
                    }
                }
            }
        }
    }

    private func documentRow(_ x: ManoDocuments.Document) -> some View {
        let color: Color = x.ending == "expired" ? Theme.error : (x.ending == "soon" ? Theme.warning : Theme.muted)
        return VStack(alignment: .leading, spacing: 2) {
            (Text(verbatim: x.type + " ").foregroundColor(Theme.text)
                + Text(verbatim: x.categoryText).font(.caption).foregroundColor(Theme.muted))
                .font(.subheadline)
            if !x.datesText.isEmpty {
                ManoNote(text: x.datesText, color: color)
            }
        }
    }
}

// MARK: - Susipažinimai Vecticum

/// Susipažinimai, kurie pasirašomi Vecticum sistemoje (`GET /api/self/familiarizations`).
struct ManoFamiliarizationsView: View {
    var body: some View {
        ManoSection("/api/self/familiarizations") { (f: ManoFamiliarizations) in
            ManoPanel("Susipažinimai Vecticum sistemoje") {
                if f.items.isEmpty {
                    ManoNote(text: "Susipažinimų nėra.")
                } else {
                    ManoRows(count: f.items.count) { i in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: f.items[i].title)
                                .font(.subheadline)
                                .foregroundStyle(Theme.text)
                            ManoNote(text: f.items[i].stateText,
                                     color: f.items[i].overdue == true ? Theme.error : Theme.muted)
                        }
                    }
                }
                ManoNote(text: "Su šiais dokumentais susipažįstama ir pasirašoma Vecticum sistemoje.")
            }
        }
    }
}

// MARK: - Valandos

/// Mėnesio darbo valandos iš žiniaraščio (`GET /api/self/hours?month=YYYY-MM`).
struct ManoHoursView: View {
    @State private var month = LocalDate.today().monthString

    /// Šis mėnuo Vilniuje — toliau į priekį nelistoma.
    private var current: String { LocalDate.today().monthString }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Button {
                    month = ManoFormat.shiftMonth(month, by: -1)
                } label: {
                    Image(systemName: "chevron.left").frame(width: 28, height: 24)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Ankstesnis mėnuo")
                Text(verbatim: month)
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                Button {
                    month = ManoFormat.shiftMonth(month, by: 1)
                } label: {
                    Image(systemName: "chevron.right").frame(width: 28, height: 24)
                }
                .buttonStyle(.bordered)
                .disabled(month >= current)
                .accessibilityLabel("Kitas mėnuo")
            }
            ManoSection("/api/self/hours", query: ["month": month]) { (h: ManoHours) in
                ManoPanel {
                    if !h.linked {
                        ManoNote(text: "Žiniaraščio kortelės nėra.")
                    } else if h.days.isEmpty {
                        ManoNote(text: "Šį mėnesį įrašų nėra.")
                    } else {
                        ManoRows(count: h.days.count) { i in
                            dayRow(h.days[i])
                        }
                        Text(verbatim: "Iš viso: \(Format.hours(h.totalMinutes)) val.")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.text)
                    }
                    ManoNote(text: "Pastebėjote klaidą — praneškite savo darbų vadovui.")
                }
            }
        }
    }

    private func dayRow(_ d: ManoHours.Day) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(verbatim: d.date)
                    .font(.subheadline.bold())
                    .monospacedDigit()
                Spacer(minLength: 8)
                Text(verbatim: "\(Format.hours(d.minutes)) val.")
                    .font(.subheadline)
            }
            .foregroundStyle(Theme.text)
            ForEach(d.entries.indices, id: \.self) { i in
                ManoNote(text: "\(d.entries[i].site) · \(Format.hours(d.entries[i].minutes)) val. · "
                    + d.entries[i].statusText)
            }
        }
    }
}

// MARK: - Profilis

/// Mano duomenys, vadovai ir pareigų istorija (`GET /api/self/profile`).
struct ManoProfileView: View {
    var body: some View {
        ManoSection("/api/self/profile") { (p: ManoProfile) in
            VStack(alignment: .leading, spacing: 14) {
                ManoPanel("Mano duomenys") {
                    row("Įmonė", p.company)
                    row("Pareigos", p.jobTitle)
                    row("Skyrius", p.unit)
                    row("Tabelio nr.", p.employeeNo)
                    row("Dirba nuo", p.hireDate)
                    row("Darbo telefonas", p.workPhone)
                    row("Prisijungimo numeris", p.loginPhone)
                    ManoNote(text: "Duomenys netikslūs — kreipkitės į personalą (jie keičiami Vecticum).")
                }
                ManoPanel("Vadovai") {
                    if let manager = p.manager {
                        ManoPersonView(label: "Tiesioginis vadovas", person: manager)
                    } else {
                        ManoNote(text: "Vadovas struktūroje nenurodytas.")
                    }
                    if let substitute = p.managerSubstitute {
                        ManoPersonView(label: "Pavaduojantis", person: substitute)
                    }
                    ForEach(p.chain.indices, id: \.self) { i in
                        ManoPersonView(label: i == 0 ? "Aukštesni vadovai" : "", person: p.chain[i])
                    }
                }
                if !p.jobs.isEmpty {
                    ManoPanel("Pareigų istorija") {
                        ForEach(p.jobs.indices, id: \.self) { i in
                            Text(verbatim: p.jobs[i].text)
                                .font(.subheadline)
                                .foregroundStyle(Theme.text)
                        }
                    }
                }
            }
        }
    }

    private func row(_ label: String, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: label)
                .foregroundStyle(Theme.muted)
                .frame(width: 150, alignment: .leading)
            Text(verbatim: value ?? "—")
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
    }
}

/// Vadovo kortelė: vardas, pareigos, skyrius, darbo telefonas ir el. paštas.
struct ManoPersonView: View {
    let label: String
    let person: ManoContact

    private var phoneURL: URL? {
        guard let phone = person.phone, !phone.isEmpty else { return nil }
        return URL(string: "tel:" + phone.filter { !$0.isWhitespace })
    }

    private var mailURL: URL? {
        guard let email = person.email, !email.isEmpty else { return nil }
        return URL(string: "mailto:" + email.filter { !$0.isWhitespace })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !label.isEmpty { ManoNote(text: label) }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: person.name)
                    .font(.subheadline.bold())
                    .foregroundStyle(Theme.text)
                if person.away == true {
                    Text("nėra darbe")
                        .font(.caption)
                        .foregroundStyle(Theme.submitted)
                        .padding(.horizontal, 6)
                        .background(Theme.submittedBackground, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            if let jobTitle = person.jobTitle, !jobTitle.isEmpty {
                Text(verbatim: jobTitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            if let unit = person.unit, !unit.isEmpty { ManoNote(text: unit) }
            if let phone = person.phone, let url = phoneURL {
                Link(destination: url) {
                    Text(verbatim: phone).underline()
                }
                .font(.subheadline)
            }
            if let email = person.email, let url = mailURL {
                Link(destination: url) {
                    Text(verbatim: email).underline()
                }
                .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
    }
}

// MARK: - Saugumas

/// Mano prisijungimai ir „Atjungti visus įrenginius“ (`GET /api/self/sessions`, `POST …/logout-all`).
struct ManoSecurityView: View {
    @Environment(ManoModel.self) private var mano
    let me: ManoMe

    @State private var busy = false
    @State private var error: String?

    private var limits: String {
        var text = "Prisijungimas baigiasi po \(me.idleMinutes ?? 0) min. be veiksmų"
        if let expiresAt = me.expiresAt { text += ", vėliausiai \(ManoFormat.dateTime(expiresAt))" }
        return text + "."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ManoPanel("Mano prisijungimai") {
                if mano.logoutAllPending { ManoLogoutAllNotice() }
                ManoNote(text: limits)
                ManoSection("/api/self/sessions") { (s: ManoSessions) in
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(s.sessions) { x in
                            HStack(spacing: 8) {
                                Image(systemName: "iphone")
                                    .foregroundStyle(Theme.muted)
                                Text(verbatim: ManoFormat.dateTime(x.createdAt))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.text)
                                if x.current == true {
                                    Text("šis įrenginys")
                                        .font(.caption)
                                        .foregroundStyle(Theme.primary)
                                }
                            }
                            .font(.subheadline)
                        }
                    }
                }
                Button {
                    Task {
                        busy = true
                        error = await mano.signOut(all: true)
                        busy = false
                    }
                } label: {
                    Label("Atjungti visus įrenginius", systemImage: "rectangle.portrait.and.arrow.right")
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                .disabled(busy)
                if let error { ErrorBanner(message: error) }
            }
            ManoPanel("Kas čia rodoma") {
                Text("Tik jūsų duomenys iš Vecticum ir žiniaraščio. Asmens kodas, banko sąskaita, adresas ir sveikatos duomenys nerodomi. Kiekvienas peržiūrėjimas įrašomas į veiksmų istoriją.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
            }
        }
    }
}
