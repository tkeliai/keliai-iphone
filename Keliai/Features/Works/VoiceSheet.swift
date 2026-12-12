import AVFoundation
import Combine
import KeliaiKit
import SwiftUI

/// Balso įrašas (AAC / m4a, iki 90 s) — kaip web `useRecorder`.
@MainActor
final class VoiceRecorder: ObservableObject {
    @Published private(set) var recording = false
    @Published private(set) var seconds = 0
    @Published var error: String?

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent("keliai-balsas.m4a")

    func start() async {
        guard !recording else { return }
        error = nil
        let allowed = await Self.permission()
        guard allowed else {
            error = "Mikrofonas neleidžiamas — leiskite jį telefono nustatymuose arba rašykite tekstu."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
            try? FileManager.default.removeItem(at: url)
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 22050,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 48000,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
            ]
            let r = try AVAudioRecorder(url: url, settings: settings)
            guard r.record() else {
                error = "Įrašyti nepavyko — rašykite tekstu."
                return
            }
            recorder = r
            seconds = 0
            recording = true
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } catch {
            self.error = "Šis telefonas neleidžia įrašyti — rašykite tekstu."
        }
    }

    private func tick() {
        guard recording, let r = recorder else { return }
        seconds = Int(r.currentTime)
    }

    /// Sustabdo ir grąžina įrašą (`nil` — nebuvo įrašoma arba įrašas tuščias).
    func stop() -> Data? {
        timer?.invalidate()
        timer = nil
        guard recording, let r = recorder else { return nil }
        r.stop()
        recorder = nil
        recording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let data = try? Data(contentsOf: url)
        try? FileManager.default.removeItem(at: url)
        guard let data, !data.isEmpty else { return nil }
        return data
    }

    private static func permission() async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            AVAudioApplication.requestRecordPermission { ok in c.resume(returning: ok) }
        }
    }
}

/// Balso kiekių įrašymo rezultatas.
struct VoiceApplyResult {
    /// Neįrašytų eilučių id.
    var failed: [String] = []
    /// Pirmas serverio atsakymas (kai klaida — ne ryšio).
    var message: String?
}

/// „Pasakyti, ką padarėte" (v28): įrašas (arba tekstas) → serveris → pasiūlyti kiekiai.
/// Niekas neįrašoma, kol darbų vadovas nepažymi ir nespaudžia „Įrašyti pažymėtus".
struct VoiceSheet: View {
    let siteId: String
    let date: String
    /// Įrašo pažymėtus kiekius; grąžina neįrašytų eilučių id ir serverio atsakymą.
    let onApply: ([VoicePick]) async -> VoiceApplyResult

    private enum Phase { case record, text, sending, result }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @StateObject private var recorder = VoiceRecorder()
    @State private var phase: Phase = .record
    @State private var text = ""
    @State private var error: String?
    @State private var result: VoiceWorks?
    @State private var picked: Set<String> = []
    @State private var values: [String: String] = [:]
    @State private var applying = false
    @State private var started = false
    /// Įrašas, nutrauktas skambučio ar kitos programos — galima atpažinti tai, kas spėta įrašyti.
    @State private var held: Data?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let error { ErrorBanner(message: error) }
                    content
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Pasakyti, ką padarėte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Uždaryti") {
                        _ = recorder.stop()
                        dismiss()
                    }
                }
            }
        }
        .task {
            // Atidarius — iš karto klausomasi (vienas paspaudimas mažiau objekte).
            guard !started else { return }
            started = true
            await recorder.start()
        }
        .onChange(of: recorder.seconds) { _, s in
            if s >= VoiceRules.maxSeconds { finishRecording() }
        }
        .onDisappear { _ = recorder.stop() }
        // Skambutis, „Siri“ ar kita programa perima mikrofoną: įrašas sustabdomas, kas įrašyta — lieka.
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw == AVAudioSession.InterruptionType.began.rawValue, recorder.recording else { return }
            held = recorder.stop()
            phase = .record
            error = "Įrašas nutrauktas."
        }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .record: recordPanel
        case .text: textPanel
        case .sending: sendingPanel
        case .result: resultPanel
        }
    }

    // MARK: Įrašas

    private var recordPanel: some View {
        VStack(spacing: 14) {
            if recorder.recording {
                Text(verbatim: "Kalbėkite: „frezavom tris šimtus kvadratų, bortų dvidešimt metrų…\"")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                Button { finishRecording() } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(Color.white)
                        .frame(width: 84, height: 84)
                        .background(Theme.error, in: Circle())
                }
                .accessibilityLabel("Baigti įrašą")
                Text(verbatim: "● \(VoiceRules.clock(recorder.seconds)) / \(VoiceRules.clock(VoiceRules.maxSeconds))")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.error)
            } else {
                if let e = recorder.error { ErrorBanner(message: e) }
                if let data = held {
                    Button {
                        held = nil
                        send(audio: data, typed: "")
                    } label: {
                        Label("Atpažinti įrašytą dalį", systemImage: "waveform")
                    }
                    .buttonStyle(PillButtonStyle(filled: true))
                }
                Button {
                    held = nil
                    error = nil
                    Task { await recorder.start() }
                } label: {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(Color.white)
                        .frame(width: 84, height: 84)
                        .background(Theme.primary, in: Circle())
                }
                .accessibilityLabel("Pradėti įrašą")
                Text("Paspauskite ir pasakykite, ką šiandien padarėte.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            Button {
                _ = recorder.stop()
                phase = .text
            } label: {
                Label("Rašyti tekstu", systemImage: "keyboard")
            }
            .buttonStyle(PillButtonStyle())
        }
        .frame(maxWidth: .infinity)
    }

    private func finishRecording() {
        guard let data = recorder.stop() else { return }
        send(audio: data, typed: "")
    }

    // MARK: Tekstas

    private var textPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("pvz. frezavom 300 m2, bortų 20 m, pakėlėm vieną šulinį (galima diktuoti klaviatūros mikrofonu)",
                      text: $text, axis: .vertical)
                .lineLimit(4...8)
                .padding(10)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                .onChange(of: text) { _, t in
                    if t.count > VoiceRules.textMax { text = String(t.prefix(VoiceRules.textMax)) }
                }
            HStack(spacing: 8) {
                Button("Atpažinti") {
                    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { send(audio: nil, typed: t) }
                }
                .buttonStyle(PillButtonStyle(filled: true))
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button {
                    held = nil
                    phase = .record
                    Task { await recorder.start() }
                } label: {
                    Label("Įrašyti balsu", systemImage: "mic")
                }
                .buttonStyle(PillButtonStyle())
            }
        }
    }

    private var sendingPanel: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Atpažįstama…").foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    // MARK: Siuntimas

    private func send(audio: Data?, typed: String) {
        phase = .sending
        error = nil
        Task {
            do {
                var fields = ["siteId": siteId, "date": String(date.prefix(10))]
                if !typed.isEmpty { fields["text"] = typed }
                var files: [(field: String, name: String, type: String, data: Data)] = []
                if let audio { files.append((field: "audio", name: "irasas.m4a", type: "audio/mp4", data: audio)) }
                let r: VoiceWorks = try await app.api.upload("/api/voice/works", fields: fields, files: files)
                result = r
                picked = Set(r.items.map(\.estimateLineId))
                var v: [String: String] = [:]
                for i in r.items { v[i.estimateLineId] = Format.editable(i.quantity) }
                values = v
                phase = .result
            } catch {
                app.handle(error)
                let e = error as? APIError
                self.error = (e?.status ?? 0) > 0 ? (e?.message ?? "Atpažinti nepavyko.") : "Nėra ryšio."
                phase = audio != nil ? .record : .text
            }
        }
    }

    // MARK: Rezultatas

    @ViewBuilder
    private var resultPanel: some View {
        if let r = result {
            VStack(alignment: .leading, spacing: 12) {
                if !r.transcript.isEmpty {
                    Text(verbatim: "„\(r.transcript)\"")
                        .font(.subheadline.italic())
                        .foregroundStyle(Theme.text)
                }
                if r.items.isEmpty {
                    Text("Darbų nesusieta — pabandykite pasakyti tiksliau.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                } else {
                    VStack(spacing: 0) {
                        ForEach(r.items) { item in
                            VoiceItemRow(item: item,
                                         on: picked.contains(item.estimateLineId),
                                         value: valueBinding(item.estimateLineId),
                                         toggle: { toggle(item.estimateLineId) })
                            Divider()
                        }
                    }
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
                }
                if !r.unmatched.isEmpty {
                    Text(verbatim: "Nesusieta: \(r.unmatched.joined(separator: "; ")) — pridėkite ranka per „Pasirinkti darbus\".")
                        .font(.footnote)
                        .foregroundStyle(Theme.submitted)
                }
                resultActions(r)
                Text(verbatim: "Įrašoma kaip šios dienos kiekis (ankstesnis tos dienos įrašas pakeičiamas). Atpažino \(r.model), \(Self.secondsText(r.ms)) s.")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private func resultActions(_ r: VoiceWorks) -> some View {
        let chosen = VoiceRules.chosen(r.items, picked: picked, values: values)
        let count = r.items.filter { picked.contains($0.estimateLineId) }.count
        return HStack(spacing: 8) {
            Button {
                if let chosen { apply(chosen) }
            } label: {
                if applying {
                    HStack(spacing: 6) { ProgressView(); Text("Įrašoma…") }
                } else {
                    Label("Įrašyti pažymėtus (\(count))", systemImage: "checkmark")
                }
            }
            .buttonStyle(PillButtonStyle(filled: true))
            .disabled(chosen == nil || applying)
            Button {
                result = nil
                error = nil
                if r.source == "audio" {
                    phase = .record
                    Task { await recorder.start() }
                } else {
                    phase = .text
                }
            } label: {
                Label("Iš naujo", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(PillButtonStyle())
            .disabled(applying)
        }
    }

    private func apply(_ chosen: [VoicePick]) {
        applying = true
        error = nil
        Task {
            let outcome = await onApply(chosen)
            let failed = outcome.failed
            applying = false
            if failed.isEmpty {
                dismiss()
                return
            }
            // Įrašytos eilutės nuimamos; neįrašytos lieka pažymėtos pakartoti.
            if let r = result {
                result = VoiceWorks.keeping(r, ids: Set(failed))
            }
            // Serveris atsakė (pvz. mėnuo užrakintas) — rodomas jo tekstas, ne spėjimas apie ryšį.
            if let message = outcome.message {
                error = "Neįrašyta: \(failed.count) eil. — \(message)"
            } else {
                error = "Neįrašyta: \(failed.count) eil. — patikrinkite ryšį ir spauskite dar kartą."
            }
        }
    }

    private func toggle(_ id: String) {
        if picked.contains(id) { picked.remove(id) } else { picked.insert(id) }
    }

    private func valueBinding(_ id: String) -> Binding<String> {
        Binding(get: { values[id] ?? "" }, set: { values[id] = $0 })
    }

    private static func secondsText(_ ms: Double) -> String {
        String(format: "%.1f", ms / 1000)
    }
}

/// Viena pasiūlyta eilutė: varnelė, pavadinimas, ištrauka, kiekis.
private struct VoiceItemRow: View {
    let item: VoiceWorks.Item
    let on: Bool
    @Binding var value: String
    let toggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: toggle) {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(on ? Theme.primary : Theme.muted)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel((on ? "Nežymėti: " : "Pažymėti: ") + item.description)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: (item.no.map { $0 + " " } ?? "") + item.description)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                Text(verbatim: hint)
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 4) {
                TextField("", text: $value)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
                    .padding(6)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("Kiekis: " + item.description)
                Text(verbatim: item.unit)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(10)
    }

    private var hint: String {
        var s = "„\(item.quote)\""
        if item.plannedQty > 0 { s += " · planas \(Format.qty(item.plannedQty))" }
        if item.currentQty > 0 { s += " · buvo įrašyta \(Format.qty(item.currentQty))" }
        return s
    }
}
