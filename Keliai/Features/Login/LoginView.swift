import AuthenticationServices
import KeliaiKit
import SwiftUI

/// Prisijungimas per serverį (docs/06 M1): `ASWebAuthenticationSession` atidaro
/// `/api/auth/native/start?challenge&redirect=keliai://auth` → Microsoft → serveris grąžina
/// `keliai://auth?code=…` → `POST /api/auth/native/token` su PKCE `verifier`.
struct LoginView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var busy = false
    @State private var error: String?

    static let redirect = "keliai://auth"

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Spacer(minLength: 40)
                Image(systemName: "road.lanes")
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 96, height: 96)
                    .background(Theme.header, in: RoundedRectangle(cornerRadius: 24))
                Text("Keliai").font(.largeTitle.bold()).foregroundStyle(Theme.text)
                Text("Darbų apskaita objekte: žmonės, valandos, technika ir atlikti darbai.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)

                if let error { ErrorBanner(message: error) }

                Button {
                    Task { await signIn() }
                } label: {
                    HStack {
                        if busy { ProgressView().tint(.white) }
                        Text("Prisijungti su Microsoft").font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy)

                if app.mode?.demo == true { DemoPersonas(busy: $busy, error: $error) }

                VStack(spacing: 10) {
                    Text("Be Microsoft paskyros — telefono numeriu (SMS kodu):")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    SpaceButton(title: "Kelionės lapas", subtitle: "Mechanizatoriams ir vairuotojams",
                                icon: "truck.box") { app.space = .lapas }
                    SpaceButton(title: "Mano savitarna", subtitle: "Valandos, atostogos, dokumentai",
                                icon: "person.crop.circle") { app.space = .mano }
                }
                .padding(.top, 8)

                ServerSwitcher().padding(.top, 12)
                Text("Versija \(AppModel.appVersion) (\(AppModel.buildNumber))")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
            .padding(24)
        }
        .background(Theme.background)
    }

    private func signIn() async {
        busy = true
        error = nil
        defer { busy = false }
        let pkce = PKCE.random()
        let start = app.api.url("/api/auth/native/start", query: ["challenge": pkce.challenge, "redirect": Self.redirect])
        do {
            let callback = try await webAuth.authenticate(using: start, callbackURLScheme: "keliai",
                                                          preferredBrowserSession: .ephemeral)
            let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
                error = "Microsoft prisijungimas nepavyko. Bandykite dar kartą."
                return
            }
            try await app.completeLogin(code: code, verifier: pkce.verifier)
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            return
        } catch let e as APIError {
            error = e.message
        } catch {
            self.error = "Microsoft prisijungimas nepavyko. Bandykite dar kartą."
        }
    }
}

/// Mygtukas, atidarantis kitą programėlės dalį (kelionės lapą ar savitarną).
struct SpaceButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(Theme.primary)
                    .frame(width: 40, height: 40)
                    .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Theme.text)
                    Text(subtitle).font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
            }
            .padding(12)
            .background(.white, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

/// Demonstracinės aplinkos rolės (`mode.demo`): `POST /api/auth/native/demo`.
private struct DemoPersonas: View {
    @Environment(AppModel.self) private var app
    @Binding var busy: Bool
    @Binding var error: String?

    private struct Persona: Identifiable {
        let id: String
        let title: String
    }

    private let personas = [
        Persona(id: "manager", title: "Projektų vadovas"),
        Persona(id: "foreman", title: "Darbų vadovas"),
        Persona(id: "td", title: "Techninis direktorius"),
        Persona(id: "dpvv", title: "Dir. pavaduotojas veiklos valdymui"),
        Persona(id: "fin", title: "Finansai / apskaita"),
        Persona(id: "admin", title: "Administratorius"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("DEMONSTRACINĖ APLINKA").font(.caption.bold()).foregroundStyle(Theme.warning)
            ForEach(personas) { persona in
                Button {
                    Task {
                        busy = true
                        defer { busy = false }
                        do { try await app.demoLogin(persona: persona.id) } catch { self.error = error.localizedDescription }
                    }
                } label: {
                    Text(persona.title).frame(maxWidth: .infinity, alignment: .leading).padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))
                }
                .disabled(busy)
            }
        }
    }
}

/// Prisijungta, bet rolių dar nėra.
struct WaitingAccessView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "hourglass").font(.system(size: 44)).foregroundStyle(Theme.primary)
            Text("Laukiama prieigos").font(.title3.bold())
            if let me = app.me {
                Text("\(me.name)\n\(me.email)").multilineTextAlignment(.center).foregroundStyle(Theme.muted)
            }
            Text("Administratorius dar nesuteikė jums prieigos. Kai suteiks — paspauskite „Tikrinti prieigą“.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.muted)
            Button("Tikrinti prieigą") { Task { await app.loadMe() } }
                .buttonStyle(.borderedProminent)
            Button("Prisijungti kita Microsoft paskyra") { Task { await app.logout() } }
            Button("Atsijungti", role: .destructive) { Task { await app.logout() } }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
