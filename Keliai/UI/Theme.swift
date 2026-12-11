import KeliaiKit
import SwiftUI

/// Spalvos iš veb versijos (docs/reference/mobile-web-inventory.md §7).
enum Theme {
    static let primary = Color(hex: 0x2F5AB0)
    static let header = Color(hex: 0x26478B)
    static let background = Color(hex: 0xF1F5F9)
    static let text = Color(hex: 0x1E293B)
    static let muted = Color(hex: 0x64748B)
    static let border = Color(hex: 0xE2E8F0)
    static let highlight = Color(hex: 0xEEF4FF)
    static let avatar = Color(hex: 0xDBE6FE)
    static let error = Color(hex: 0xB91C1C)
    static let errorBackground = Color(hex: 0xFEF2F2)
    static let done = Color(hex: 0x059669)
    static let submitted = Color(hex: 0x92400E)
    static let submittedBackground = Color(hex: 0xFEF3C7)
    static let warning = Color(hex: 0xEA580C)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Apskritimas su inicialais.
struct Avatar: View {
    let name: String
    var size: CGFloat = 32
    var symbol: String?

    var body: some View {
        ZStack {
            Circle().fill(Theme.avatar)
            if let symbol {
                Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold))
            } else {
                Text(Format.initials(name)).font(.system(size: size * 0.38, weight: .semibold))
            }
        }
        .foregroundStyle(Theme.header)
        .frame(width: size, height: size)
    }
}

/// Klaidos juosta su serverio tekstu.
struct ErrorBanner: View {
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(message).frame(maxWidth: .infinity, alignment: .leading)
            if let retry {
                Button("Bandyti dar kartą", action: retry).font(.footnote.bold())
            }
        }
        .font(.footnote)
        .foregroundStyle(Theme.error)
        .padding(10)
        .background(Theme.errorBackground, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Geltona pastaba (užrakinta, pateikta).
struct NoticeText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.submitted)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.submittedBackground, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Aplinkos juosta viršuje (`mode.notice`): prototipas — raudona, pilotas — gintarinė.
struct NoticeBanner: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let notice = app.mode?.notice {
            let pilot = notice.kind == "pilot"
            let text = pilot
                ? "Bandomoji aplinka · \(notice.text ?? "pilotas")"
                : "Kūrimo aplinka — prototipas · duomenys išgalvoti, viskas keičiasi — niekuo čia nesiremkite"
            Text(text)
                .font(.caption2.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .foregroundStyle(pilot ? Color(hex: 0x451A03) : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
                .background(pilot ? Color(hex: 0xFBBF24) : Color(hex: 0xDC2626))
        } else if let preview = app.mode?.preview {
            Text("Peržiūra: \(preview.branch) · \(String(preview.commit.prefix(7))) · demo duomenys")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(4)
                .frame(maxWidth: .infinity)
                .background(Color(hex: 0x7C3AED))
        }
    }
}

/// Segmentinis pasirinkimas su lietuviškais pavadinimais.
struct Segmented<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(options.indices, id: \.self) { i in
                Text(options[i].1).tag(options[i].0)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}

/// Mygtuko stilius „8 val." ir panašiems mažiems veiksmams eilutėje.
struct PillButtonStyle: ButtonStyle {
    var filled = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .foregroundStyle(filled ? Color.white : Theme.primary)
            .background(filled ? Theme.primary : Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Serverio pasirinkimas (prisijungimo ir klaidos languose).
struct ServerSwitcher: View {
    @Environment(AppModel.self) private var app
    @State private var customOpen = false
    @State private var customText = ""

    var body: some View {
        Menu {
            ForEach(ServerEnvironment.known) { server in
                Button {
                    Task { await app.switchServer(server) }
                } label: {
                    if server == app.server {
                        Label("\(server.title) · \(server.host)", systemImage: "checkmark")
                    } else {
                        Text("\(server.title) · \(server.host)")
                    }
                }
            }
            Button("Kitas adresas…") { customOpen = true }
        } label: {
            Label("Serveris: \(app.server.host)", systemImage: "server.rack")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .alert("Serverio adresas", isPresented: $customOpen) {
            TextField("pvz. app-dev.tkeliai.lt", text: $customText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            Button("Prisijungti") {
                if let server = ServerEnvironment.custom(customText) {
                    Task { await app.switchServer(server) }
                }
            }
            Button("Atšaukti", role: .cancel) {}
        }
    }
}
