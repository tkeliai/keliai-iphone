import KeliaiKit
import SwiftUI

/// Balta kortelė su neprivaloma antrašte (veb `Panel`).
struct ManoPanel<Content: View>: View {
    private let title: String?
    private let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
    }
}

/// Smulkus pilkas paaiškinimas.
struct ManoNote: View {
    let text: String
    var color: Color = Theme.muted

    var body: some View {
        Text(verbatim: text)
            .font(.caption)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Pilka pastaba kortelėje (pvz. „Prisijungimas baigėsi“).
struct ManoInfo: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.footnote)
            .foregroundStyle(Theme.text)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Geltona pastaba su paryškinta pradžia.
struct ManoWarning: View {
    let lead: String
    let text: String

    var body: some View {
        (Text(verbatim: lead).bold() + Text(verbatim: text))
            .font(.footnote)
            .foregroundStyle(Theme.submitted)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.submittedBackground, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// „Kiti įrenginiai neatjungti“ — kol „Atjungti visus įrenginius“ nepakartotas.
struct ManoLogoutAllNotice: View {
    var body: some View {
        ManoWarning(lead: "Kiti įrenginiai neatjungti",
                    text: " — šiame įrenginyje prisijungimas jau buvo pasibaigęs. Prisijunkite ir skiltyje "
                        + "„Saugumas“ dar kartą spauskite „Atjungti visus įrenginius“.")
    }
}

/// Demonstracinės aplinkos kodas (SMS nesiunčiama).
struct ManoDemoCode: View {
    let code: String

    var body: some View {
        (Text(verbatim: "Demonstracinė aplinka — SMS nesiunčiama. Kodas: ") + Text(verbatim: code).bold())
            .font(.footnote)
            .foregroundStyle(Theme.submitted)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.submittedBackground, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// SMS kodo laukas: tik skaitmenys, surinkus visus — iškart tikrinama.
struct ManoCodeField: View {
    @Binding var code: String
    let disabled: Bool
    let complete: (String) -> Void

    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $code)
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .multilineTextAlignment(.center)
            .font(.system(size: 28, weight: .semibold, design: .monospaced))
            .frame(height: 50)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
            .focused($focused)
            .disabled(disabled)
            .accessibilityLabel("Kodas iš SMS")
            .onChange(of: code) { _, value in
                let digits = ManoFormat.codeDigits(value)
                if digits != value {
                    code = digits
                    return
                }
                if digits.count == ManoFormat.codeLength, !disabled { complete(digits) }
            }
            .onChange(of: disabled) { _, value in
                if !value { focused = true }
            }
            .onAppear { focused = true }
    }
}

/// Skilties duomenys: kraunama, klaida arba turinys (veb `Section`). Nepavykus foniniam atnaujinimui ankstesni
/// duomenys lieka.
struct ManoSection<T: Decodable & Sendable, Content: View>: View {
    @Environment(ManoModel.self) private var mano

    private let path: String
    private let query: [String: String]
    private let content: (T) -> Content

    @State private var data: T?
    @State private var shownKey = ""
    @State private var error: String?

    init(_ path: String, query: [String: String] = [:], @ViewBuilder content: @escaping (T) -> Content) {
        self.path = path
        self.query = query
        self.content = content
    }

    private var key: String {
        path + "?" + query.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
    }

    var body: some View {
        Group {
            if let data, shownKey == key {
                content(data)
            } else if let error {
                ErrorBanner(message: error) { Task { await load() } }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(24)
            }
        }
        .task(id: "\(key)#\(mano.revision)") { await load() }
    }

    private func load() async {
        let wanted = key
        if data == nil || shownKey != wanted { error = nil }
        do {
            let value: T = try await mano.get(path, query: query)
            if Task.isCancelled { return }
            data = value
            shownKey = wanted
            error = nil
        } catch {
            if Task.isCancelled { return }
            if data == nil || shownKey != wanted { self.error = ManoModel.text(error) }
        }
    }
}

/// „Atsijungti“ — kabinetas uždaromas tik serveriui patvirtinus; nepavykus rodoma klaida.
struct ManoLogoutButton: View {
    @Environment(ManoModel.self) private var mano
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Button {
                Task {
                    busy = true
                    error = await mano.signOut(all: false)
                    busy = false
                }
            } label: {
                Label("Atsijungti", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.bordered)
            .disabled(busy)
            if let error {
                Text(verbatim: error)
                    .font(.caption)
                    .foregroundStyle(Theme.error)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

/// Eilučių sąrašas su skirtukais tarp jų.
struct ManoRows<Row: View>: View {
    private let count: Int
    private let row: (Int) -> Row

    init(count: Int, @ViewBuilder row: @escaping (Int) -> Row) {
        self.count = count
        self.row = row
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                if i > 0 { Divider() }
                row(i)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 7)
            }
        }
    }
}
