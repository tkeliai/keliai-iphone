import KeliaiKit
import SwiftUI

/// „Kelionės lapas" (veb `/lapas`): mechanizatoriai ir vairuotojai prisijungia SMS kodu; prisijungęs sistemos
/// naudotojas (darbų vadovas) gali atidaryti lapą ir savo sesija.
struct LapasRoot: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var session: LapasSession?

    var body: some View {
        Group {
            if let session {
                LapasContent(session: session)
            } else {
                LapasLoading()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .task(id: app.server.host) {
            let next = LapasSession(app: app)
            session = next
            await next.start()
        }
        .onChange(of: scenePhase) { _, phase in
            // Grįžus iš fono — nerodyti vakarykštės dienos ar pasenusios būsenos.
            if phase == .active { session?.resumed() }
        }
    }
}

private struct LapasContent: View {
    let session: LapasSession

    var body: some View {
        if !session.enabled {
            LapasPlain {
                Text("Kelionės lapų pildymas telefonu neįjungtas.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
        } else {
            switch session.phase {
            case .loading:
                LapasLoading().frame(maxHeight: .infinity)
            case let .failed(message):
                LapasPlain {
                    ErrorBanner(message: message) {
                        Task { await session.start() }
                    }
                }
            case .updateRequired:
                LapasPlain {
                    Text("Atnaujinkite programėlę").font(.headline)
                    Text("Ši programėlės versija per sena kelionės lapui. Įdiekite naujausią versiją.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
            case .login:
                LapasLogin(session: session)
            case .ready:
                if let me = session.me {
                    VStack(spacing: 0) {
                        if !session.warning.isEmpty {
                            NoticeText(text: session.warning)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                        }
                        LapasWork(session: session, me: me).id(me.actorId)
                    }
                } else {
                    LapasLoading()
                }
            }
        }
    }
}

/// Paprastas ekranas su pavadinimu, pranešimu ir keliu atgal į „Keliai".
private struct LapasPlain<Content: View>: View {
    @Environment(AppModel.self) private var app
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Kelionės lapas").font(.title2.bold())
            content
            Button("← Keliai") { app.space = .system }
                .buttonStyle(LapasButtonStyle(kind: .ghost))
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Prisijungimas: telefono numeris → 6 skaitmenų SMS kodas (įrašius visus — tikrinama iš karto).
private struct LapasLogin: View {
    let session: LapasSession
    @State private var phone = "+370 "
    @State private var sent: DriverCodeSent?
    @State private var code = ""
    @State private var busy = false
    @State private var error = ""
    @State private var wait = 0
    @FocusState private var codeFocused: Bool

    private var phoneDigits: Int { phone.filter { $0.isNumber }.count }

    private func act(_ work: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        error = ""
        Task {
            do {
                try await work()
            } catch {
                self.error = (error as? APIError)?.message ?? APIError.generic
                if let e = error as? APIError, LapasSession.isUpdateRequired(e) { session.phase = .updateRequired }
            }
            busy = false
        }
    }

    private func request() {
        act {
            let r = try await session.requestCode(phone: phone)
            sent = r
            code = ""
            wait = Int(r.retryAfter.rounded(.up))
            codeFocused = true
        }
    }

    private func verify(_ value: String) {
        act {
            do {
                try await session.verify(phone: phone, code: value)
            } catch {
                code = ""
                throw error
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 12) {
                    Image(systemName: "iphone")
                        .font(.system(size: 26))
                        .foregroundStyle(Theme.primary)
                        .frame(width: 52, height: 52)
                        .background(Theme.highlight, in: Circle())
                    Text("Kelionės lapas").font(.title2.bold()).foregroundStyle(Theme.text)
                    if let sent {
                        codeStep(sent)
                    } else {
                        phoneStep
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))

                if !session.loginError.isEmpty { ErrorBanner(message: session.loginError) }
                if session.canUseSystem {
                    // Prisijungusiam sistemos naudotojui — lapas jo vardu (veb: „Vadovams — prisijungti su Microsoft").
                    Button("Vadovams — atidaryti su sistemos paskyra") {
                        Task { await session.openSystem() }
                    }
                    .buttonStyle(LapasButtonStyle(kind: .ghost))
                    .disabled(busy)
                }
                Button("← Keliai") { session.leave() }
                    .buttonStyle(LapasButtonStyle(kind: .ghost))
                Text("Negavote kodo per minutę? Patikrinkite įvestą numerį arba kreipkitės į administratorių.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .task(id: wait) {
            guard wait > 0 else { return }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if !Task.isCancelled, wait > 0 { wait -= 1 }
        }
    }

    @ViewBuilder private var phoneStep: some View {
        Text("Įveskite savo telefono numerį — atsiųsime prisijungimo kodą.")
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
        if !error.isEmpty { ErrorBanner(message: error) }
        LapasField(label: "Telefono numeris", text: $phone, keyboard: .phonePad)
            .textContentType(.telephoneNumber)
        Button {
            request()
        } label: {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(.white) }
                Text("Gauti kodą")
                Image(systemName: "arrow.right")
            }
        }
        .buttonStyle(LapasButtonStyle(kind: .primary))
        .disabled(busy || phoneDigits < 8)
    }

    @ViewBuilder private func codeStep(_ sent: DriverCodeSent) -> some View {
        Text("Numeriui \(sent.phone) išsiuntėme kodą. Įveskite \(DriverRules.codeLength) skaitmenis.")
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
        if let demo = sent.demoCode, !demo.isEmpty {
            NoticeText(text: "Demonstracinė aplinka — SMS nesiunčiama. Kodas: \(demo)")
        }
        if !error.isEmpty { ErrorBanner(message: error) }
        VStack(alignment: .leading, spacing: 4) {
            Text("Kodas iš SMS").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($codeFocused)
                .font(.system(size: 30, weight: .bold))
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .frame(minHeight: 56)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
                .disabled(busy)
                .onChange(of: code) { _, value in
                    let digits = String(value.filter { $0.isASCII && $0.isNumber }.prefix(DriverRules.codeLength))
                    if digits != value {
                        code = digits
                    } else if digits.count == DriverRules.codeLength, !busy {
                        verify(digits)
                    }
                }
        }
        Button(wait > 0 ? "Siųsti dar kartą po \(wait) s" : "Siųsti kodą dar kartą") { request() }
            .buttonStyle(LapasButtonStyle(kind: .ghost))
            .disabled(busy || wait > 0)
        Button("Keisti numerį") {
            self.sent = nil
            error = ""
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.primary)
    }
}
