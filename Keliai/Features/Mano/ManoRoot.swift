import KeliaiKit
import SwiftUI

/// Darbuotojo savitarna „Mano“ (veb `/mano`): atskiras įėjimas su SMS kodu, tik savi duomenys. Sistemos sesija čia
/// nieko neduoda; savitarnos sesija (`msid`) — tik `/api/self`.
struct ManoRoot: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var mano = ManoModel()

    private var enabled: Bool { app.mode?.has("selfservice") ?? false }

    var body: some View {
        Group {
            if !enabled {
                ManoShell {
                    ManoPanel {
                        Text("Darbuotojo savitarna dar neįjungta.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                    ManoSystemLink(title: "Grįžti į sistemą")
                    ServerSwitcher()
                }
            } else {
                switch mano.phase {
                case .loading:
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case let .failed(message):
                    ManoShell {
                        ErrorBanner(message: message) {
                            Task { await mano.start(server: app.server) }
                        }
                        ManoSystemLink(title: "Grįžti į sistemą")
                    }
                case .login:
                    ManoLoginView()
                case .ready:
                    if let me = mano.me {
                        ManoCabinetView(me: me)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .environment(mano)
        .task(id: "\(app.server.host)#\(enabled)") {
            if enabled { await mano.start(server: app.server) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { mano.checkIdle() }
        }
    }
}

/// Rėmas prisijungimui ir pranešimams: ženklas ant mėlynos juostos, turinys — po ja.
struct ManoShell<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Image(systemName: "road.lanes")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.header)
                        .frame(width: 38, height: 38)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                    Text("Keliai")
                        .font(.title3.bold())
                        .foregroundStyle(Color.white)
                }
                .padding(.top, 8)
                content
            }
            .padding(20)
            .background(alignment: .top) {
                // Juosta tęsiasi ir virš turinio (traukiant žemyn nelieka pilko tarpo).
                Theme.header
                    .frame(height: 750)
                    .offset(y: -600)
            }
        }
        .background(Theme.background)
    }
}

/// Kelias atgal į pagrindinę programėlę (sistemos dalį).
struct ManoSystemLink: View {
    @Environment(AppModel.self) private var app
    let title: String
    var symbol: String?

    var body: some View {
        Button {
            app.space = .system
        } label: {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol) }
                Text(verbatim: title).underline()
            }
            .font(.subheadline)
            .foregroundStyle(Theme.primary)
        }
        .buttonStyle(.plain)
    }
}
