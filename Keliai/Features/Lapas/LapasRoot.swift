import SwiftUI

/// Kelionės lapas (laikinas kamštis — keičiamas tikru ekranu).
struct LapasRoot: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 16) {
            Text("Kelionės lapas").font(.title2.bold())
            Button("Atgal") { app.space = .system }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
