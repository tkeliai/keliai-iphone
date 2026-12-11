import KeliaiKit
import SwiftUI

/// Savitarnos kabinetas: antraštė su žmogumi, pradžia su plytelėmis, iš jos — skiltys (kaip veb telefone).
struct ManoCabinetView: View {
    @Environment(ManoModel.self) private var mano
    let me: ManoMe

    /// Skiltis, kurios žmogui nebėra (modulis išjungtas) — pradžia.
    private var tab: ManoTab { mano.tab.shown(me) ? mano.tab : .home }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ManoSystemLink(title: "Grįžti į sistemą", symbol: "arrow.left")
                    if tab != .home { back }
                    section
                    footer
                }
                .padding(16)
            }
            .id(tab)
            .refreshable {
                mano.refresh()
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
        }
        .background(Theme.background)
        .task {
            // Neveikimo riba: ekrane neturi likti duomenų, kai serveris sesiją jau baigė.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                mano.checkIdle()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Avatar(name: me.name, size: 44)
                .overlay(Circle().stroke(companyColor, lineWidth: 2))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: me.name)
                    .font(.headline)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Text(verbatim: "Mano savitarna · \(me.company.shortName)")
                    .font(.caption)
                    .foregroundStyle(Theme.avatar)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.header)
    }

    private var companyColor: Color {
        if let hex = ManoFormat.hexColor(me.company.color) { return Color(hex: hex) }
        return Theme.avatar
    }

    private var back: some View {
        Button {
            mano.tab = .home
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.left")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 36, height: 36)
                    .background(Color.white, in: Circle())
                    .overlay(Circle().stroke(Theme.border))
                Text(verbatim: tab.title)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tab.title) — atgal į pradžią")
    }

    @ViewBuilder
    private var section: some View {
        switch tab {
        case .home:
            ManoHomeView(me: me)
        case .leave:
            ManoLeaveView()
        case .documents:
            ManoDocumentsView()
        case .familiarizations:
            if me.sections.acks { ManoAcksView() }
            if me.sections.familiarizations { ManoFamiliarizationsView() }
        case .hours:
            ManoHoursView()
        case .profile:
            ManoProfileView()
        case .security:
            ManoSecurityView(me: me)
        }
    }

    private var footer: some View {
        HStack(alignment: .top, spacing: 12) {
            Label("Čia tik jūsų duomenys", systemImage: "lock")
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .padding(.top, 8)
            Spacer(minLength: 0)
            ManoLogoutButton()
        }
        .padding(.top, 4)
    }
}

// MARK: - Pradžia

/// Pradžia: kas laukia žmogaus ir plytelės į skiltis (`GET /api/self/home`).
struct ManoHomeView: View {
    @Environment(ManoModel.self) private var mano
    let me: ManoMe

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ManoSection("/api/self/home") { (h: ManoHome) in
            VStack(alignment: .leading, spacing: 12) {
                if h.waiting > 0 { waitingBanner(h) }
                LazyVGrid(columns: columns, spacing: 12) {
                    ManoTile(tab: .leave,
                             value: h.balance.map { ManoFormat.days($0.balance) },
                             unit: "d. liko",
                             empty: "Likutis čia nerodomas",
                             hint: leaveHint(h),
                             note: h.nextLeave?.pending == true ? "(laukia patvirtinimo)" : nil)
                    if me.sections.familiarizations || me.sections.acks {
                        ManoTile(tab: .familiarizations,
                                 value: h.waiting > 0 ? String(h.waiting) : nil,
                                 unit: "laukia",
                                 empty: "Viskas atlikta",
                                 hint: h.overdue > 0 ? "Vėluoja: \(h.overdue)" : nil,
                                 alert: true)
                    }
                    if me.sections.documents {
                        ManoTile(tab: .documents,
                                 value: h.documentsExpired > 0 ? String(h.documentsExpired)
                                     : (h.ending > 0 ? String(h.ending) : nil),
                                 unit: h.documentsExpired > 0 ? "reikia atnaujinti" : "baigiasi",
                                 empty: "Terminų įspėjimų nėra",
                                 hint: h.documentsExpired > 0
                                     ? "Pasibaigę: \(h.documentsExpired)"
                                     : (h.documentsEnding > 0 ? "Per artimiausias 60 d." : nil),
                                 alert: h.documentsExpired > 0)
                    }
                    if let minutes = h.monthMinutes {
                        ManoTile(tab: .hours, value: Format.hours(minutes), unit: "val.", empty: "",
                                 hint: "Šį mėnesį")
                    }
                    ManoTile(tab: .profile, value: nil, unit: "", empty: "", hint: "Pareigos, vadovas, telefonas")
                    ManoTile(tab: .security, value: nil, unit: "", empty: "", hint: "Mano prisijungimai")
                }
            }
        }
    }

    private func leaveHint(_ h: ManoHome) -> String? {
        if let next = h.nextLeave { return "Artimiausios: \(ManoFormat.dayRange(next.from, next.to))" }
        return h.balance == nil ? nil : "Apytikslis — tikslų žino personalas"
    }

    private func waitingBanner(_ h: ManoHome) -> some View {
        let word = ManoFormat.plural(h.waiting, "dokumentas laukia", "dokumentai laukia", "dokumentų laukia")
        return Button {
            mano.tab = .familiarizations
        } label: {
            HStack(spacing: 12) {
                Image(systemName: ManoTab.familiarizations.symbol)
                    .font(.title3)
                    .foregroundStyle(Theme.submitted)
                    .frame(width: 40, height: 40)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(h.waiting) \(word) jūsų susipažinimo")
                        .font(.subheadline.bold())
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.leading)
                    Text(verbatim: h.overdue > 0 ? "Vėluoja: \(h.overdue)" : "Atidarykite ir susipažinkite")
                        .font(.caption)
                        .foregroundStyle(Theme.submitted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(Theme.submitted)
            }
            .padding(14)
            .background(Theme.submittedBackground, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

/// Pradžios plytelė: skilties pavadinimas, skaičius (arba `empty`) ir paaiškinimas.
struct ManoTile: View {
    @Environment(ManoModel.self) private var mano

    let tab: ManoTab
    /// Skaičius; `nil` — vietoj jo `empty`.
    let value: String?
    let unit: String
    let empty: String
    let hint: String?
    /// Gintarinis priedas prie paaiškinimo.
    var note: String?
    /// Paaiškinimas raudonas (vėluoja, pasibaigę).
    var alert = false

    var body: some View {
        Button {
            mano.tab = tab
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: tab.symbol)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.primary)
                        .frame(width: 38, height: 38)
                        .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
                    Text(verbatim: tab.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if let value {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: value)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Theme.text)
                        Text(verbatim: unit)
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                    }
                } else if !empty.isEmpty {
                    Text(verbatim: empty)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
                if let hint {
                    Text(verbatim: hint)
                        .font(.caption)
                        .foregroundStyle(alert ? Theme.error : Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                if let note {
                    Text(verbatim: note)
                        .font(.caption)
                        .foregroundStyle(Theme.submitted)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
        }
        .buttonStyle(.plain)
    }
}
