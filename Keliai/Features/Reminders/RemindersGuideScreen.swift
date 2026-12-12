import KeliaiKit
import SwiftUI

/// „Kas ką gauna" (veb `/m/priminimai/kas-ka-gauna`): aprašymas, ne nustatymai. Lentelės sudaromos iš
/// tų pačių taisyklių (`ReminderRules`), pareigų užduotys — iš `GET /api/tasks/duties`.
struct RemindersGuideScreen: View {
    @Environment(AppModel.self) private var app
    @State private var rules: [DutyRule] = []

    private var tasks: Bool { app.has("tasks") }

    private var how: HelpSection {
        HelpSection("kaip", "Kaip tai veikia", [
            .paragraph("Priminimų niekas nerašo ranka — sistema pati tikrina duomenis (planą, faktą, valandas, pasiūlymus) ir rodo kiekvienam, kas jam nepadaryta. Padarius darbą priminimas dingsta pats. Matoma: kompiuteryje — varpelis viršuje, telefone — plytelė „Priminimai\" ir skaičius ant „Daugiau\"; įsijungus pranešimus — ir kaip pranešimas telefone nustatytu laiku."),
            .paragraph("Kiekvienas gali pasikeisti, ką gauti ir kada: „Priminimai\" → „Ką ir kada priminti\". Žemiau — kas rodoma numatytai, kol žmogus nieko nekeitė."),
        ])
    }

    private var taskSection: HelpSection {
        HelpSection("uzduotys", "Užduotys", [
            .paragraph("**Paskirtos užduotys.** Užduotį gali sukurti kiekvienas: sau (kaip priminimą — „Užduotys\" viršuje, „Nauja užduotis sau\") arba kitam žmogui (ką, kuriame objekte, iki kada). Ji atsiranda to žmogaus priminimuose — kitam ir kaip pranešimas telefone iš karto — ir rodoma, kol pažymima „Atlikta\". Praėjus terminui paskyrusiojo priminimuose matyti, kas vėluoja. Šių priminimų nustatymuose išjungti negalima."),
            .paragraph("**Pareigų užduotys.** Pasikartojančios (kas savaitę ar kas mėnesį) visiems tų pareigų žmonėms; kiekvienas pažymi „Atlikta\" už save. Jas kuria administratorius skiltyje **Užduotys → Pareigų užduotys**."),
        ])
    }

    private var push: HelpSection {
        HelpSection("pranesimai", "Pranešimai į telefoną", [
            .paragraph("Įjungiama kiekviename telefone vieną kartą: „Priminimai\" → „Įjungti pranešimus\" → leisti. iPhone — pirmiau „Bendrinti\" → „Pridėti į pradžios ekraną\" ir atidaryti programą iš ten. Pranešimas siunčiamas tik tada, kai yra ką priminti, darbo dienomis (arba pirmadieniais) pasirinktu laiku; apie naują užduotį — iš karto."),
        ])
    }

    /// Pastaba po pareigų lentele; ne vadovui su užduočių moduliu — ir apie pareigų užduotis.
    private var footnote: String {
        let base = "„Mano objektuose\" — tik tiems, kurie yra objekto darbų vadovai. Darbų vadovas be nurodytų pareigų gauna tą patį, kaip DV. Valandų priminimas numatytai išjungtas — piloto metu valandos sistemoje dar nevedamos."
        let manager = app.me?.isManager ?? false
        if tasks && !manager {
            return base + " Pareigų užduotys čia — tik tos, kurios skirtos jums (visas mato vadovai)."
        }
        return base
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HelpSectionCard(section: how)
                ReminderKindsCard()
                ReminderPositionsCard(rules: rules, tasks: tasks, footnote: footnote)
                if tasks {
                    HelpSectionCard(section: taskSection)
                }
                HelpSectionCard(section: push)
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Kas ką gauna")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    /// Veikiančios pareigų užduotys; klaida nerodoma (lentelė lieka be jų).
    private func load() async {
        guard tasks else { return }
        if let d = try? await app.api.get("/api/tasks/duties", as: Duties.self) {
            rules = d.items.filter { $0.active ?? false }
        }
    }
}

/// Skyrius „Priminimai": kiekviena rūšis — kas tai, kam, kaip dingsta.
private struct ReminderKindsCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Priminimai")
                .font(.headline)
                .foregroundStyle(Theme.text)
            ForEach(ReminderRules.kinds.indices, id: \.self) { i in
                if i > 0 {
                    Divider()
                }
                ReminderKindRow(kind: ReminderRules.kinds[i])
            }
        }
        .moduleCard()
    }
}

private struct ReminderKindRow: View {
    let kind: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(ReminderRules.title(kind))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.text)
            Text(ReminderRules.hint(kind))
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            ReminderLabeled(label: "Kam: ", text: ReminderRules.who(kind))
            ReminderLabeled(label: "Dingsta: ", text: ReminderRules.closes(kind))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Pilkas pavadinimas ir tekstas vienoje pastraipoje.
private struct ReminderLabeled: View {
    let label: String
    let text: String

    private var content: AttributedString {
        var head = AttributedString(label)
        head[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = Theme.muted
        head.append(AttributedString(text))
        return head
    }

    var body: some View {
        Text(content)
            .font(.subheadline)
            .foregroundStyle(Theme.text)
    }
}

/// Skyrius „Pagal pareigas": vebe — lentelė, telefone — po kortelę kiekvienoms pareigoms.
private struct ReminderPositionsCard: View {
    let rules: [DutyRule]
    let tasks: Bool
    let footnote: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pagal pareigas")
                .font(.headline)
                .foregroundStyle(Theme.text)
            ForEach(ReminderRules.positions, id: \.self) { position in
                Divider()
                ReminderPositionRow(position: position, tasks: tasks, duties: duties(position))
            }
            Text(footnote)
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .moduleCard()
    }

    private func duties(_ position: String) -> [DutyRule] {
        rules.filter { ($0.positions ?? []).contains(position) }
    }
}

private struct ReminderPositionRow: View {
    let position: String
    let tasks: Bool
    let duties: [DutyRule]

    private func titles(_ kinds: [String]) -> String {
        let text = kinds.map { ReminderRules.title($0) }.joined(separator: "; ")
        return text.isEmpty ? "—" : text
    }

    private var defaults: String {
        titles(ReminderRules.defaultKinds(position: position, roles: ReminderRules.guideRoles(position)))
    }

    private var optional: String {
        titles(ReminderRules.optionalKinds(position: position))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(position)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
            Text(Position(rawValue: position).label)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            ReminderPositionField(label: "Įjungta numatytai", text: defaults, muted: false)
            ReminderPositionField(label: "Galima įsijungti", text: optional, muted: true)
            if tasks {
                Text("Pareigų užduotys")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 2)
                if duties.isEmpty {
                    Text("—")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                }
                ForEach(duties) { rule in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(rule.title)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                        if let schedule = rule.schedule, !schedule.isEmpty {
                            Text(schedule)
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Lentelės stulpelis kaip eilutė: pavadinimas ir reikšmė.
private struct ReminderPositionField: View {
    let label: String
    let text: String
    let muted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .padding(.top, 2)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(muted ? Theme.muted : Theme.text)
        }
    }
}
