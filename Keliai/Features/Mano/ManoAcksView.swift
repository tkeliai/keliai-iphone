import KeliaiKit
import QuickLook
import SwiftUI

/// v109: įmonės dokumentai susipažinti — laukiantys (atidaryti → pažymėti → „Susipažinau“ SMS kodu) ir jau
/// patvirtinti (kopija lieka prieinama). Kodas siunčiamas į numerį, kuriuo prisijungta.
struct ManoAcksView: View {
    @Environment(ManoModel.self) private var mano

    /// Išsiųstas patvirtinimo kodas ir kuriems dokumentams jis skirtas.
    private struct Sent: Equatable {
        let phone: String
        let demoCode: String?
        let ids: [String]
    }

    @State private var acks: ManoAcks?
    @State private var loadError: String?
    @State private var opening: String?
    @State private var openError: String?
    @State private var picked: [String] = []
    @State private var notice: String?
    @State private var confirmError: String?
    /// Atidarytas PDF (laikinas failas) — rodomas per „Quick Look“.
    @State private var preview: URL?
    @State private var sent: Sent?
    @State private var code = ""
    @State private var busy = false
    @State private var wait = 0

    private var selected: [String] { acks?.selected(picked) ?? [] }
    private var selectedKey: String { selected.sorted().joined(separator: ",") }

    var body: some View {
        Group {
            if let acks {
                VStack(alignment: .leading, spacing: 14) {
                    waitingPanel(acks)
                    if !acks.done.isEmpty { donePanel(acks.done) }
                }
            } else if let loadError {
                ErrorBanner(message: loadError) { Task { await load() } }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(24)
            }
        }
        .task(id: mano.revision) { await load() }
        .task(id: wait) {
            guard wait > 0 else { return }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if !Task.isCancelled, wait > 0 { wait -= 1 }
        }
        // Pasikeitus pasirinkimui, anksčiau išsiųstas kodas nebetinka.
        .onChange(of: selectedKey) { _, key in
            if let sent, sent.ids.sorted().joined(separator: ",") != key {
                self.sent = nil
                code = ""
            }
        }
        .quickLookPreview($preview)
        .onChange(of: preview) { old, new in
            mano.previewing = new != nil
            if new == nil, let old { mano.discard(old) }
        }
    }

    // MARK: - Laukiantys

    private func waitingPanel(_ acks: ManoAcks) -> some View {
        let waiting = acks.waiting
        return ManoPanel("Laukia jūsų susipažinimo") {
            if let notice {
                Text(verbatim: notice)
                    .font(.footnote)
                    .foregroundStyle(Theme.done)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.done.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
            if let openError { ErrorBanner(message: openError) }
            if waiting.isEmpty {
                ManoNote(text: "Naujų dokumentų nėra.")
            } else {
                ForEach(waiting) { item in
                    waitingRow(item)
                }
            }
            if selected.count >= ManoAcks.batchMax {
                ManoNote(text: "Vienu kodu patvirtinama iki \(ManoAcks.batchMax) dokumentų — likusius patvirtinsite po to.")
            }
            if let confirmError { ErrorBanner(message: confirmError) }
            if !acks.ready.isEmpty { confirmBlock }
        }
    }

    private func waitingRow(_ x: ManoAck) -> some View {
        let checked = selected.contains(x.id)
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: x.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.text)
                ManoNote(text: x.metaText)
                if let description = x.description, !description.isEmpty {
                    Text(verbatim: description)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                }
                ManoNote(text: "\(x.stateText) · susipažinti iki \(x.dueDate ?? "")",
                         color: x.isOverdue ? Theme.error : Theme.muted)
            }
            openButton(x, title: x.isOpened ? "Atidaryti dar kartą" : "Atidaryti dokumentą", prominent: !x.isOpened)
            ManoNote(text: "PDF, \(ManoFormat.fileSize(x.bytes ?? 0))"
                + (x.isOpened ? "" : " · patvirtinti galėsite atidarę"))
            if x.isOpened {
                Button {
                    notice = nil
                    confirmError = nil
                    if checked {
                        picked.removeAll { $0 == x.id }
                    } else {
                        picked.append(x.id)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: checked ? "checkmark.square.fill" : "square")
                            .font(.title3)
                            .foregroundStyle(checked ? Theme.primary : Theme.muted)
                        Text("Perskaičiau šį dokumentą")
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                        Spacer(minLength: 0)
                    }
                    .padding(8)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(busy || (selected.count >= ManoAcks.batchMax && !checked))
                .accessibilityLabel("Perskaičiau: \(x.title)")
                .accessibilityAddTraits(checked ? .isSelected : [])
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(x.isOverdue ? Theme.errorBackground : Color.white, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(x.isOverdue ? Theme.error.opacity(0.4) : Theme.border))
    }

    @ViewBuilder
    private func openButton(_ x: ManoAck, title: String, prominent: Bool) -> some View {
        let label = HStack(spacing: 6) {
            if opening == x.id {
                ProgressView()
            } else {
                Image(systemName: "doc.text")
            }
            Text(verbatim: title)
        }
        .font(.subheadline.weight(.medium))
        if prominent {
            Button {
                Task { await open(x) }
            } label: {
                label
            }
            .buttonStyle(.borderedProminent)
            .disabled(opening != nil)
        } else {
            Button {
                Task { await open(x) }
            } label: {
                label
            }
            .buttonStyle(.bordered)
            .disabled(opening != nil)
        }
    }

    // MARK: - Patvirtinimas SMS kodu

    @ViewBuilder
    private var confirmBlock: some View {
        let ids = selected
        VStack(alignment: .leading, spacing: 10) {
            if let sent {
                (Text(verbatim: "Kodas išsiųstas į ") + Text(verbatim: sent.phone).bold()
                    + Text(verbatim: ". Įveskite jį — patvirtinsite \(sent.ids.count) dok."))
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                if let demo = sent.demoCode, !demo.isEmpty { ManoDemoCode(code: demo) }
                ManoCodeField(code: $code, disabled: busy) { value in
                    Task { await confirm(value) }
                }
                HStack(spacing: 10) {
                    Button {
                        Task { await requestCode(sent.ids) }
                    } label: {
                        Text(verbatim: wait > 0 ? "Naujas kodas po \(wait) s" : "Siųsti naują kodą")
                    }
                    .buttonStyle(.bordered)
                    .disabled(busy || wait > 0)
                    Button("Atšaukti") {
                        self.sent = nil
                        code = ""
                        confirmError = nil
                    }
                    .disabled(busy)
                }
                .font(.subheadline)
            } else {
                ManoNote(text: "Perskaitę pažymėkite „Perskaičiau“ ir patvirtinkite SMS kodu. Patvirtinę jūs "
                    + "pareiškiate, kad su dokumentu susipažinote; išsaugoma jo versija, data ir kontrolinė suma.")
                Button {
                    Task { await requestCode(ids) }
                } label: {
                    HStack(spacing: 8) {
                        if busy { ProgressView().tint(.white) }
                        Text(verbatim: "Susipažinau" + (ids.isEmpty ? "" : " (\(ids.count))") + " — gauti kodą")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy || ids.isEmpty)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Susipažinta

    private func donePanel(_ done: [ManoAck]) -> some View {
        ManoPanel("Susipažinta") {
            ManoRows(count: done.count) { i in
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: done[i].title)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle")
                                .foregroundStyle(Theme.done)
                            Text(verbatim: doneText(done[i]))
                                .foregroundStyle(Theme.muted)
                        }
                        .font(.caption)
                    }
                    Spacer(minLength: 0)
                    openButton(done[i], title: "Kopija", prominent: false)
                }
            }
        }
    }

    private func doneText(_ x: ManoAck) -> String {
        var text = x.ackAt.map { ManoFormat.dateTime($0) } ?? ""
        if let versionNo = x.versionNo { text += " · \(versionNo) versija" }
        return text
    }

    // MARK: - Veiksmai

    private func load() async {
        do {
            let value: ManoAcks = try await mano.get("/api/self/acks")
            acks = value
            loadError = nil
        } catch {
            // Nepavykus foniniam atnaujinimui sąrašas ir įvedamas kodas lieka.
            if acks == nil { loadError = ManoModel.text(error) }
        }
    }

    private func open(_ item: ManoAck) async {
        guard opening == nil else { return }
        opening = item.id
        openError = nil
        confirmError = nil
        notice = nil
        do {
            preview = try await mano.pdf(item)
            // „Perskaičiau“ pažymi pats darbuotojas — atidarymas dar nėra susipažinimas.
            if !item.isOpened { await load() }
        } catch {
            openError = ManoModel.text(error)
            // Dokumentas galėjo būti atšauktas ar pakeistas nauja versija.
            await load()
        }
        opening = nil
    }

    private func requestCode(_ ids: [String]) async {
        guard !busy, !ids.isEmpty else { return }
        busy = true
        confirmError = nil
        do {
            let reply: ManoCodeSent = try await mano.send("/api/self/acks/code", body: ManoAckCodeInput(ids: ids))
            sent = Sent(phone: reply.phone, demoCode: reply.demoCode, ids: ids)
            code = ""
            wait = reply.retryAfter ?? 0
        } catch {
            confirmError = ManoModel.text(error)
            await load()
        }
        busy = false
    }

    private func confirm(_ value: String) async {
        guard !busy, let sent else { return }
        busy = true
        confirmError = nil
        do {
            let reply: ManoAckConfirmed = try await mano.send(
                "/api/self/acks/confirm", body: ManoAckConfirmInput(ids: sent.ids, code: value))
            self.sent = nil
            code = ""
            picked = []
            notice = "Patvirtinta: \(reply.confirmed) dok. Ačiū!"
        } catch {
            code = ""
            confirmError = ManoModel.text(error)
        }
        await load()
        busy = false
    }
}
