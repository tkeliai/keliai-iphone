import KeliaiKit
import SwiftUI

/// Prisijungimas prie savitarnos: asmeninis telefono numeris → SMS kodas (`/api/self/auth/code`, `/verify`).
/// Perėjimo iš sistemos be SMS („Tęsti kaip …“) programėlėje nėra — jis remiasi naršyklės slapuku `sid`.
struct ManoLoginView: View {
    @Environment(ManoModel.self) private var mano

    @State private var phone = ""
    @State private var code = ""
    @State private var sent: ManoCodeSent?
    @State private var busy = false
    @State private var error: String?
    @State private var wait = 0
    @FocusState private var phoneFocused: Bool

    var body: some View {
        ManoShell {
            ManoPanel {
                VStack(alignment: .leading, spacing: 14) {
                    title
                    if mano.logoutAllPending {
                        ManoLogoutAllNotice()
                    } else if mano.ended {
                        ManoInfo(text: "Prisijungimas baigėsi — prisijunkite iš naujo.")
                    }
                    if let sent {
                        codeForm(sent)
                    } else {
                        phoneForm
                    }
                }
            }
            ManoNote(text: "Savitarnoje matote tik savo duomenis: atostogas, dokumentus, susipažinimus ir darbo "
                + "valandas. Asmens kodas, banko sąskaita, adresas ir sveikatos duomenys čia nerodomi.")
            ManoSystemLink(title: "Vadovams — prisijungimas prie sistemos")
            ServerSwitcher()
        }
        .task(id: wait) {
            guard wait > 0 else { return }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if !Task.isCancelled, wait > 0 { wait -= 1 }
        }
    }

    private var title: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle")
                .font(.title2)
                .foregroundStyle(Theme.primary)
                .frame(width: 44, height: 44)
                .background(Theme.highlight, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("Mano savitarna")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Text("Darbuotojams")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    // MARK: - Numeris

    @ViewBuilder
    private var phoneForm: some View {
        Text("Įveskite savo asmeninį mobiliojo telefono numerį (kaip įrašytas personalo skyriuje) — atsiųsime prisijungimo kodą.")
            .font(.subheadline)
            .foregroundStyle(Theme.text)
        if let error { ErrorBanner(message: error) }
        VStack(alignment: .leading, spacing: 4) {
            Text("Telefono numeris")
                .font(.caption)
                .foregroundStyle(Theme.muted)
            TextField("", text: $phone)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
                .font(.body)
                .padding(.horizontal, 12)
                .frame(height: 46)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
                .focused($phoneFocused)
                .submitLabel(.go)
                .onSubmit { submitPhone() }
        }
        Button {
            submitPhone()
        } label: {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(.white) }
                Text("Gauti kodą")
                Image(systemName: "arrow.right")
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .disabled(busy || !ManoFormat.phoneReady(phone))
    }

    private func submitPhone() {
        guard !busy, ManoFormat.phoneReady(phone) else { return }
        phoneFocused = false
        Task { await request() }
    }

    // MARK: - Kodas

    @ViewBuilder
    private func codeForm(_ sent: ManoCodeSent) -> some View {
        (Text(verbatim: "Jei numeris ") + Text(verbatim: sent.phone).bold()
            + Text(verbatim: " įrašytas personalo duomenyse, atsiuntėme \(ManoFormat.codeLength) skaitmenų kodą."))
            .font(.subheadline)
            .foregroundStyle(Theme.text)
        // Vienoda bet kuriam numeriui — neišduoda, ar jis kam nors priklauso.
        ManoWarning(lead: "Kodas neatėjo per minutę?",
                    text: " Patikrinkite numerį ir pabandykite dar kartą. Jei vis tiek neateina — kreipkitės į "
                        + "personalą: šiuo numeriu prisijungti gali būti negalima. Numeris, kuriuo jungiatės prie "
                        + "„Kelionės lapo“, čia gali netikti.")
        if let demo = sent.demoCode, !demo.isEmpty { ManoDemoCode(code: demo) }
        if let error { ErrorBanner(message: error) }
        VStack(alignment: .leading, spacing: 4) {
            Text("Kodas iš SMS")
                .font(.caption)
                .foregroundStyle(Theme.muted)
            ManoCodeField(code: $code, disabled: busy) { value in
                Task { await verify(value) }
            }
        }
        Button {
            Task { await request() }
        } label: {
            Text(verbatim: wait > 0 ? "Siųsti dar kartą po \(wait) s" : "Siųsti kodą dar kartą")
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.bordered)
        .disabled(busy || wait > 0)
        Button {
            self.sent = nil
            error = nil
            code = ""
        } label: {
            Text("Keisti numerį")
                .underline()
                .font(.subheadline)
                .foregroundStyle(Theme.primary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Veiksmai

    private func request() async {
        guard !busy else { return }
        busy = true
        error = nil
        do {
            let reply = try await mano.requestCode(phone: phone)
            sent = reply
            code = ""
            wait = reply.retryAfter ?? 0
        } catch {
            self.error = ManoModel.text(error)
        }
        busy = false
    }

    private func verify(_ value: String) async {
        guard !busy else { return }
        busy = true
        error = nil
        do {
            try await mano.verify(phone: phone, code: value)
        } catch {
            code = ""
            self.error = ManoModel.text(error)
        }
        busy = false
    }
}
