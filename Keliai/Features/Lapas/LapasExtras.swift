import KeliaiKit
import PhotosUI
import SwiftUI
import UIKit

// MARK: - Mašinos įspėjimai ir pranešimas apie mašiną

struct LapasMachineWarnings: View {
    let machine: DriverMachine

    private var faultText: String {
        var text = "\(machine.openFaultCount ?? 0) Yra neištaisytas gedimas"
        if let latest = machine.latestFaultText, !latest.isEmpty { text += ": \(latest)" }
        if machine.cannotWorkFault == true { text += ". Pranešta, kad mašina negali dirbti." }
        return text
    }

    private var repairText: String? {
        if let reason = machine.startBlockedReason, !reason.isEmpty { return reason }
        if let until = machine.repairUntil, !until.isEmpty { return "Suplanuotas remontas iki \(until)" }
        return nil
    }

    var body: some View {
        if (machine.openFaultCount ?? 0) > 0 {
            Label(faultText, systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(Theme.warning)
        }
        if let repairText {
            Label(repairText, systemImage: "wrench")
                .font(.caption)
                .foregroundStyle(Theme.warning)
        }
    }
}

/// Daugiaeilis teksto laukas.
struct LapasTextArea: View {
    let label: String
    @Binding var text: String
    var hint: String?
    var disabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
            TextEditor(text: $text)
                .frame(minHeight: 110)
                .padding(6)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
                .disabled(disabled)
            if let hint { Text(hint).font(.caption).foregroundStyle(Theme.muted) }
        }
    }
}

/// „Pranešti apie mašiną": gedimas ar pastaba.
struct LapasMachineReport: View {
    let session: LapasSession
    let machine: DriverMachine
    let onClose: () -> Void
    @State private var cmd: LapasCommand
    @State private var kind = "FAULT"
    @State private var description = ""
    @State private var canWork: Bool?
    @State private var operationId = UUID().uuidString.lowercased()

    init(session: LapasSession, machine: DriverMachine, onClose: @escaping () -> Void) {
        self.session = session
        self.machine = machine
        self.onClose = onClose
        _cmd = State(initialValue: LapasCommand(session: session))
    }

    private var trimmed: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { trimmed.count >= 2 && trimmed.count <= 500 && canWork != nil }

    private func submit() {
        guard valid, !cmd.busy, cmd.notice == nil, let api = session.api, let canWork else { return }
        let body = DriverMachineNoteInput(kind: kind, text: trimmed, canWork: canWork, clientOperationId: operationId)
        let path = "/api/driver/machines/\(machine.id)/notes"
        Task {
            await cmd.run("Pranešimas įrašytas.") {
                try await api.run("POST", path, body: body)
            }
        }
    }

    var body: some View {
        LapasSheet(title: "Pranešti apie mašiną", doneLabel: cmd.notice != nil ? "Uždaryti" : "Atšaukti",
                   onClose: {
                       if !cmd.busy { onClose() }
                   }) {
            Text("\(machine.name) \(machine.plate ?? machine.code ?? "")").font(.headline)
            if let notice = cmd.notice {
                LapasSaved(text: notice)
            } else {
                if let error = cmd.error { ErrorBanner(message: error) }
                LapasLabel("Pranešimo rūšis")
                LapasSeg(options: [("FAULT", "Gedimas"), ("NOTE", "Pastaba")], selection: kind, disabled: cmd.busy) {
                    kind = $0
                }
                LapasTextArea(label: "Ką pastebėjote?", text: $description, hint: "2–500 ženklų", disabled: cmd.busy)
                LapasLabel("Ar mašina gali dirbti?")
                LapasSeg(options: [(true, "Taip"), (false, "Ne")], selection: canWork, disabled: cmd.busy) {
                    canWork = $0
                }
            }
        } footer: {
            if cmd.notice == nil {
                Button {
                    submit()
                } label: {
                    Label(cmd.busy ? "Siunčiama…" : "Pateikti pranešimą", systemImage: "checkmark")
                }
                .buttonStyle(LapasButtonStyle(kind: .primary))
                .disabled(cmd.busy || !valid)
            }
        }
    }
}

// MARK: - „Pranešti" apie programėlę

struct LapasFeedbackRequest: Identifiable {
    let id = UUID()
    /// Ekrano vaizdas (JPEG), nufotografuotas prieš atsidarant langui.
    let shot: Data?
    /// Papildomai: mašina, skirtukas, diena.
    let context: [String: String]
}

@MainActor
enum LapasScreenshot {
    /// Dabartinio lango vaizdas JPEG formatu.
    static func capture() -> Data? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.flatMap(\.windows).first(where: { $0.isKeyWindow }) else { return nil }
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
        let image = renderer.image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
        return image.jpegData(compressionQuality: 0.8)
    }

    /// Nuotrauka iš galerijos — perkoduojama į JPEG (serveris priima JPEG, PNG, WebP).
    static func jpeg(_ data: Data) -> Data? {
        UIImage(data: data)?.jpegData(compressionQuality: 0.85)
    }
}

private struct LapasFeedbackSent {
    let no: Int
    let imageError: String
}

/// „Pranešti" (v78): klaida ar pasiūlymas administratoriui; apačioje — savi pranešimai su atsakymais.
struct LapasFeedback: View {
    let session: LapasSession
    let request: LapasFeedbackRequest
    let onClose: () -> Void
    @State private var cmd: LapasCommand
    @State private var kind = "BUG"
    @State private var text = ""
    @State private var image: Data?
    @State private var photo = false
    @State private var withImage = true
    @State private var picked: PhotosPickerItem?
    @State private var sent: LapasFeedbackSent?
    @State private var mine: [DriverFeedbackItem]?
    @State private var mineError: String?

    private let statusLabels = [
        "NEW": "Naujas",
        "ACCEPTED": "Priimta — bus daroma",
        "DONE": "Padaryta",
        "REJECTED": "Nedarysime",
    ]
    private let kindLabels = ["BUG": "Klaida", "IDEA": "Pasiūlymas"]

    init(session: LapasSession, request: LapasFeedbackRequest, onClose: @escaping () -> Void) {
        self.session = session
        self.request = request
        self.onClose = onClose
        _cmd = State(initialValue: LapasCommand(session: session))
        _image = State(initialValue: request.shot)
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var tooBig: Bool {
        guard let image, withImage else { return false }
        return image.count > DriverRules.feedbackScreenshotMaxBytes
    }
    private var valid: Bool { trimmed.count >= 3 && trimmed.count <= DriverRules.feedbackTextMax && !tooBig }

    private func loadMine() async {
        guard let api = session.api else { return }
        do {
            mine = try await api.get("/api/driver/feedback", as: DriverFeedbackList.self).items
            mineError = nil
        } catch {
            mineError = session.message(error)
        }
    }

    private func send() {
        guard valid, !cmd.busy, let api = session.api else { return }
        var context: [String: String] = [
            "shell": "iOS programėlė",
            "screen": "Kelionės lapas",
            "viewport": "\(Int(UIScreen.main.bounds.width))×\(Int(UIScreen.main.bounds.height))",
            "userAgent": "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
        ]
        for (key, value) in request.context { context[key] = value }
        let body = DriverFeedbackInput(kind: kind, text: trimmed, url: "/lapas", context: context)
        let attachment = withImage ? image : nil
        let name = photo ? "nuotrauka.jpg" : "ekranas.jpg"
        Task {
            let created = await cmd.run {
                try await api.send("POST", "/api/driver/feedback", body: body, as: DriverFeedbackCreated.self)
            }
            guard let created else { return }
            // Pranešimas jau užregistruotas — vaizdo įkėlimo klaida jo nebeatšaukia, tik parodoma.
            var imageError = ""
            if let attachment {
                do {
                    _ = try await api.upload(
                        "/api/driver/feedback/\(created.id)/screenshot",
                        files: [(field: "screenshot", name: name, type: "image/jpeg", data: attachment)],
                        as: Ok.self)
                } catch {
                    let failure = error as? APIError
                    imageError = failure?.status == 0 ? "nėra ryšio." : (failure?.message ?? "nepavyko.")
                }
            }
            sent = LapasFeedbackSent(no: created.no, imageError: imageError)
            await loadMine()
        }
    }

    var body: some View {
        LapasSheet(title: "Pranešti", onClose: onClose) {
            if let sent {
                done(sent)
            } else {
                form
            }
            LapasLabel("Mano pranešimai")
            list
        } footer: {
            if sent == nil {
                Button {
                    send()
                } label: {
                    Label("Siųsti", systemImage: "paperplane")
                }
                .buttonStyle(LapasButtonStyle(kind: .primary))
                .disabled(!valid || cmd.busy)
            }
        }
        .task { await loadMine() }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                picked = nil
                guard let data, let jpeg = LapasScreenshot.jpeg(data) else { return }
                image = jpeg
                photo = true
                withImage = true
            }
        }
    }

    private func done(_ sent: LapasFeedbackSent) -> some View {
        LapasCard {
            Text("Ačiū! Pranešimas #\(sent.no) išsiųstas.").font(.headline)
            LapasHint("Jį gavo sistemos administratorius. Atsakymą matysite čia, sąraše „Mano pranešimai“.")
            if !sent.imageError.isEmpty {
                NoticeText(text: "Vaizdo pridėti nepavyko: \(sent.imageError)")
            }
            Button("Rašyti dar vieną") {
                self.sent = nil
                text = ""
                image = nil
                photo = false
                withImage = false
            }
            .buttonStyle(LapasButtonStyle(kind: .ghost))
        }
    }

    @ViewBuilder private var form: some View {
        LapasHint("Kas neveikia, kas nepatogu ar ką pakeisti — parašykite savais žodžiais. Pranešimą gaus sistemos administratorius.")
        LapasSeg(options: [("BUG", "Klaida"), ("IDEA", "Pasiūlymas")], selection: kind) { kind = $0 }
            .accessibilityLabel("Pranešimo rūšis")
        LapasTextArea(label: kind == "BUG" ? "Kas atsitiko?" : "Ką siūlote?", text: $text)
        if let image {
            HStack(spacing: 10) {
                if let preview = UIImage(data: image) {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 56, height: 80)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.border))
                }
                LapasCheck(title: photo ? "Pridėti nuotrauką" : "Pridėti ekrano vaizdą", on: withImage) {
                    withImage.toggle()
                }
            }
        }
        if tooBig {
            NoticeText(text: "Nuotrauka per didelė (iki 8 MB) — pasirinkite kitą arba nuimkite varnelę.")
        }
        PhotosPicker(selection: $picked, matching: .images) {
            Label(photo ? "Kita nuotrauka" : "Pridėti nuotrauką", systemImage: "camera")
        }
        .buttonStyle(LapasButtonStyle(kind: .ghost))
        if let error = cmd.error { ErrorBanner(message: error) }
    }

    private func head(_ f: DriverFeedbackItem) -> String {
        let day = DriverRules.instant(f.createdAt).map { DriverRules.md(DriverRules.day($0)) } ?? ""
        return "#\(f.no) · \(kindLabels[f.kind] ?? f.kind) · \(day)"
    }

    @ViewBuilder private var list: some View {
        if let mine {
            if mine.isEmpty {
                LapasHint("Dar nieko nepranešėte.")
            } else {
                ForEach(mine) { f in
                    LapasCard {
                        HStack {
                            Text(head(f)).font(.footnote.weight(.semibold))
                            Spacer()
                            Text(statusLabels[f.status] ?? f.status).font(.caption).foregroundStyle(Theme.muted)
                        }
                        Text(f.text).font(.footnote)
                        if let answer = f.answer, !answer.isEmpty {
                            Text("Atsakymas: \(answer)").font(.footnote.weight(.medium))
                        }
                    }
                }
            }
        } else if let mineError {
            ErrorBanner(message: mineError) {
                Task { await loadMine() }
            }
        } else {
            LapasLoading()
        }
    }
}

// MARK: - „Kaip pildyti"

private struct LapasHelpStep: Identifiable {
    let icon: String
    let tone: Color
    let title: String
    let text: String

    var id: String { title }
}

/// „Kaip pildyti" — trumpa instrukcija programėlėje (v63).
struct LapasHelp: View {
    let staff: Bool
    let onClose: () -> Void

    /// Mechanizatoriaus diena — tie patys žingsniai, kaip mygtukai ekrane.
    private let driverSteps: [LapasHelpStep] = [
        LapasHelpStep(icon: "truck.box", tone: Theme.muted, title: "Pasirinkite mašiną",
                      text: "Vieną kartą. Jūsų mašinos — sąrašo viršuje. Pakeisti galima per „Paskyra“ (rutuliukas su inicialais), kai darbas baigtas."),
        LapasHelpStep(icon: "play.fill", tone: Theme.done, title: "Ryte — „Pradėti darbą“",
                      text: "Pasirinkite objektą (artimiausi — viršuje) arba įrašykite maršrutą žodžiais, pvz. „Telšiai–Pikeliai–Telšiai“. Pažymėkite, kad mašiną patikrinote. Laikas įsirašo pats."),
        LapasHelpStep(icon: "mappin.and.ellipse", tone: Theme.primary, title: "Pervažiavote kitur — „Atvykau kitur“",
                      text: "Ankstesnė eilutė užsidaro tuo pačiu laiku, nauja prasideda. Jei visą dieną dirbate vienoje vietoje — šio mygtuko nereikia."),
        LapasHelpStep(icon: "fuelpump", tone: Theme.warning, title: "Pylėte kurą — „Pyliau kurą“",
                      text: "Litrai ir iš kur: sava kolonėlė ar degalinė. Pilant kelis kartus — litrai susideda."),
        LapasHelpStep(icon: "flag", tone: Theme.error, title: "Vakare — „Baigti darbą“",
                      text: "Įrašykite skaitiklio rodmenį (spidometras arba motovalandos) ir pietų pertrauką (dirbus ilgiau nei 5 val. pažymėta 1 val.). Ekranas parodo, kiek valandų bus įrašyta."),
        LapasHelpStep(icon: "checklist", tone: Theme.done, title: "Darbų vadovas patvirtina",
                      text: "Užbaigta eilutė iš karto nukeliauja objekto darbų vadovui — jis gauna pranešimą ir patvirtina telefone. Prie eilutės matote: „Laukia patvirtinimo“, „Patvirtino …“ arba „Grąžino …“."),
        LapasHelpStep(icon: "arrow.uturn.backward", tone: Theme.error, title: "Jei eilutę grąžino",
                      text: "Dienos viršuje atsiras geltona kortelė su darbų vadovo pastaba. Spauskite „Taisyti“, pataisykite valandas ar objektą ir „Išsaugoti“ — eilutė vėl nukeliaus tvirtinti."),
        LapasHelpStep(icon: "pencil.line", tone: Theme.muted, title: "Dienos pildymo forma",
                      text: "Skirtukas „Dienos pildymo forma“ — pagrindinis būdas. Viršuje — darbo diena: valandos, pradžia, pabaiga ir pietūs (8 val. — 08:00–17:00 su 1 val. pietų). „Naujas įrašas“: pirma pasirinkite, kur dirbote ar važiavote, tada įrašykite skaitiklio parodymą grįžus (pradžios parodymas paimamas pats, skirtumas suskaičiuojamas) ir „Įrašyti“ — įrašas išsaugomas iš karto ir sąraše susitraukia į vieną eilutę. Palietus įrašą — jį galima pataisyti ar pašalinti; „Įterpti“ tarp dviejų įrašų — jei pamiršote vieną vietą. Darbo dieną, kurą ir tepalus išsaugo apatinis „Išsaugoti“. Galima pildyti ir vakarykštę ar ankstesnę dieną (šį ir praėjusį mėnesį). Mygtukas „Kaip …“ (su ankstesnės dienos data) nukopijuoja tos dienos įrašus."),
        LapasHelpStep(icon: "plus.bubble", tone: Theme.muted, title: "Kas nors neveikia — „Pranešti“",
                      text: "Mygtukas su burbulu viršuje (šalia inicialų) arba „Paskyra“ → „Pranešti apie programėlę“. Parašykite savais žodžiais, kas neveikia ar ką pakeisti; ekrano vaizdas pridedamas pats, galite pridėti ir nuotrauką. Pranešimą gauna sistemos administratorius, atsakymą matysite ten pat — „Mano pranešimai“. Apie mašinos gedimą — „Pranešti apie mašiną“."),
        LapasHelpStep(icon: "calendar", tone: Theme.muted, title: "Visas mėnuo",
                      text: "Skirtukas „Mėnuo“ — visas lapas kaip popieriuje: dienos, valandos, rida, kuras. Palietus dieną atsidaro jos forma. Spalvos: žalia — patvirtinta, geltona — laukia darbų vadovo, raudona — grąžinta taisyti, mėlyna — darbas vyksta, pilka — darbo diena dar neužpildyta."),
        LapasHelpStep(icon: "printer", tone: Theme.muted, title: "Lapas popieriuje ar PDF — „Spausdinti / PDF“",
                      text: "Skirtukas „Mėnuo“ → „Spausdinti / PDF“: tas pats kelionės lapas (forma MS-2), kaip spausdina kompiuteryje. Spausdinimo lange pasirinkite spausdintuvą arba viršuje „Bendrinti“ ir išsaugokite failuose ar išsiųskite. Mėnesį pakeiskite rodyklėmis viršuje; kitą mašiną — per „Paskyra“ → „Keisti mašiną“. Spausdinti galima tik savo lapą — kuriame esate vairuotojas arba yra jūsų įrašų."),
    ]

    private let staffSteps: [LapasHelpStep] = [
        LapasHelpStep(icon: "checklist", tone: Theme.done, title: "Laukia patvirtinimo",
                      text: "Kai mechanizatorius užbaigia darbą jūsų objekte, eilutė atsiranda sąraše. Sąrašas — mygtukas su lapo ženklu viršuje."),
        LapasHelpStep(icon: "checkmark.circle", tone: Theme.done, title: "„Tvirtinti“ — jūsų parašas",
                      text: "Patikrinkite objektą, laiką ir valandas. Tvirtinti galima po vieną arba „Tvirtinti visas“. Įrašoma, kas ir kada patvirtino. Patvirtintos eilutės mechanizatorius nebekeičia."),
        LapasHelpStep(icon: "arrow.uturn.backward", tone: Theme.error, title: "„Grąžinti“ — jei neteisinga",
                      text: "Pasirinkite priežastį arba parašykite savo žodžiais. Mechanizatorius pamatys pastabą, pataisys — ir eilutė grįš į jūsų sąrašą."),
        LapasHelpStep(icon: "pencil.line", tone: Theme.muted, title: "Galite pildyti ir patys",
                      text: "Pasirinkite mašiną — tie patys skirtukai „Dienos pildymo forma“, „Mygtukais“, „Mėnuo“. Pakeitus jau patvirtintą eilutę parašas nuimamas — patvirtinkite ją iš naujo."),
    ]

    private func list(_ steps: [LapasHelpStep]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(steps) { step in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: step.icon)
                        .foregroundStyle(step.tone)
                        .frame(width: 32, height: 32)
                        .background(step.tone.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title).font(.subheadline.weight(.bold))
                        Text(step.text).font(.footnote).foregroundStyle(Theme.text)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    var body: some View {
        LapasSheet(title: "Kaip pildyti kelionės lapą", onClose: onClose) {
            if staff {
                LapasLabel("Darbų vadovui")
                list(staffSteps)
                LapasLabel("Mechanizatoriaus diena")
            }
            list(driverSteps)
            LapasHint("Vieta užfiksuojama tik tą akimirką, kai paspaudžiate veiksmo mygtuką („Pradėti“, „Atvykau“, „Pyliau kurą“, „Baigti“), ir tik jei telefone leidote — nuolat ji nesekama. Kilus klausimų — kreipkitės į savo darbų vadovą.")
        }
    }
}
