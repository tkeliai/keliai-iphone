import SwiftUI

@main
struct KeliaiApp: App {
    @State private var app = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(Theme.primary)
                .task { await app.start() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await app.resume() } }
                }
        }
    }
}

/// Vartai: serveris → sesija → rolės → programėlė (docs/04 „Navigacija").
struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 0) {
            NoticeBanner()
            Group {
                switch app.phase {
                case .starting:
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case let .unreachable(message):
                    UnreachableView(message: message)
                case let .updateRequired(url):
                    UpdateRequiredView(url: url)
                default:
                    switch app.space {
                    case .lapas:
                        LapasRoot()
                    case .mano:
                        ManoRoot()
                    case .system:
                        SystemRoot()
                    }
                }
            }
        }
        .background(Theme.background)
    }
}

/// Sistemos dalis (Microsoft prisijungimas).
struct SystemRoot: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        switch app.phase {
        case .waiting:
            WaitingAccessView()
        case .ready:
            if app.showHome {
                HomeView()
            } else {
                MainTabs()
            }
        default:
            LoginView()
        }
    }
}

/// Nėra ryšio su serveriu pirmo paleidimo metu.
struct UnreachableView: View {
    @Environment(AppModel.self) private var app
    let message: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 44))
                .foregroundStyle(Theme.muted)
            Text("Nepavyko pasiekti serverio.")
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button("Bandyti dar kartą") { Task { await app.start() } }
                .buttonStyle(.borderedProminent)
            ServerSwitcher()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Serveris reikalauja naujesnės programėlės versijos (`mode.clients.ios.minVersion`).
struct UpdateRequiredView: View {
    let url: URL?

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.app")
                .font(.system(size: 44))
                .foregroundStyle(Theme.primary)
            Text("Atnaujinkite programėlę")
                .font(.title3.bold())
            Text("Ši versija nebepalaikoma. Įdiekite naujausią versiją.")
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            if let url {
                Link("Atnaujinti", destination: url)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Pagrindiniai skirtukai (docs/04): Žmonės · Darbai · Daugiau.
struct MainTabs: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        TabView(selection: $app.tab) {
            PeopleScreen()
                .tabItem { Label("Žmonės", systemImage: "person.2") }
                .tag(AppTab.people)
            WorksScreen()
                .tabItem { Label("Darbai", systemImage: "hammer") }
                .tag(AppTab.works)
            MoreScreen()
                .tabItem { Label("Daugiau", systemImage: "line.3.horizontal") }
                .tag(AppTab.more)
        }
    }
}
