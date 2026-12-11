import KeliaiKit
import SwiftUI

// Bendri „Kelionės lapo" ekranų elementai (atitinka veb `driver.css` klases `dr-*`).

enum LapasButtonKind {
    case plain, primary, go, stop, ghost, danger
}

/// Didelis veiksmo mygtukas (`dr-btn`).
struct LapasButtonStyle: ButtonStyle {
    var kind: LapasButtonKind = .plain
    var small = false

    func makeBody(configuration: Configuration) -> some View {
        LapasButtonBody(configuration: configuration, kind: kind, small: small)
    }
}

private struct LapasButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: LapasButtonKind
    let small: Bool
    @Environment(\.isEnabled) private var enabled

    private var foreground: Color {
        switch kind {
        case .plain: return Theme.text
        case .ghost: return Theme.primary
        case .danger: return Theme.error
        case .primary, .go, .stop: return Color.white
        }
    }

    private var background: Color {
        switch kind {
        case .plain: return Color.white
        case .ghost: return Theme.highlight
        case .danger: return Theme.errorBackground
        case .primary: return Theme.primary
        case .go: return Theme.done
        case .stop: return Theme.error
        }
    }

    var body: some View {
        configuration.label
            .font(small ? .subheadline.weight(.semibold) : .body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, small ? 8 : 12)
            .frame(maxWidth: .infinity, minHeight: small ? 40 : 50)
            .background(background, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(kind == .plain ? Theme.border : Color.clear))
            .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
    }
}

/// Kortelė (`dr-card`); `warn` — geltona.
struct LapasCard<Content: View>: View {
    var warn = false
    let content: Content

    init(warn: Bool = false, @ViewBuilder content: () -> Content) {
        self.warn = warn
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(warn ? Theme.submittedBackground : Color.white, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(warn ? Theme.warning.opacity(0.4) : Theme.border))
    }
}

/// Skyriaus antraštė (`m-label`).
struct LapasLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
    }
}

/// Smulki paaiškinimo eilutė (`mwb-when`).
struct LapasHint: View {
    let text: String
    var bad = false

    init(_ text: String, bad: Bool = false) {
        self.text = text
        self.bad = bad
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(bad ? Theme.error : Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Žalia „Išsaugota." juosta (`dr-saved`).
struct LapasSaved: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.done)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.done.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct LapasLoading: View {
    var body: some View {
        ProgressView().frame(maxWidth: .infinity).padding(24)
    }
}

/// Lakštas su antrašte, uždarymo mygtuku ir (jei yra) apatine juosta (`FieldSheet`).
struct LapasSheet<Content: View, Footer: View>: View {
    let title: String
    let doneLabel: String
    let onClose: () -> Void
    let content: Content
    let footer: Footer

    init(title: String, doneLabel: String = "Uždaryti", onClose: @escaping () -> Void,
         @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.doneLabel = doneLabel
        self.onClose = onClose
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) { content }
                    .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(doneLabel, action: onClose)
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) { footer }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(Theme.background)
            }
        }
    }
}

extension LapasSheet where Footer == EmptyView {
    init(title: String, doneLabel: String = "Uždaryti", onClose: @escaping () -> Void,
         @ViewBuilder content: () -> Content) {
        self.init(title: title, doneLabel: doneLabel, onClose: onClose, content: content, footer: { EmptyView() })
    }
}

/// Laukas su pavadinimu ir paaiškinimu (`mwb-field`).
struct LapasField: View {
    let label: String
    @Binding var text: String
    var hint: String?
    var bad = false
    var placeholder = ""
    var keyboard: UIKeyboardType = .default
    var disabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(bad ? Theme.error : Theme.muted)
            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .autocorrectionDisabled(keyboard != .default)
                .font(.body)
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .background(disabled ? Theme.background : Color.white, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(bad ? Theme.error : Theme.border))
                .disabled(disabled)
            if let hint, !hint.isEmpty {
                Text(hint).font(.caption).foregroundStyle(bad ? Theme.error : Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Paieškos laukas.
struct LapasSearch: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
            TextField(placeholder, text: $text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
    }
}

/// Eilutės išdėstomos iš eilės ir keliamos į kitą eilutę (`dr-chips`).
struct LapasFlow: Layout {
    var spacing: CGFloat = 8

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> (height: CGFloat, points: [CGPoint]) {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var points: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (y + rowHeight, points)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: rows(width, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = rows(bounds.width, subviews)
        for (index, view) in subviews.enumerated() {
            let point = layout.points[index]
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), anchor: .topLeading,
                       proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

/// Žymė-mygtukas (`dr-chips button`).
struct LapasChip: View {
    let title: String
    var on = false
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .foregroundStyle(on ? Color.white : Theme.text)
                .background(on ? Theme.primary : Color.white, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Color.clear : Theme.border))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
    }
}

/// Lygių dalių perjungiklis (`dr-seg`).
struct LapasSeg<Value: Hashable>: View {
    let options: [(Value, String)]
    let selection: Value?
    var disabled = false
    let pick: (Value) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options.indices, id: \.self) { i in
                let on = selection == options[i].0
                Button {
                    pick(options[i].0)
                } label: {
                    Text(options[i].1)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .padding(.horizontal, 4)
                        .foregroundStyle(on ? Color.white : Theme.text)
                        .background(on ? Theme.primary : Color.white, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Color.clear : Theme.border))
                }
                .buttonStyle(.plain)
            }
        }
        .disabled(disabled)
        .opacity(disabled ? 0.6 : 1)
    }
}

/// Sutraukiamos dalies antraštė (`Fold`).
struct LapasFold: View {
    let title: String
    var summary = ""
    var bad = false
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(bad ? Theme.error : Theme.text)
                if !open, !summary.isEmpty {
                    Text(summary).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: open ? "chevron.up" : "chevron.down").foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(bad ? Theme.error : Theme.border))
        }
        .buttonStyle(.plain)
    }
}

/// Bėgantis laikrodis nuo `since` — „01:02:11".
struct LapasTimer: View {
    let since: String

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 1)) { context in
            Text(Self.text(since: since, now: context.date))
                .font(.system(size: 40, weight: .bold))
                .monospacedDigit()
        }
    }

    static func text(since: String, now: Date) -> String {
        guard let start = DriverRules.instant(since) else { return "—" }
        let s = max(0, Int(now.timeIntervalSince(start)))
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}

/// Valandų laukelis: „−" / „+" po pusvalandį ir greiti pasirinkimai (`HoursStepper`).
struct LapasHoursStepper: View {
    let label: String
    let value: String
    var disabled = false
    var quick: [Double] = []
    let change: (String) -> Void

    private var minutes: DriverNumber { DriverRules.parseHours(value) }
    private var hours: Double { (minutes.value ?? 0) / 60 }

    private func set(_ h: Double) {
        change(h <= 0 ? "" : DriverRules.text((min(24, h) * 100).rounded() / 100))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(minutes.isInvalid ? Theme.error : Theme.muted)
            HStack(spacing: 8) {
                Button {
                    set((hours / 0.5 - 1e-9).rounded(.up) * 0.5 - 0.5)
                } label: {
                    Image(systemName: "minus").frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
                .disabled(disabled || hours <= 0)
                TextField("0", text: Binding(get: { value }, set: { change($0) }))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.title2.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(minutes.isInvalid ? Theme.error : Theme.border))
                    .disabled(disabled)
                Button {
                    set((hours / 0.5 + 1e-9).rounded(.down) * 0.5 + 0.5)
                } label: {
                    Image(systemName: "plus").frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
                .disabled(disabled || hours >= 24)
            }
            if !quick.isEmpty, !disabled {
                HStack(spacing: 6) {
                    ForEach(quick, id: \.self) { q in
                        Button(DriverRules.text(q)) { set(q) }
                            .buttonStyle(PillButtonStyle(filled: hours == q))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }
}

/// Pasirinkta vieta su „Keisti" (`dr-chosen`).
struct LapasChosen: View {
    let title: String
    var trailing = "Keisti"
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(Theme.primary)
                Text(title).font(.body.weight(.medium)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if !trailing.isEmpty {
                    Text(trailing).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .foregroundStyle(Theme.text)
            .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// Sąrašo eilutė (`m-row`) baltoje kortelėje.
struct LapasRow<Content: View>: View {
    var on = false
    let action: () -> Void
    let content: Content

    init(on: Bool = false, action: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.on = on
        self.action = action
        self.content = content()
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { content }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(on ? Theme.highlight : Color.white)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Eilučių grupė su skirtukais (`m-list`).
struct LapasList<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(spacing: 1) { content }
            .background(Theme.border)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
    }
}

/// Varnelė su tekstu (`dr-check`); `radio` — apskrita.
struct LapasCheck: View {
    let title: String
    let on: Bool
    var radio = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: on ? (radio ? "largecircle.fill.circle" : "checkmark.square.fill")
                    : (radio ? "circle" : "square"))
                    .font(.title3)
                    .foregroundStyle(on ? Theme.primary : Theme.muted)
                Text(title).font(.body).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
        }
        .buttonStyle(.plain)
    }
}

/// Eilutės būsena pas darbų vadovą (`TripStatus`).
struct LapasTripStatus: View {
    let trip: DriverTrip

    var body: some View {
        if trip.confirmed {
            line("checkmark.circle", DriverRules.confirmedSignature(onPaper: trip.confirmedOnPaper, by: trip.confirmedBy,
                                                                     at: trip.confirmedAt, change: trip.documentChange),
                 Theme.done)
        } else if let returned = trip.returned {
            line("arrow.uturn.backward", "Grąžino \(returned.by ?? "darbų vadovas"): „\(returned.note)“", Theme.error)
        } else {
            line("hourglass", "Laukia patvirtinimo" + (trip.manager.map { " — \($0)" } ?? ""), Theme.submitted)
        }
    }

    private func line(_ symbol: String, _ text: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Darbo rūšies ženkliukas (`TripKindIcon`).
struct LapasTripKindIcon: View {
    let trip: DriverTrip

    var body: some View {
        let kind = DriverRules.tripKind(trip)
        Image(systemName: kind == "site" ? "mappin" : kind == "route" ? "truck.box" : "wrench.and.screwdriver")
            .font(.footnote)
            .foregroundStyle(Theme.muted)
            .accessibilityLabel(kind == "site" ? "Objektas" : kind == "route" ? "Reisas / maršrutas" : "Kitas darbas")
    }
}
