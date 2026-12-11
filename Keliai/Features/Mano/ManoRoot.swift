import SwiftUI

/// Mano savitarna (laikinas kamštis — keičiamas tikru ekranu).
struct ManoRoot: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 16) {
            Text("Mano savitarna").font(.title2.bold())
            Button("Atgal") { app.space = .system }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
